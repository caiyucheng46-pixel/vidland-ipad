/*
 * 维兰德公国 · 证件制发终端 · 画布渲染核心
 * ------------------------------------------------------------
 * 版面文字强制英文；界面语言只影响左侧操作面板。
 * 五类证件：ID / Passport / Visa(C,D) / PR / TR。
 * 显性防伪：国徽水印、雕版扭索纹、全息带、安全线、微缩文字、大公印、真 QR。
 * 隐性防伪：QR 内 AUTH 哈希、PDF 元数据、极淡 UV 点阵。
 */
(function (root) {
  'use strict';

  var I18N = root.VDL_I18N;
  var AUTH = root.VDLAuth;
  var T = function (k, lang) { return I18N.t(k, lang); };
  var DOC_LANG = 'en';

  var SANS = '"Segoe UI","Helvetica Neue","Microsoft YaHei","Noto Sans CJK SC",sans-serif';
  var SERIF = '"Georgia","Times New Roman","Songti SC","Noto Serif CJK SC",serif';
  var MONO = '"Consolas","Courier New",monospace';

  var CARD = { w: 1012, h: 640 };
  var SIZES = {
    id: CARD,
    passport: { w: 1240, h: 880 },
    visa: { w: 1080, h: 760 },
    pr: CARD,
    tr: CARD
  };
  var SCALE = 2;

  var PAL = {
    id: {
      bg1: '#fbf7ec', bg2: '#eee2c7', line: '#20374a',
      accent: '#a9853f', ink: '#1b2c3c', soft: '#6f7b83'
    },
    passport: {
      bg1: '#fbf4e2', bg2: '#e9dabc', line: '#2f3f35',
      accent: '#9b7a36', ink: '#233026', soft: '#777a63'
    },
    visa: {
      bg1: '#fbf8ee', bg2: '#e7dfc9', line: '#1e3b50',
      accent: '#a27d36', ink: '#1a3242', soft: '#6c7e88'
    },
    pr: {
      bg1: '#f3f6ec', bg2: '#dce7d2', line: '#24422f',
      accent: '#9c7b32', ink: '#1c3526', soft: '#657a68'
    },
    tr: {
      bg1: '#f2f5f7', bg2: '#dbe3e9', line: '#2b465b',
      accent: '#8e9aa3', ink: '#22394a', soft: '#6d7f8b'
    }
  };

  var SEAL_LEGEND = 'GRAND DUCAL SEAL · VIDLAND';
  var SEAL_FOOT = 'VIDLANDIA · MDCCCLXXI';
  var SEAL_MOTTO = 'FIDES · ORDO · DIGNITAS';

  var REGIONS = {
    id: { qr: { x: 846, y: 124, w: 118, h: 118 }, seal: { x: 772, y: 410, w: 100, h: 104 }, holo: { x: 36, y: 368, w: 192, h: 28 }, micro: { x: 40, y: 500, w: 930, h: 10 } },
    passport: { qr: { x: 1080, y: 140, w: 116, h: 116 }, seal: { x: 1050, y: 500, w: 120, h: 120 }, holo: { x: 44, y: 472, w: 248, h: 26 }, micro: { x: 48, y: 740, w: 1140, h: 10 } },
    visa: { qr: { x: 892, y: 124, w: 120, h: 120 }, seal: { x: 870, y: 270, w: 120, h: 120 }, holo: { x: 40, y: 360, w: 184, h: 26 }, micro: { x: 44, y: 630, w: 990, h: 10 }, decision: { x: 872, y: 468, w: 160, h: 56 } },
    pr: { qr: { x: 846, y: 128, w: 118, h: 118 }, seal: { x: 772, y: 410, w: 100, h: 104 }, holo: { x: 36, y: 368, w: 192, h: 28 }, micro: { x: 40, y: 500, w: 930, h: 10 } },
    tr: { qr: { x: 846, y: 128, w: 118, h: 118 }, seal: { x: 650, y: 410, w: 100, h: 104 }, holo: { x: 36, y: 368, w: 192, h: 28 }, micro: { x: 40, y: 500, w: 930, h: 10 } }
  };

  var imgCache = {};
  var noiseCache = {};

  /* ---------------- 文案与鉴权载荷 ---------------- */

  function ov(s, key, defaultKey) {
    var o = s && s.overrides;
    if (o && typeof o[key] === 'string' && o[key].trim() !== '') return o[key];
    return T(defaultKey || key, DOC_LANG);
  }

  function titleFor(s, type) {
    return ov(s, 'title_' + type, 'type' + type.charAt(0).toUpperCase() + type.slice(1));
  }

  function issuerName(s) {
    if (s.overrides && typeof s.overrides.issuerName === 'string' && s.overrides.issuerName.trim() !== '') {
      return s.overrides.issuerName;
    }
    var k = 'issuer' + String(s.issuer || 'supreme').charAt(0).toUpperCase() + String(s.issuer || 'supreme').slice(1);
    return T(k, DOC_LANG);
  }

  function qrFields(s) {
    return {
      type: s.type,
      docNo: s.docNo || '',
      name: s.name || '',
      roman: s.roman || '',
      sex: s.sex || '',
      dob: s.dob || '',
      nat: s.nat || '',
      issuer: issuerName(s),
      status: s.category || '',
      decision: s.decision || 'APPROVED',
      place: s.place || '',
      issue: s.issue || '',
      expiry: s.expiry || ''
    };
  }

  function qrPayload(s) {
    var core = AUTH.corePayload(qrFields(s));
    var head = 'VLD/SPEC3\n' + core + '\nAU=' + AUTH.hash(core);
    return s && s.seal ? head + '\nSG=' + s.seal : head;
  }

  /* ---------------- 基础几何 ---------------- */

  function rr(ctx, x, y, w, h, r) {
    r = Math.min(r, w / 2, h / 2);
    ctx.beginPath();
    ctx.moveTo(x + r, y);
    ctx.lineTo(x + w - r, y);
    ctx.quadraticCurveTo(x + w, y, x + w, y + r);
    ctx.lineTo(x + w, y + h - r);
    ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
    ctx.lineTo(x + r, y + h);
    ctx.quadraticCurveTo(x, y + h, x, y + h - r);
    ctx.lineTo(x, y + r);
    ctx.quadraticCurveTo(x, y, x + r, y);
    ctx.closePath();
  }

  function fillRR(ctx, x, y, w, h, r, color) {
    ctx.save(); ctx.fillStyle = color; rr(ctx, x, y, w, h, r); ctx.fill(); ctx.restore();
  }

  function strokeRR(ctx, x, y, w, h, r, color, width) {
    ctx.save(); ctx.strokeStyle = color; ctx.lineWidth = width || 1;
    rr(ctx, x, y, w, h, r); ctx.stroke(); ctx.restore();
  }

  function padRight(s, n, ch) {
    s = String(s); ch = ch || ' ';
    while (s.length < n) s += ch;
    return s;
  }

  function hash(str) {
    var h = 2166136261;
    str = String(str);
    for (var i = 0; i < str.length; i++) { h ^= str.charCodeAt(i); h = Math.imul(h, 16777619); }
    return h >>> 0;
  }

  function rng(seed) {
    var a = seed >>> 0;
    return function () {
      a = (a + 0x6D2B79F5) | 0;
      var t = Math.imul(a ^ (a >>> 15), 1 | a);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  function getImg(src) {
    if (!src) return null;
    if (!imgCache[src]) { var im = new Image(); im.src = src; imgCache[src] = im; }
    return imgCache[src];
  }

  function fitFont(ctx, text, maxW, size, min, weight, family) {
    weight = weight || '600'; family = family || SANS;
    ctx.font = weight + ' ' + size + 'px ' + family;
    while (size > (min || 10) && ctx.measureText(text).width > maxW) {
      size -= 1; ctx.font = weight + ' ' + size + 'px ' + family;
    }
    return size;
  }

  function drawSpaced(ctx, text, x, y, spacing) {
    for (var i = 0; i < text.length; i++) {
      ctx.fillText(text.charAt(i), x, y);
      x += ctx.measureText(text.charAt(i)).width + (spacing || 0);
    }
  }

  function monoLine(ctx, text, x, y, maxW, size, color) {
    var s = size;
    ctx.fillStyle = color; ctx.textAlign = 'left'; ctx.textBaseline = 'alphabetic';
    ctx.font = '700 ' + s + 'px ' + MONO;
    var sp = 0.8;
    var width = function () {
      var w = 0;
      for (var i = 0; i < text.length; i++) w += ctx.measureText(text.charAt(i)).width + sp;
      return w;
    };
    while (s > 9 && width() > maxW) { s -= 0.5; ctx.font = '700 ' + s + 'px ' + MONO; }
    var avail = maxW - width();
    if (avail > 0) sp += Math.min(avail / Math.max(text.length - 1, 1), 2.4);
    drawSpaced(ctx, text, x, y, sp);
  }

  /* ---------------- 华贵国徽 ---------------- */

  function star(ctx, cx, cy, ro, ri, color, pts) {
    ctx.save(); ctx.translate(cx, cy); ctx.fillStyle = color;
    ctx.beginPath();
    for (var i = 0; i < pts * 2; i++) {
      var a = -Math.PI / 2 + i * Math.PI / pts;
      var r = i % 2 ? ri : ro;
      var x = Math.cos(a) * r, y = Math.sin(a) * r;
      if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
    }
    ctx.closePath(); ctx.fill(); ctx.restore();
  }

  function drawEmblem(ctx, cx, cy, size, p, alpha) {
    var k = size / 64;
    ctx.save();
    ctx.translate(cx, cy); ctx.scale(k, k);
    ctx.globalAlpha = alpha == null ? 1 : alpha;
    ctx.lineJoin = 'round'; ctx.lineCap = 'round';

    /* 放射金线 */
    ctx.strokeStyle = p.accent; ctx.globalAlpha *= 0.34;
    for (var i = 0; i < 24; i++) {
      var a = i * Math.PI / 12;
      ctx.lineWidth = i % 2 ? 0.7 : 1.3;
      ctx.beginPath();
      ctx.moveTo(Math.cos(a) * 21, Math.sin(a) * 21);
      ctx.lineTo(Math.cos(a) * 29, Math.sin(a) * 29);
      ctx.stroke();
    }
    ctx.globalAlpha = alpha == null ? 1 : alpha;

    /* 外圈与珠点 */
    ctx.strokeStyle = p.accent; ctx.lineWidth = 1.6;
    ctx.beginPath(); ctx.arc(0, 0, 27, 0, Math.PI * 2); ctx.stroke();
    ctx.fillStyle = p.accent;
    for (var j = 0; j < 32; j++) {
      var a2 = j * Math.PI / 16;
      ctx.beginPath(); ctx.arc(Math.cos(a2) * 29, Math.sin(a2) * 29, 1.15, 0, Math.PI * 2); ctx.fill();
    }

    /* 月桂枝 */
    ctx.save(); ctx.strokeStyle = p.accent; ctx.fillStyle = p.accent; ctx.lineWidth = 1.35;
    for (var s = -1; s <= 1; s += 2) {
      ctx.beginPath();
      for (var t = 0; t <= 16; t++) {
        var f = t / 16, ang = 1.42 - f * 1.55;
        var x = s * Math.cos(ang) * 22, y = Math.sin(ang) * 22;
        if (t === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
      }
      ctx.stroke();
      for (var l = 0; l < 7; l++) {
        var lf = l / 6, la = 1.36 - lf * 1.42;
        ctx.save();
        ctx.translate(s * Math.cos(la) * 22, Math.sin(la) * 22);
        ctx.rotate((s > 0 ? la : Math.PI - la) + 0.8);
        ctx.beginPath(); ctx.ellipse(0, 0, 4.5, 1.6, 0, 0, Math.PI * 2); ctx.fill();
        ctx.restore();
      }
    }
    ctx.restore();

    /* 冠冕 */
    ctx.fillStyle = p.accent;
    ctx.beginPath();
    ctx.moveTo(-15, -8); ctx.lineTo(-15, -18); ctx.lineTo(-7.5, -11);
    ctx.lineTo(0, -25); ctx.lineTo(7.5, -11); ctx.lineTo(15, -18);
    ctx.lineTo(15, -8); ctx.closePath(); ctx.fill();
    ctx.fillRect(-16, -9, 32, 4);
    [[-15, -19, '#9c2222'], [0, -26, '#2b5f8a'], [15, -19, '#9c2222']].forEach(function (d) {
      ctx.fillStyle = d[2];
      ctx.beginPath(); ctx.arc(d[0], d[1], 2.3, 0, Math.PI * 2); ctx.fill();
    });

    /* 盾牌 */
    ctx.save(); ctx.translate(0, 4);
    ctx.fillStyle = '#e9dcc0'; ctx.strokeStyle = p.accent; ctx.lineWidth = 1.7;
    ctx.beginPath();
    ctx.moveTo(-14, -10); ctx.lineTo(14, -10); ctx.lineTo(14, 2);
    ctx.quadraticCurveTo(14, 14, 0, 20);
    ctx.quadraticCurveTo(-14, 14, -14, 2); ctx.closePath();
    ctx.fill(); ctx.stroke();
    ctx.strokeStyle = '#9c2222'; ctx.lineWidth = 3.4;
    ctx.beginPath(); ctx.moveTo(0, -8); ctx.lineTo(0, 16); ctx.moveTo(-11, 0); ctx.lineTo(11, 0); ctx.stroke();
    star(ctx, 0, 0, 5.6, 2.4, p.accent, 5);
    ctx.restore();

    /* 铭带 */
    ctx.fillStyle = '#f4ead3'; ctx.strokeStyle = p.accent; ctx.lineWidth = 0.9;
    ctx.beginPath();
    ctx.moveTo(-21, 20); ctx.lineTo(21, 20); ctx.lineTo(16, 27); ctx.lineTo(-16, 27); ctx.closePath();
    ctx.fill(); ctx.stroke();
    ctx.fillStyle = p.line;
    ctx.font = '700 6.2px ' + SERIF;
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.fillText('VIDLAND', 0, 23.5);

    ctx.restore();
  }

  /* ---------------- 底纹与防伪零件 ---------------- */

  function getNoise(w, h) {
    var key = w + 'x' + h;
    if (noiseCache[key]) return noiseCache[key];
    var c = document.createElement('canvas'); c.width = w; c.height = h;
    var x = c.getContext('2d');
    var img = x.createImageData(w, h);
    var r = rng(20261121);
    for (var i = 0; i < img.data.length; i += 4) {
      var v = 110 + Math.floor(r() * 100);
      img.data[i] = v; img.data[i + 1] = v; img.data[i + 2] = v;
      img.data[i + 3] = Math.floor(r() * 18);
    }
    x.putImageData(img, 0, 0);
    noiseCache[key] = c; return c;
  }

  function guilloche(ctx, cx, cy, radius, color, alpha, petals, phase) {
    ctx.save();
    ctx.globalAlpha = alpha; ctx.strokeStyle = color; ctx.lineWidth = 0.7;
    for (var k = 0; k < 3; k++) {
      ctx.beginPath();
      for (var i = 0; i <= 540; i++) {
        var a = i * Math.PI * 2 / 540;
        var r2 = radius * (0.84 + 0.085 * Math.cos(petals * a + phase + k * 2.1) +
          0.018 * Math.sin((petals * 2) * a + k));
        var x = cx + Math.cos(a) * r2, y = cy + Math.sin(a) * r2 * 0.82;
        if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
      }
      ctx.closePath(); ctx.stroke();
    }
    ctx.restore();
  }

  function microStrip(ctx, x, y, w, text, color) {
    ctx.save();
    ctx.fillStyle = color; ctx.font = '700 5px ' + SANS;
    ctx.textBaseline = 'middle';
    var step = ctx.measureText(text + ' ').width;
    for (var px = x; px < x + w; px += step) ctx.fillText(text, px, y);
    ctx.restore();
  }

  function holo(ctx, x, y, w, h, intensity) {
    if (!intensity || intensity <= 0) return;
    ctx.save();
    rr(ctx, x, y, w, h, 2); ctx.clip();
    var g = ctx.createLinearGradient(x, y, x + w, y + h);
    var a = intensity / 100;
    g.addColorStop(0, 'rgba(255,226,158,' + (0.26 * a) + ')');
    g.addColorStop(0.35, 'rgba(154,220,196,' + (0.24 * a) + ')');
    g.addColorStop(0.7, 'rgba(168,196,244,' + (0.24 * a) + ')');
    g.addColorStop(1, 'rgba(246,213,158,' + (0.26 * a) + ')');
    ctx.globalCompositeOperation = 'screen'; ctx.fillStyle = g; ctx.fillRect(x, y, w, h);
    ctx.restore();
  }

  function securityThread(ctx, x, y, h, text, p) {
    ctx.save();
    ctx.fillStyle = 'rgba(255,255,255,0.26)'; ctx.fillRect(x, y, 13, h);
    ctx.strokeStyle = p.accent; ctx.globalAlpha = 0.30; ctx.lineWidth = 0.7;
    ctx.strokeRect(x, y, 13, h);
    ctx.translate(x + 6.5, y + h / 2); ctx.rotate(-Math.PI / 2);
    ctx.globalAlpha = 0.34; ctx.fillStyle = p.line;
    ctx.font = '700 7px ' + SANS; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    for (var py = -h / 2; py < h / 2; py += 130) ctx.fillText(text, 0, py);
    ctx.restore();
  }

  function uvPattern(ctx, w, h, p) {
    /* 非显性：低到几乎看不见的荧光点阵，普通打印/截图会丢失 */
    ctx.save();
    ctx.globalAlpha = 0.045;
    ctx.fillStyle = '#6fbf9a';
    var x0 = w - 56, y0 = h - 92;
    for (var r = 0; r < 6; r++) {
      for (var c = 0; c < 6; c++) {
        if ((r + c) % 2 === 0) ctx.fillRect(x0 + c * 5, y0 + r * 5, 2, 2);
      }
    }
    ctx.restore();
  }

  function engravedLines(ctx, x, y, w, h, p, alpha) {
    /* 雕版式平行细线：照片周围的浅浮雕底纹 */
    ctx.save();
    ctx.beginPath(); ctx.rect(x - 16, y - 16, w + 32, h + 32); ctx.clip();
    ctx.strokeStyle = p.line; ctx.lineWidth = 0.45;
    ctx.globalAlpha = alpha == null ? 0.07 : alpha;
    for (var i = -h; i < w + h; i += 7) {
      ctx.beginPath();
      ctx.moveTo(x - 16 + i, y - 16);
      ctx.bezierCurveTo(x - 16 + i + 26, y + h * 0.32, x - 16 + i - 26, y + h * 0.68, x - 16 + i, y + h + 16);
      ctx.stroke();
    }
    ctx.restore();
  }

  function drawDecisionStamp(ctx, x, y, w, h, decision, p) {
    var approved = String(decision || 'APPROVED').toUpperCase() === 'APPROVED';
    var ink = approved ? '#2f6b4a' : '#9c2222';
    var soft = approved ? '#6fae86' : '#c4594b';
    ctx.save();
    ctx.translate(x + w / 2, y + h / 2);
    ctx.globalAlpha = 0.90;
    strokeRR(ctx, -w / 2, -h / 2, w, h, 4, ink, 1.6);
    strokeRR(ctx, -w / 2 + 4, -h / 2 + 4, w - 8, h - 8, 2, soft, 0.7);
    ctx.fillStyle = ink;
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    var txt = approved ? 'APPROVED' : 'NOT APPROVED';
    var fs = fitFont(ctx, txt, w - 20, approved ? 17 : 14, 9, '700', SERIF);
    ctx.font = '700 ' + fs + 'px ' + SERIF;
    ctx.fillText(txt, 0, -3);
    ctx.font = '700 7px ' + SANS;
    ctx.fillText('GRAND DUCAL SEAL · VLD', 0, 15);
    /* 隐性：结论对应的极淡色点阵 */
    ctx.globalAlpha = 0.10;
    ctx.fillStyle = approved ? '#6fbf9a' : '#c4594b';
    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 10; c++) {
        if ((r + c) % 3 === 0) ctx.fillRect(-w / 2 + 8 + c * 14, h / 2 + 3 + r * 2, 2, 2);
      }
    }
    ctx.restore();
  }

  function drawFrame(ctx, w, h, p) {
    ctx.save();
    strokeRR(ctx, 14, 14, w - 28, h - 28, 3, p.accent, 0.9);
    ctx.globalAlpha = 0.42;
    strokeRR(ctx, 19, 19, w - 38, h - 38, 2, p.line, 0.6);
    ctx.globalAlpha = 0.75; ctx.strokeStyle = p.accent; ctx.lineWidth = 1.25;
    [[28, 44, 28, 28], [w - 28, 44, w - 44, 28],
     [28, h - 44, 28, h - 28], [w - 28, h - 44, w - 44, h - 28]].forEach(function (c) {
      ctx.beginPath(); ctx.moveTo(c[0], c[1]); ctx.lineTo(c[2], c[1]);
      ctx.moveTo(c[0], c[1]); ctx.lineTo(c[0], c[3]); ctx.stroke();
    });
    ctx.restore();
  }

  function drawSpecimen(ctx, x, y, w, s) {
    var word = ov(s, 'specimenText', 'specimen');
    var sub = ov(s, 'notValidText', 'notValid');
    ctx.save();
    fillRR(ctx, x, y, w, 40, 3, 'rgba(255,250,242,0.86)');
    strokeRR(ctx, x, y, w, 40, 3, '#9c2222', 1.25);
    ctx.fillStyle = '#9c2222'; ctx.textAlign = 'left'; ctx.textBaseline = 'middle';
    var fs = fitFont(ctx, word, w - 24, 15, 9, '700', SERIF);
    ctx.font = '700 ' + fs + 'px ' + SERIF; ctx.fillText(word, x + 12, y + 14);
    ctx.font = '600 8px ' + SANS; ctx.fillText(sub, x + 12, y + 29);
    ctx.restore();
  }

  function drawQR(ctx, x, y, size, text, p) {
    ctx.save();
    fillRR(ctx, x - 7, y - 7, size + 14, size + 34, 3, 'rgba(255,253,248,0.88)');
    if (!root.qrcode) { ctx.restore(); return; }
    var q;
    try { q = root.qrcode(0, 'M'); q.addData(text); q.make(); }
    catch (e) { ctx.restore(); return; }
    var n = q.getModuleCount(), quiet = 4, total = n + quiet * 2, cell = size / total;
    ctx.fillStyle = '#fffdf8'; ctx.fillRect(x, y, size, size);
    ctx.fillStyle = p.ink;
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        if (!q.isDark(r, c)) continue;
        var x0 = Math.floor((c + quiet) * cell), x1 = Math.floor((c + quiet + 1) * cell);
        var y0 = Math.floor((r + quiet) * cell), y1 = Math.floor((r + quiet + 1) * cell);
        ctx.fillRect(x + x0, y + y0, x1 - x0, y1 - y0);
      }
    }
    strokeRR(ctx, x, y, size, size, 2, p.accent, 0.9);
    ctx.fillStyle = p.soft; ctx.font = '700 8px ' + SANS;
    ctx.textAlign = 'center'; ctx.textBaseline = 'alphabetic';
    ctx.fillText('SCAN · PERSONAL RECORD', x + size / 2, y + size + 15);
    ctx.restore();
  }

  /* ---------------- MRZ ---------------- */

  function compactDate(v) {
    var m = String(v || '').match(/(\d{4})\D?(\d{1,2})\D?(\d{1,2})/);
    if (!m) return '000101';
    return m[1].slice(2) + ('0' + m[2]).slice(-2) + ('0' + m[3]).slice(-2);
  }

  function cleanMrz(v) {
    return String(v || '').toUpperCase().replace(/[^A-Z0-9 ]/g, '').replace(/\s+/g, '<');
  }

  function checkDigit(s) {
    var w = [7, 3, 1], sum = 0;
    for (var i = 0; i < s.length; i++) {
      var c = s.charAt(i);
      var val = c === '<' ? 0 : (c >= '0' && c <= '9' ? +c : c.charCodeAt(0) - 55);
      if (isNaN(val)) val = 0;
      sum += val * w[i % 3];
    }
    return sum % 10;
  }

  function makeMRZ(s) {
    var name = cleanMrz(s.roman || s.name || 'VIDLAND BEARER') || 'VIDLAND<BEARER';
    var no = String(s.docNo || 'VDL0000000').toUpperCase().replace(/[^A-Z0-9]/g, '') || 'VDL0000000';
    var data = no + compactDate(s.dob) + compactDate(s.expiry) +
      String(s.sex || 'X').toUpperCase().charAt(0) + 'VLD';
    return [
      padRight('P<VDL' + name, 44, '<').slice(0, 44),
      padRight(data, 43, '<').slice(0, 43) + checkDigit(data)
    ];
  }

  function drawMRZ(ctx, x, y, w, h, s, p) {
    ctx.save();
    fillRR(ctx, x, y, w, h, 3, 'rgba(255,255,252,0.90)');
    strokeRR(ctx, x, y, w, h, 3, p.line, 0.8);
    ctx.fillStyle = p.soft; ctx.font = '700 8px ' + SANS;
    ctx.textAlign = 'left'; ctx.textBaseline = 'alphabetic';
    ctx.fillText(ov(s, 'mrzTitleText', 'mrzTitle'), x + 12, y + 15);
    var lines = makeMRZ(s);
    monoLine(ctx, lines[0], x + 12, y + h * 0.58, w - 24, 16, p.ink);
    monoLine(ctx, lines[1], x + 12, y + h * 0.86, w - 24, 16, p.ink);
    ctx.restore();
  }

  /* ---------------- 大公印 / 照片 / 签字 ---------------- */

  function drawSealTextured(ctx, cx, cy, r, kind, s) {
    var dim = Math.ceil((r + 8) * 2);
    var tmp = document.createElement('canvas');
    tmp.width = dim * SCALE; tmp.height = dim * SCALE;
    var tc = tmp.getContext('2d'); tc.scale(SCALE, SCALE);
    var o = s.overrides || {};

    if (kind === 'supreme') {
      if (!root.VDLSupremeSeal) return;
      root.VDLSupremeSeal.draw(tc, dim / 2, dim / 2, r, {
        tilt: 0, alpha: 0.92,
        legend: o.sealLegend || SEAL_LEGEND,
        foot: o.sealFoot || SEAL_FOOT,
        motto: o.sealMotto || SEAL_MOTTO
      });
    } else {
      if (!root.VidlandSeals) return;
      root.VidlandSeals.drawSeal(tc, dim / 2, dim / 2, r, kind, { tilt: 0, alpha: 0.88 });
    }

    tc.save(); tc.globalCompositeOperation = 'destination-out'; tc.fillStyle = '#000';
    var rand = rng(hash(kind + '|' + r)), n = Math.floor(r * 2.2);
    for (var i = 0; i < n; i++) {
      var a = rand() * Math.PI * 2, rr2 = Math.sqrt(rand()) * r;
      tc.globalAlpha = 0.16 + rand() * 0.38;
      tc.beginPath(); tc.arc(dim / 2 + Math.cos(a) * rr2, dim / 2 + Math.sin(a) * rr2,
        0.35 + rand() * 1.1, 0, Math.PI * 2); tc.fill();
    }
    tc.restore();
    ctx.save(); ctx.fillStyle = 'rgba(169,133,63,0.07)';
    ctx.beginPath(); ctx.arc(cx, cy, r + 9, 0, Math.PI * 2); ctx.fill(); ctx.restore();
    ctx.drawImage(tmp, cx - dim / 2, cy - dim / 2, dim, dim);
  }

  function drawCover(ctx, img, x, y, w, h) {
    var iw = img.naturalWidth, ih = img.naturalHeight;
    if (!iw || !ih) return;
    var sc = Math.max(w / iw, h / ih), dw = iw * sc, dh = ih * sc;
    ctx.drawImage(img, x + (w - dw) / 2, y + (h - dh) / 2, dw, dh);
  }

  function drawContain(ctx, img, x, y, w, h) {
    var iw = img.naturalWidth, ih = img.naturalHeight;
    if (!iw || !ih) return;
    var sc = Math.min(w / iw, h / ih), dw = iw * sc, dh = ih * sc;
    ctx.drawImage(img, x + (w - dw) / 2, y + (h - dh) / 2, dw, dh);
  }

  function drawPhoto(ctx, x, y, w, h, s, p) {
    /* 双证明帧：正脸 + 裸照核验，同框并列，构成不可分割的身份证据。 */
    if (s && s.nudePhoto) {
      var gap = 6;
      var half = Math.floor((w - gap) / 2);
      drawSingleProof(ctx, x, y, half, h, s.photo, s, p, 'FACE');
      drawSingleProof(ctx, x + half + gap, y, w - half - gap, h,
                      s.nudePhoto, s, p, 'BODY');
      return;
    }
    return drawSingleProof(ctx, x, y, w, h, s && s.photo, s, p, null);
  }

  function drawSingleProof(ctx, x, y, w, h, src, s, p, tag) {
    ctx.save();
    var g = ctx.createLinearGradient(x, y, x, y + h);
    g.addColorStop(0, '#dcd9cf'); g.addColorStop(1, '#c8c9c1');
    ctx.fillStyle = g; ctx.fillRect(x, y, w, h);
    var img = getImg(src);
    if (img && img.complete && img.naturalWidth) {
      ctx.save(); ctx.beginPath(); ctx.rect(x, y, w, h); ctx.clip();
      try { ctx.filter = 'grayscale(0.10) contrast(1.05) sepia(0.04)'; } catch (e) {}
      drawCover(ctx, img, x, y, w, h);
      try { ctx.filter = 'none'; } catch (e) {}
      ctx.restore();
    } else {
      ctx.save(); ctx.fillStyle = '#b9bbc0';
      ctx.beginPath(); ctx.arc(x + w / 2, y + h * 0.36, w * 0.19, 0, Math.PI * 2); ctx.fill();
      ctx.beginPath(); ctx.ellipse(x + w / 2, y + h * 0.90, w * 0.35, h * 0.26, 0, Math.PI, Math.PI * 2); ctx.fill();
      ctx.fillStyle = '#737b80'; ctx.font = '700 10px ' + SANS;
      ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
      ctx.fillText(ov(s, 'labelPhoto', 'lPhoto'), x + w / 2, y + h - 16); ctx.restore();
    }
    ctx.save(); ctx.strokeStyle = p.accent; ctx.lineWidth = 1.4;
    ctx.strokeRect(x - 3, y - 3, w + 6, h + 6);
    ctx.globalAlpha = 0.55; ctx.lineWidth = 0.7;
    ctx.strokeRect(x - 6, y - 6, w + 12, h + 12); ctx.restore();
    if (tag) {
      ctx.save();
      ctx.fillStyle = 'rgba(9,22,35,.78)'; ctx.fillRect(x, y + h - 15, w, 15);
      ctx.fillStyle = '#e8dcc0'; ctx.font = '700 8px ' + SANS;
      ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
      ctx.fillText(tag, x + w / 2, y + h - 7);
      ctx.restore();
    }
    ctx.restore();
  }

  function drawSignature(ctx, x, y, w, h, s, p) {
    ctx.save();
    ctx.fillStyle = 'rgba(255,255,255,0.52)'; ctx.fillRect(x, y, w, h);
    ctx.strokeStyle = p.soft; ctx.globalAlpha = 0.38;
    ctx.setLineDash([3, 4]); ctx.lineWidth = 0.8;
    ctx.beginPath(); ctx.moveTo(x + 8, y + h - 9); ctx.lineTo(x + w - 8, y + h - 9); ctx.stroke();
    ctx.setLineDash([]); ctx.globalAlpha = 0.75;
    ctx.strokeStyle = p.accent; ctx.lineWidth = 0.7; ctx.strokeRect(x, y, w, h);
    var img = getImg(s.signature);
    if (img && img.complete && img.naturalWidth) {
      ctx.save(); ctx.beginPath(); ctx.rect(x, y, w, h); ctx.clip();
      drawContain(ctx, img, x + 6, y + 4, w - 12, h - 14); ctx.restore();
    } else {
      ctx.globalAlpha = 0.68; ctx.fillStyle = p.ink;
      var first = String(s.roman || 'Bearer').trim().split(/\s+/)[0] || 'Bearer';
      ctx.font = 'italic 26px ' + SERIF; ctx.textAlign = 'left'; ctx.textBaseline = 'middle';
      ctx.translate(x + 12, y + h * 0.52); ctx.rotate(-0.05);
      ctx.fillText('V. ' + first, 0, 0);
    }
    ctx.restore();
  }

  function field(ctx, x, y, w, label, value, p, opts) {
    opts = opts || {};
    ctx.save();
    ctx.fillStyle = p.soft; ctx.font = '700 ' + (opts.labelSize || 9) + 'px ' + SANS;
    ctx.textAlign = 'left'; ctx.textBaseline = 'alphabetic';
    ctx.fillText(label, x, y);
    var size = fitFont(ctx, String(value || '—'), w, opts.size || 17, opts.min || 11,
      opts.weight || '600', opts.serif ? SERIF : SANS);
    ctx.fillStyle = p.ink;
    ctx.font = (opts.weight || '600') + ' ' + size + 'px ' + (opts.serif ? SERIF : SANS);
    ctx.fillText(String(value || '—'), x, y + (opts.gap || 23));
    ctx.globalAlpha = 0.13; ctx.strokeStyle = p.line; ctx.lineWidth = 0.6;
    ctx.beginPath(); ctx.moveTo(x, y + (opts.gap || 23) + 5); ctx.lineTo(x + w, y + (opts.gap || 23) + 5); ctx.stroke();
    ctx.restore();
  }

  function header(ctx, w, type, s, p) {
    var hh = type === 'passport' ? 100 : 88;
    ctx.save();
    ctx.fillStyle = 'rgba(255,255,255,0.30)'; ctx.fillRect(0, 0, w, hh);
    drawEmblem(ctx, 42, 39, 40, p, 1);

    ctx.fillStyle = p.line;
    var fs = fitFont(ctx, ov(s, 'stateText', 'state'), w * 0.48, type === 'passport' ? 25 : 21, 12, '700', SERIF);
    ctx.font = '700 ' + fs + 'px ' + SERIF;
    ctx.textAlign = 'left'; ctx.textBaseline = 'alphabetic';
    ctx.fillText(ov(s, 'stateText', 'state'), 70, 38);
    ctx.fillStyle = p.soft; ctx.font = '600 10px ' + SANS;
    ctx.fillText(ov(s, 'registryText', 'registry'), 71, 56);

    ctx.textAlign = 'right'; ctx.fillStyle = p.line;
    var dt = titleFor(s, type);
    var dfs = fitFont(ctx, dt, w * 0.42, type === 'passport' ? 19 : 16, 10, '700', SANS);
    ctx.font = '700 ' + dfs + 'px ' + SANS; ctx.fillText(dt, w - 38, 39);
    ctx.fillStyle = p.accent; ctx.font = '600 9px ' + SANS;
    ctx.fillText(ov(s, 'specimenText', 'specimen') + ' · VLD', w - 38, 57);

    ctx.fillStyle = p.accent; ctx.fillRect(38, hh - 8, w - 76, 1.2);
    ctx.globalAlpha = 0.4; ctx.fillRect(38, hh - 5, w - 76, 0.5);
    ctx.restore();
  }

  function drawSecurity(ctx, w, h, p, type) {
    guilloche(ctx, w * (type === 'passport' ? 0.82 : 0.84), h * 0.33,
      type === 'passport' ? 170 : 140, p.line, 0.052, type === 'passport' ? 13 : 11, 0.5);
    guilloche(ctx, w * 0.14, h * 0.74, type === 'passport' ? 150 : 116,
      p.accent, 0.038, type === 'passport' ? 10 : 9, 1.4);
    drawEmblem(ctx, w * 0.72, h * 0.67, type === 'passport' ? 240 : 190, p, 0.045);
    securityThread(ctx, w - 24, 108, h - 210, 'VIDLAND · GRAND DUCAL SEAL · SPECIMEN', p);
    uvPattern(ctx, w, h, p);
  }

  /* ---------------- 五类版式 ---------------- */

  function drawId(ctx, w, h, s, p) {
    drawFrame(ctx, w, h, p); drawSecurity(ctx, w, h, p, 'id');
    header(ctx, w, 'id', s, p);
    engravedLines(ctx, 40, 124, 184, 232, p, 0.065);
    drawPhoto(ctx, 40, 124, 184, 232, s, p);
    holo(ctx, 36, 368, 192, 28, s.holo);
    drawQR(ctx, 846, 124, 118, qrPayload(s), p);

    field(ctx, 260, 158, 560, ov(s, 'labelName', 'lName'), s.name, p, { size: 23, serif: true });
    field(ctx, 260, 210, 560, ov(s, 'labelRoman', 'fldRoman'), s.roman, p, { size: 14, labelSize: 8 });
    field(ctx, 260, 268, 110, ov(s, 'labelSex', 'lSex'), s.sex, p, { size: 16 });
    field(ctx, 390, 268, 180, ov(s, 'labelDob', 'lDob'), s.dob, p, { size: 16 });
    field(ctx, 600, 268, 220, 'STATUS', s.category, p, { size: 16 });
    field(ctx, 260, 326, 580, ov(s, 'labelNo', 'lNo'), s.docNo, p, { size: 20, serif: true });
    field(ctx, 260, 386, 170, ov(s, 'labelIssue', 'lIssue'), s.issue, p, { size: 15 });
    field(ctx, 450, 386, 170, ov(s, 'labelExpiry', 'lExpiry'), s.expiry, p, { size: 15 });
    field(ctx, 640, 386, 200, ov(s, 'labelPlace', 'lPlace'), s.place, p, { size: 15 });
    microStrip(ctx, 40, 508, 930, 'VIDLAND SECURITY PRINT · GRAND DUCAL SEAL · SPECIMEN', p.soft);

    ctx.save(); ctx.fillStyle = p.soft; ctx.font = '700 9px ' + SANS;
    ctx.fillText(ov(s, 'labelSig', 'lSig'), 260, 442); ctx.restore();
    drawSignature(ctx, 260, 450, 300, 52, s, p);
    drawSealTextured(ctx, 822, 462, 50, s.issuer, s);
    drawSpecimen(ctx, 40, 462, 200, s);
    drawMRZ(ctx, 40, 520, 932, 96, s, p);
  }

  function drawPassport(ctx, w, h, s, p) {
    drawFrame(ctx, w, h, p); drawSecurity(ctx, w, h, p, 'passport');
    header(ctx, w, 'passport', s, p);
    engravedLines(ctx, 48, 140, 244, 320, p, 0.065);
    drawPhoto(ctx, 48, 140, 244, 320, s, p);
    holo(ctx, 44, 472, 248, 26, s.holo);
    drawQR(ctx, 1080, 140, 116, qrPayload(s), p);

    field(ctx, 360, 184, 680, ov(s, 'labelName', 'lName'), s.name, p, { size: 26, serif: true });
    field(ctx, 360, 240, 680, ov(s, 'labelRoman', 'fldRoman'), s.roman, p, { size: 15, labelSize: 9 });
    field(ctx, 360, 302, 140, ov(s, 'labelSex', 'lSex'), s.sex, p, { size: 17 });
    field(ctx, 520, 302, 200, ov(s, 'labelDob', 'lDob'), s.dob, p, { size: 17 });
    field(ctx, 760, 302, 260, ov(s, 'labelNat', 'lNat'), s.nat, p, { size: 17 });
    field(ctx, 360, 362, 680, ov(s, 'labelNo', 'lNo'), s.docNo, p, { size: 22, serif: true });
    field(ctx, 360, 424, 170, ov(s, 'labelIssue', 'lIssue'), s.issue, p, { size: 16 });
    field(ctx, 550, 424, 170, ov(s, 'labelExpiry', 'lExpiry'), s.expiry, p, { size: 16 });
    field(ctx, 740, 424, 300, ov(s, 'labelPlace', 'lPlace'), s.place, p, { size: 16 });
    field(ctx, 360, 486, 680, ov(s, 'labelIssuer', 'lIssuer'), issuerName(s), p, { size: 15, labelSize: 9 });

    ctx.save(); ctx.fillStyle = p.soft; ctx.font = '700 9px ' + SANS;
    ctx.fillText(ov(s, 'labelSig', 'lSig'), 700, 538); ctx.restore();
    drawSignature(ctx, 700, 546, 320, 66, s, p);
    fillRR(ctx, 360, 634, 700, 70, 4, 'rgba(255,255,255,0.44)');
    strokeRR(ctx, 360, 634, 700, 70, 4, p.line, 0.7);
    ctx.save();
    ctx.fillStyle = p.line; ctx.font = '700 14px ' + SERIF;
    ctx.fillText(ov(s, 'deptText', 'visaDept'), 376, 660);
    ctx.fillStyle = p.soft; ctx.font = '600 10px ' + SANS;
    ctx.fillText(ov(s, 'noteText', 'visaNote'), 376, 684); ctx.restore();

    microStrip(ctx, 48, 742, 1140, 'VIDLAND SECURITY PRINT · GRAND DUCAL SEAL · SPECIMEN', p.soft);
    drawSealTextured(ctx, 1110, 560, 57, s.issuer, s);
    drawSpecimen(ctx, 48, 716, 236, s);
    drawMRZ(ctx, 48, 756, 1144, 100, s, p);
  }

  function drawVisa(ctx, w, h, s, p) {
    drawFrame(ctx, w, h, p); drawSecurity(ctx, w, h, p, 'visa');
    header(ctx, w, 'visa', s, p);
    engravedLines(ctx, 44, 124, 176, 224, p, 0.065);
    drawPhoto(ctx, 44, 124, 176, 224, s, p);
    holo(ctx, 40, 360, 184, 26, s.holo);
    drawQR(ctx, 892, 124, 120, qrPayload(s), p);

    field(ctx, 250, 158, 620, ov(s, 'labelName', 'lName'), s.name, p, { size: 22, serif: true });
    field(ctx, 250, 210, 620, ov(s, 'labelRoman', 'fldRoman'), s.roman, p, { size: 14, labelSize: 8 });
    field(ctx, 250, 268, 110, ov(s, 'labelSex', 'lSex'), s.sex, p, { size: 16 });
    field(ctx, 380, 268, 170, ov(s, 'labelDob', 'lDob'), s.dob, p, { size: 16 });
    field(ctx, 580, 268, 240, ov(s, 'labelNat', 'lNat'), s.nat, p, { size: 16 });
    field(ctx, 250, 326, 620, ov(s, 'labelNo', 'lNo'), s.docNo, p, { size: 19, serif: true });
    field(ctx, 250, 384, 140, ov(s, 'labelCat', 'lCat'), s.category, p, { size: 16 });
    field(ctx, 410, 384, 170, ov(s, 'labelIssue', 'lIssue'), s.issue, p, { size: 15 });
    field(ctx, 600, 384, 170, ov(s, 'labelExpiry', 'lExpiry'), s.expiry, p, { size: 15 });
    field(ctx, 250, 442, 280, ov(s, 'labelPlace', 'lPlace'), s.place, p, { size: 15 });

    ctx.save(); ctx.fillStyle = p.soft; ctx.font = '700 9px ' + SANS;
    ctx.fillText(ov(s, 'labelSig', 'lSig'), 250, 494); ctx.restore();
    drawSignature(ctx, 250, 502, 240, 54, s, p);
    fillRR(ctx, 560, 430, 480, 128, 5, 'rgba(255,255,255,0.52)');
    strokeRR(ctx, 560, 430, 480, 128, 5, p.line, 0.9);
    ctx.save();
    var vt = titleFor(s, 'visa');
    var vfs = fitFont(ctx, vt, 290, 28, 15, '700', SERIF);
    ctx.fillStyle = p.line; ctx.font = '700 ' + vfs + 'px ' + SERIF; ctx.fillText(vt, 578, 482);
    ctx.fillStyle = p.accent; ctx.font = '700 13px ' + SANS;
    ctx.fillText(s.category + ' · ' + ov(s, 'specimenText', 'specimen'), 580, 510);
    ctx.fillStyle = p.soft;
    var note = ov(s, 'noteText', 'visaNote');
    var nfs = fitFont(ctx, note, 270, 10, 7, '600', SANS);
    ctx.font = '600 ' + nfs + 'px ' + SANS;
    ctx.fillText(note, 580, 538); ctx.restore();
    drawDecisionStamp(ctx, 872, 468, 160, 56, s.decision, p);

    microStrip(ctx, 44, 632, 990, 'VIDLAND SECURITY PRINT · GRAND DUCAL SEAL · SPECIMEN', p.soft);
    drawSealTextured(ctx, 930, 330, 57, s.issuer, s);
    drawSpecimen(ctx, 44, 584, 214, s);
    drawMRZ(ctx, 44, 646, 992, 88, s, p);
  }

  function drawResidence(ctx, w, h, s, p, kind) {
    drawFrame(ctx, w, h, p); drawSecurity(ctx, w, h, p, kind);
    header(ctx, w, kind, s, p);
    engravedLines(ctx, 40, 128, 184, 228, p, 0.065);

    /* 两类居留件的显著区分带 */
    ctx.save();
    ctx.fillStyle = kind === 'pr' ? 'rgba(156,123,50,0.16)' : 'rgba(142,154,163,0.18)';
    ctx.fillRect(28, 92, w - 56, 20);
    ctx.fillStyle = p.line; ctx.font = '700 9px ' + SANS;
    ctx.textAlign = 'left'; ctx.textBaseline = 'middle';
    ctx.fillText(kind === 'pr' ? 'PERMANENT RESIDENCE · INDETERMINATE VALIDITY' :
      'TEMPORARY RESIDENCE · FIXED TERM', 40, 102);
    ctx.restore();

    drawPhoto(ctx, 40, 128, 184, 228, s, p);
    holo(ctx, 36, 368, 192, 28, s.holo);
    drawQR(ctx, 846, 128, 118, qrPayload(s), p);

    field(ctx, 260, 164, 560, ov(s, 'labelName', 'lName'), s.name, p, { size: 23, serif: true });
    field(ctx, 260, 214, 560, ov(s, 'labelRoman', 'fldRoman'), s.roman, p, { size: 14, labelSize: 8 });
    field(ctx, 260, 270, 110, ov(s, 'labelSex', 'lSex'), s.sex, p, { size: 16 });
    field(ctx, 390, 270, 180, ov(s, 'labelDob', 'lDob'), s.dob, p, { size: 16 });
    field(ctx, 600, 270, 220, 'STATUS', s.category, p, { size: 15 });
    field(ctx, 260, 326, 580, ov(s, 'labelNo', 'lNo'), s.docNo, p, { size: 20, serif: true });
    field(ctx, 260, 386, 170, ov(s, 'labelIssue', 'lIssue'), s.issue, p, { size: 15 });
    field(ctx, 450, 386, 170, ov(s, 'labelExpiry', 'lExpiry'), s.expiry, p, { size: 15 });
    field(ctx, 640, 386, 200, ov(s, 'labelPlace', 'lPlace'), s.place, p, { size: 15 });
    microStrip(ctx, 40, 508, 930, 'VIDLAND RESIDENCY RECORD · GRAND DUCAL SEAL · SPECIMEN', p.soft);

    ctx.save(); ctx.fillStyle = p.soft; ctx.font = '700 9px ' + SANS;
    ctx.fillText(ov(s, 'labelSig', 'lSig'), 260, 442); ctx.restore();
    drawSignature(ctx, 260, 450, 300, 52, s, p);
    drawSealTextured(ctx, kind === 'pr' ? 822 : 700, 462, 50, s.issuer, s);
    drawSpecimen(ctx, 40, 462, 200, s);
    drawMRZ(ctx, 40, 520, 932, 96, s, p);
  }

  /* ---------------- 对外入口 ---------------- */

  function render(canvas, state) {
    var type = SIZES[state.type] ? state.type : 'id';
    var size = SIZES[type];
    canvas.width = size.w * SCALE;
    canvas.height = size.h * SCALE;
    var ctx = canvas.getContext('2d');
    ctx.setTransform(SCALE, 0, 0, SCALE, 0, 0);
    ctx.clearRect(0, 0, size.w, size.h);
    ctx.fillStyle = '#ffffff'; ctx.fillRect(0, 0, size.w, size.h);

    var p = PAL[type];
    ctx.save();
    rr(ctx, 0, 0, size.w, size.h, type === 'passport' || type === 'visa' ? 6 : 18);
    ctx.clip();

    var g = ctx.createLinearGradient(0, 0, size.w, size.h);
    g.addColorStop(0, p.bg1); g.addColorStop(0.58, p.bg1); g.addColorStop(1, p.bg2);
    ctx.fillStyle = g; ctx.fillRect(0, 0, size.w, size.h);
    var hl = ctx.createRadialGradient(size.w * 0.3, size.h * 0.16, 10, size.w * 0.3, size.h * 0.16, size.w * 0.75);
    hl.addColorStop(0, 'rgba(255,255,255,0.55)'); hl.addColorStop(1, 'rgba(255,255,255,0)');
    ctx.fillStyle = hl; ctx.fillRect(0, 0, size.w, size.h);

    ctx.globalAlpha = Math.max(0, Math.min(1, (state.grain == null ? 35 : state.grain) / 100)) * 0.65;
    ctx.globalCompositeOperation = 'multiply';
    ctx.drawImage(getNoise(size.w, size.h), 0, 0, size.w, size.h);
    ctx.globalCompositeOperation = 'source-over'; ctx.globalAlpha = 1;

    if (type === 'id') drawId(ctx, size.w, size.h, state, p);
    else if (type === 'passport') drawPassport(ctx, size.w, size.h, state, p);
    else if (type === 'visa') drawVisa(ctx, size.w, size.h, state, p);
    else drawResidence(ctx, size.w, size.h, state, p, type);

    ctx.restore();
    ctx.save();
    rr(ctx, 0.8, 0.8, size.w - 1.6, size.h - 1.6, type === 'passport' || type === 'visa' ? 6 : 18);
    ctx.strokeStyle = p.line; ctx.lineWidth = 1.2; ctx.stroke();
    ctx.restore();
  }

  root.VDLRender = {
    SIZES: SIZES,
    REGIONS: REGIONS,
    render: render,
    makeMRZ: makeMRZ,
    checkDigit: checkDigit,
    compactDate: compactDate,
    qrFields: qrFields,
    qrPayload: qrPayload,
    issuerName: issuerName,
    DOC_LANG: DOC_LANG
  };
})(window);
