/*
 * 维兰德公国 · 真伪与篡改检测
 * ------------------------------------------------------------
 * 显性检查：QR 结构、编号校验位、印章墨迹、全息带色差、微缩文字密度。
 * 隐性检查：ECDSA-256 数字签名（SG / /VDLSig）、AUTH 哈希、PDF 元数据。
 * 验签公钥内嵌，私钥仅在官方签名内核；无私钥者无法签发通过验签的件。
 */
(function (root) {
  'use strict';

  var AUTH = root.VDLAuth;
  var R = root.VDLRender;

  /* 官方公钥（只可验签，不可签发）。私钥永不在本文件或任何公开脚本中出现。 */
  var PUBLIC_JWK = {
    kty: 'EC', crv: 'P-256',
    x: '3DqKrQndccVjH5Qr7BI5v8QtGaU9-dAMbaUcBcx7DaA',
    y: 'saqa25XlRrbf5dkSZEvqRJNwocwJhJRTdLD81NDh4Qg'
  };
  var pubKeyPromise = null;

  function unb64u(str) {
    str = String(str).replace(/-/g, '+').replace(/_/g, '/');
    while (str.length % 4) str += '=';
    var s = atob(str), out = new Uint8Array(s.length);
    for (var i = 0; i < s.length; i++) out[i] = s.charCodeAt(i);
    return out;
  }

  function verifySignature(core, sig) {
    if (!sig || !root.crypto || !root.crypto.subtle) return Promise.resolve(false);
    if (!pubKeyPromise) {
      pubKeyPromise = root.crypto.subtle.importKey(
        'jwk', PUBLIC_JWK, { name: 'ECDSA', namedCurve: 'P-256' }, false, ['verify']
      );
    }
    return pubKeyPromise.then(function (k) {
      return root.crypto.subtle.verify(
        { name: 'ECDSA', hash: 'SHA-256' }, k, unb64u(sig), new TextEncoder().encode(String(core))
      );
    }).catch(function () { return false; });
  }

  function parseLines(text) {
    var o = {};
    String(text || '').split(/\r?\n/).forEach(function (line) {
      var i = line.indexOf('=');
      if (i > 0) o[line.slice(0, i)] = line.slice(i + 1);
    });
    return o;
  }

  function toFields(o) {
    return {
      type: o.T || '', docNo: o.NO || '', roman: o.RM || '',
      sex: o.SX || '', dob: o.DB || '', status: o.ST || '',
      decision: o.DC || '', issue: o.ID || '', expiry: o.VL || ''
    };
  }

  function loadImage(src) {
    return new Promise(function (resolve, reject) {
      var im = new Image();
      im.onload = function () { resolve(im); };
      im.onerror = function () { reject(new Error('image load failed')); };
      im.src = src;
    });
  }

  function sample(ctx, region, sx, sy) {
    var x = Math.max(0, Math.round(region.x * sx));
    var y = Math.max(0, Math.round(region.y * sy));
    var w = Math.max(1, Math.round(region.w * sx));
    var h = Math.max(1, Math.round(region.h * sy));
    try { return ctx.getImageData(x, y, w, h); }
    catch (e) { return { data: new Uint8ClampedArray(w * h * 4) }; }
  }

  async function analyze(canvas, pdfAuth, fallbackQr, forcedType, pdfSig) {
    var w = canvas.width, h = canvas.height;
    var ctx = canvas.getContext('2d');
    var checks = [];
    var qr = null, obj = null;

    try {
      var rgba = ctx.getImageData(0, 0, w, h);
      qr = root.jsQR ? root.jsQR(rgba.data, w, h, { inversionAttempts: 'dontInvert' }) : null;
      if (!qr && root.jsQR) {
        var up = document.createElement('canvas');
        up.width = w * 2; up.height = h * 2;
        up.getContext('2d').drawImage(canvas, 0, 0, up.width, up.height);
        var upData = up.getContext('2d').getImageData(0, 0, up.width, up.height);
        qr = root.jsQR(upData.data, up.width, up.height, { inversionAttempts: 'dontInvert' });
      }
      /* 全图定位失败时，按版式裁出 QR 区域再解码 */
      if (!qr && root.jsQR) {
        Object.keys(R.REGIONS).some(function (t) {
          var qreg = R.REGIONS[t].qr;
          if (!qreg) return false;
          var sx2 = w / R.SIZES[t].w, sy2 = h / R.SIZES[t].h;
          var cx = Math.max(0, Math.round(qreg.x * sx2) - 12);
          var cy = Math.max(0, Math.round(qreg.y * sy2) - 12);
          var cw = Math.min(w - cx, Math.round(qreg.w * sx2) + 24);
          var ch = Math.min(h - cy, Math.round(qreg.h * sy2) + 24);
          var cd = ctx.getImageData(cx, cy, cw, ch);
          var small = document.createElement('canvas');
          small.width = cw; small.height = ch;
          small.getContext('2d').putImageData(cd, 0, 0);
          var cu = document.createElement('canvas');
          cu.width = cw * 3; cu.height = ch * 3;
          var cuc = cu.getContext('2d');
          cuc.imageSmoothingEnabled = true;
          cuc.drawImage(small, 0, 0, cu.width, cu.height);
          var cud = cuc.getImageData(0, 0, cu.width, cu.height);
          qr = root.jsQR(cud.data, cu.width, cu.height, { inversionAttempts: 'dontInvert' });
          return !!qr;
        });
      }
    } catch (e) {}
    if (!qr && fallbackQr) { qr = { data: fallbackQr, fromMeta: true }; }
    if (qr && qr.data) obj = parseLines(qr.data);

    /* 旧版载荷格式直接判为版本不符，不误报成篡改 */
    if (qr && qr.data && (/^VIDLAND SPECIMEN RECORD/.test(qr.data) || /^VLD\/SPEC\n/.test(qr.data) || /^VLD\/SPEC2/.test(qr.data))) {
      return { genuine: false, legacy: true, checks: [], qrText: qr.data, fields: obj, qrSource: qr.fromMeta ? 'meta' : 'image' };
    }

    var isVdl = !!qr && /^VLD\/SPEC3/.test(qr.data) && !!obj.T && !!obj.NO;
    checks.push({ key: 'checkQr', ok: isVdl });

    var core = obj ? AUTH.corePayload(toFields(obj)) : '';
    var expected = core ? AUTH.hash(core) : '';
    var authOk = !!expected && obj.AU === expected;
    checks.push({ key: 'checkAuth', ok: authOk });

    checks.push({
      key: 'checkPdf',
      ok: pdfAuth == null ? null : (!!obj && pdfAuth === expected)
    });

    var doc = obj && obj.NO ? String(obj.NO).toUpperCase().replace(/\s+/g, '') : '';
    var m = doc.match(/^VDL-([A-Z]{2})-([A-Z0-9]+)-(\d)$/);
    checks.push({
      key: 'checkSerial',
      ok: !!m && (+m[3]) === R.checkDigit(m[1] + m[2]),
      warn: true
    });

    var type = forcedType && R.SIZES[forcedType] ? forcedType : (obj && R.SIZES[obj.T] ? obj.T : 'id');
    var reg = R.REGIONS[type] || R.REGIONS.id;
    var sx = w / R.SIZES[type].w, sy = h / R.SIZES[type].h;

    /* 显性：大公印的朱红/金墨 */
    var sd = sample(ctx, reg.seal, sx, sy).data;
    var red = 0;
    for (var i = 0; i < sd.length; i += 4) {
      if (sd[i] > 105 && sd[i] > sd[i + 1] * 1.22 && sd[i] > sd[i + 2] * 1.22) red++;
    }
    checks.push({ key: 'checkSeal', ok: red > (sd.length / 4) * 0.008 });

    /* 显性：全息带的色散 */
    var hd = sample(ctx, reg.holo, sx, sy).data;
    var n = hd.length / 4, sr = 0, sg = 0, sb = 0;
    for (var j = 0; j < hd.length; j += 4) { sr += hd[j]; sg += hd[j + 1]; sb += hd[j + 2]; }
    sr /= n; sg /= n; sb /= n;
    var vr = 0, vg = 0, vb = 0;
    for (var k = 0; k < hd.length; k += 4) {
      vr += Math.pow(hd[k] - sr, 2); vg += Math.pow(hd[k + 1] - sg, 2); vb += Math.pow(hd[k + 2] - sb, 2);
    }
    var spread = Math.sqrt((vr + vg + vb) / (3 * n));
    checks.push({ key: 'checkHolo', ok: spread > 0.35, spread: spread });

    /* 显性：微缩文字的高频边缘 */
    var md = sample(ctx, reg.micro, sx, sy).data;
    var edges = 0, cells = 0;
    for (var p = 4; p < md.length; p += 4) {
      var l1 = (md[p - 4] + md[p - 3] + md[p - 2]) / 3;
      var l2 = (md[p] + md[p + 1] + md[p + 2]) / 3;
      if (Math.abs(l1 - l2) > 18) edges++;
      cells++;
    }
    checks.push({ key: 'checkMicro', ok: cells > 0 && edges / cells > 0.012 });

    /* 显性签证结论印：APPROVED 偏绿，NOT APPROVED 偏红 */
    if (type === 'visa' && reg.decision) {
      var dd = sample(ctx, reg.decision, sx, sy).data;
      var greenish = 0, reddish = 0;
      for (var q = 0; q < dd.length; q += 4) {
        if (dd[q + 1] > dd[q] * 1.12 && dd[q + 1] > dd[q + 2] * 1.05) greenish++;
        if (dd[q] > dd[q + 1] * 1.22 && dd[q] > dd[q + 2] * 1.22) reddish++;
      }
      var expectApproved = !obj.DC || obj.DC === '1';
      checks.push({
        key: 'checkDecision',
        ok: expectApproved ? (greenish > reddish) : (reddish > greenish)
      });
    } else {
      checks.push({ key: 'checkDecision', ok: null });
    }

    /* 隐性核心：ECDSA 数字签名验签（私钥只在官方内核，外部无法签发） */
    var sigSource = (obj && obj.SG) ? 'qr' : (pdfSig ? 'meta' : '');
    var sig = sigSource === 'qr' ? obj.SG : (pdfSig || '');
    var sigOk = await verifySignature(core, sig);
    checks.push({ key: 'checkSig', ok: sigOk });

    /* 显性防伪：印章、全息、微缩、结论印 */
    var overtKeys = ['checkSeal', 'checkHolo', 'checkMicro', 'checkDecision'];
    var overtOk = checks.filter(function (c) { return overtKeys.indexOf(c.key) >= 0; })
      .every(function (c) { return c.ok !== false; });

    /* 结构类检查（载荷/AUTH/PDF/编号）是否被改动 */
    var structurallySound = isVdl && authOk && overtOk &&
      checks.filter(function (c) { return c.key === 'checkPdf'; })
        .every(function (c) { return c.ok !== false; });

    var genuine = structurallySound && sigOk;
    var verdict = 'genuine';
    if (!genuine) {
      /* 载荷完整、显性到位、但签名无效 = 外部高仿件（非篡改） */
      verdict = structurallySound ? 'counterfeit' : 'tampered';
    }
    return {
      genuine: genuine, verdict: verdict, checks: checks, qrText: qr && qr.data, fields: obj,
      qrSource: qr && qr.fromMeta ? 'meta' : 'image', sigSource: sigSource
    };
  }

  function fromImageFile(file) {
    return new Promise(function (resolve, reject) {
      var fr = new FileReader();
      fr.onerror = function () { reject(new Error('read failed')); };
      fr.onload = function () {
        loadImage(String(fr.result)).then(function (im) {
          var cv = document.createElement('canvas');
          cv.width = im.naturalWidth; cv.height = im.naturalHeight;
          cv.getContext('2d').drawImage(im, 0, 0);
          analyze(cv, null).then(function (res) {
            res.fileKind = 'image';
            resolve(res);
          }).catch(reject);
        }).catch(reject);
      };
      fr.readAsDataURL(file);
    });
  }

  function pdfImageBlobs(latin, bytes) {
    var out = [], idx = 0;
    while ((idx = latin.indexOf('/Subtype /Image', idx)) >= 0) {
      var st = latin.indexOf('stream', idx);
      if (st < 0) break;
      var start = st + 6;
      if (latin.charAt(start) === '\r') start++;
      if (latin.charAt(start) === '\n') start++;
      var end = latin.indexOf('\nendstream', start);
      if (end < 0) end = latin.indexOf('endstream', start);
      if (end > start) out.push(new Blob([bytes.slice(start, end)], { type: 'image/jpeg' }));
      idx = (end > idx ? end : st) + 9;
    }
    return out;
  }

  function fromPdfFile(file) {
    return file.arrayBuffer().then(function (buf) {
      var bytes = new Uint8Array(buf);
      var latin = '';
      for (var i = 0; i < bytes.length; i++) latin += String.fromCharCode(bytes[i]);
      var am = latin.match(/\/VDLAuth\s*\(([^)]*)\)/);
      var pdfAuth = am ? am[1] : null;
      var sm = latin.match(/\/VDLSig\s*\(([^)]*)\)/);
      var pdfSig = sm ? sm[1] : '';
      var vm = latin.match(/\/VDLVer\s*\(([^)]*)\)/);
      var qm = latin.match(/\/VDLQR\s*\(([^)]*)\)/);
      var metaQr = '';
      if (qm) {
        try { metaQr = decodeURIComponent(escape(atob(qm[1]))); }
        catch (e) { metaQr = ''; }
      }

      var blobs = pdfImageBlobs(latin, bytes);
      if (!blobs.length) throw new Error('PDF 内未找到图像流');

      var chain = Promise.resolve(null);
      blobs.forEach(function (blob) {
        chain = chain.then(function (prev) {
          if (prev && (prev.qrText || prev.legacy)) return prev;
          return loadImage(URL.createObjectURL(blob)).then(function (im) {
            var cv = document.createElement('canvas');
            cv.width = im.naturalWidth; cv.height = im.naturalHeight;
            cv.getContext('2d').drawImage(im, 0, 0);
            return analyze(cv, pdfAuth, metaQr, null, pdfSig);
          });
        }).catch(function () { return prev; });
      });
      return chain.then(function (res) {
        if (!res) throw new Error('PDF 图像无法解码');
        res.fileKind = 'pdf';
        res.pdfVersion = vm ? vm[1] : null;
        res.pdfAuthFound = pdfAuth != null;
        res.unsupportedPdf = !pdfAuth || !vm || (vm[1] !== '2' && vm[1] !== '3');
        return res;
      });
    });
  }

  function check(file) {
    if (!file) return Promise.reject(new Error('no file'));
    if (file.type === 'application/pdf' || /\.pdf$/i.test(file.name)) return fromPdfFile(file);
    if (/^image\//.test(file.type)) return fromImageFile(file);
    return Promise.reject(new Error('unsupported file'));
  }

  root.VDLVerify = { BUILD: '10', check: check, analyze: analyze, parseLines: parseLines };
})(window);
