/*
 * 维兰德公国 · 证件制发终端 · 交互控制
 * 证件版面文字固定英文；界面语言只作用于本面板。
 */
(function () {
  'use strict';

  var I = window.VDL_I18N;
  var R = window.VDLRender;
  var PDF = window.VDLPdf;
  var LANG = 'zh';
  var canvas = document.getElementById('docCanvas');
  var pending = false;

  function defaults() {
    return {
      type: 'id',
      name: 'ELENA VANCE',
      roman: 'ELENA VANCE',
      sex: 'F',
      dob: '1997-04-18',
      issue: '2026-03-12',
      expiry: '2031-03-11',
      docNo: 'VDL-ID-26031184-8',
      nat: 'VIDLANDIAN',
      issuer: 'supreme',
      category: 'CITIZEN',
      decision: 'APPROVED',
      place: 'Vidland City',
      photo: '',
      nudePhoto: '',
      signature: '',
      grain: 35,
      holo: 45
    };
  }

  var state = defaults();

  var FIELD_MAP = {
    inName: 'name', inRoman: 'roman', inSex: 'sex', inDob: 'dob',
    inIssue: 'issue', inExpiry: 'expiry', inDocNo: 'docNo',
    inNat: 'nat', inIssuer: 'issuer', inCategory: 'category', inDecision: 'decision', inPlace: 'place'
  };

  var OV_MAP = {
    ovState: 'stateText', ovRegistry: 'registryText',
    ovTitleId: 'title_id', ovTitlePassport: 'title_passport', ovTitleVisa: 'title_visa',
    ovTitlePr: 'title_pr', ovTitleTr: 'title_tr',
    ovIssuerName: 'issuerName', ovDept: 'deptText', ovNote: 'noteText',
    ovSecurity: 'securityText', ovSpecimen: 'specimenText', ovNotValid: 'notValidText',
    ovMrzTitle: 'mrzTitleText',
    ovSealLegend: 'sealLegend', ovSealFoot: 'sealFoot', ovSealMotto: 'sealMotto',
    ovLabelName: 'labelName', ovLabelRoman: 'labelRoman', ovLabelSex: 'labelSex',
    ovLabelDob: 'labelDob', ovLabelIssue: 'labelIssue', ovLabelExpiry: 'labelExpiry',
    ovLabelNo: 'labelNo', ovLabelNat: 'labelNat', ovLabelIssuer: 'labelIssuer',
    ovLabelCat: 'labelCat', ovLabelPlace: 'labelPlace', ovLabelSig: 'labelSig',
    ovLabelPhoto: 'labelPhoto'
  };

  function $(id) { return document.getElementById(id); }

  function setStatus(key) {
    var el = $('status');
    el.textContent = I.t(key, LANG);
    window.setTimeout(function () { el.textContent = I.t('statusReady', LANG); }, 1600);
  }

  function collectOverrides() {
    var o = {};
    Object.keys(OV_MAP).forEach(function (id) {
      o[OV_MAP[id]] = $(id).value || '';
    });
    return o;
  }

  function currentState() {
    var s = {};
    Object.keys(state).forEach(function (k) { s[k] = state[k]; });
    s.overrides = collectOverrides();
    return s;
  }

  function scheduleDraw() {
    if (pending) return;
    pending = true;
    window.requestAnimationFrame(function () {
      pending = false;
      draw();
    });
  }

  function updateTypeUI() {
    var isVisa = state.type === 'visa';
    $('visaClassRow').hidden = !isVisa;
    $('inDecision').parentNode.hidden = !isVisa;
  }

  var sealGen = 0;

  function coreOf(s) {
    return window.VDLAuth.corePayload(R.qrFields(s));
  }

  /* 异步签发：仅当载荷变化时才重签，签名写入 state.seal 后重绘 */
  function ensureSeal() {
    var s = currentState();
    var core = coreOf(s);
    if (core === state._sealCore && state.seal) return Promise.resolve(true);
    var gen = ++sealGen;
    return window.VDLSeal.sign(core).then(function (sig) {
      if (gen !== sealGen) return false;
      state._sealCore = core;
      state.seal = sig;
      draw();
      return true;
    }).catch(function () { return false; });
  }

  function draw() {
    updateTypeUI();
    R.render(canvas, currentState(), LANG);
    var size = R.SIZES[state.type] || R.SIZES.id;
    $('dims').textContent = (size.w * 2) + ' × ' + (size.h * 2) + ' px';
    ensureSeal();
  }

  function applyI18n() {
    document.querySelectorAll('[data-i18n]').forEach(function (el) {
      if (el.id === 'verifyResult') return;
      el.textContent = I.t(el.getAttribute('data-i18n'), LANG);
    });
    renderVerifyResult(lastVerify);
  }

  function setField(id, value) {
    var el = $(id);
    if (el) el.value = value == null ? '' : String(value);
  }

  function genNo(silent) {
    var prefix = { id: 'ID', passport: 'PP', visa: 'VS', pr: 'PR', tr: 'TR' }[state.type] || 'ID';
    var yy = String(new Date().getFullYear()).slice(2);
    var rand = String(Math.floor(Math.random() * 900000) + 100000);
    var base = prefix + yy + rand;
    var no = 'VDL-' + base + '-' + R.checkDigit(base);
    state.docNo = no;
    setField('inDocNo', no);
    if (!silent) { scheduleDraw(); setStatus('statusReady'); }
    return no;
  }

  function fillSample() {
    var sur = ['VANCE', 'HALDEN', 'MERELL', 'DORNE', 'KESSEL', 'ALBRECHT'];
    var giv = ['ELENA', 'MARTA', 'JULIAN', 'OTTO', 'CLARA', 'HEINRICH'];
    var pick = function (a) { return a[Math.floor(Math.random() * a.length)]; };
    var name = pick(giv) + ' ' + pick(sur);
    var y = 1988 + Math.floor(Math.random() * 22);
    var m = 1 + Math.floor(Math.random() * 12);
    var d = 1 + Math.floor(Math.random() * 28);
    state.name = name;
    state.roman = name;
    state.nat = 'VIDLANDIAN';
    state.place = 'Vidland City';
    state.category = state.type === 'visa' ? 'D · Resident' : 'C · Visitor';
    setField('inName', name);
    setField('inRoman', name);
    setField('inNat', state.nat);
    setField('inPlace', state.place);
    setField('inCategory', state.category);
    setField('inDob', y + '-' + ('0' + m).slice(-2) + '-' + ('0' + d).slice(-2));
    setField('inIssue', '2026-03-12');
    setField('inExpiry', '2031-03-11');
    state.dob = $('inDob').value;
    state.issue = '2026-03-12';
    state.expiry = '2031-03-11';
    genNo(true);
    draw();
  }

  function resetAll() {
    state = defaults();
    Object.keys(FIELD_MAP).forEach(function (id) { setField(id, state[FIELD_MAP[id]]); });
    Object.keys(OV_MAP).forEach(function (id) { setField(id, ''); });
    ['grainRange', 'holoRange'].forEach(function (id) { $(id).value = state[id.replace('Range', '')]; });
    $('grainOut').textContent = state.grain;
    $('holoOut').textContent = state.holo;
    $('photoPreview').removeAttribute('src');
    $('photoDrop').classList.remove('has-img');
    var sig = $('sigPad').getContext('2d');
    sig.clearRect(0, 0, $('sigPad').width, $('sigPad').height);
    document.querySelectorAll('.tab').forEach(function (b) {
      b.classList.toggle('active', b.getAttribute('data-type') === 'id');
    });
    draw();
  }

  function filename() {
    var no = String(state.docNo || 'VDL-SPECIMEN').replace(/[^A-Za-z0-9-]/g, '_');
    return 'vidland-' + state.type + '-' + no + '-SPECIMEN';
  }

  /* ---------------- 绑定：基础字段 ---------------- */

  Object.keys(FIELD_MAP).forEach(function (id) {
    var el = $(id);
    if (!el) return;
    var key = FIELD_MAP[id];
    function update() { state[key] = el.value; scheduleDraw(); }
    el.addEventListener('input', update);
    el.addEventListener('change', update);
  });

  var STATUS_BY_TYPE = {
    id: 'CITIZEN', passport: 'CITIZEN', visa: 'C · Visitor',
    pr: 'PERMANENT RESIDENT', tr: 'TEMPORARY RESIDENT'
  };

  document.querySelectorAll('.tab').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var prev = state.type;
      state.type = btn.getAttribute('data-type');
      document.querySelectorAll('.tab').forEach(function (b) { b.classList.remove('active'); });
      btn.classList.add('active');
      if (prev !== state.type) {
        state.category = STATUS_BY_TYPE[state.type] || 'CITIZEN';
        setField('inCategory', state.category);
        genNo(true);
      }
      draw();
    });
  });

  $('lang').addEventListener('change', function () {
    LANG = $('lang').value;
    document.documentElement.lang = LANG === 'zh' ? 'zh-CN' : LANG === 'zht' ? 'zh-TW' : LANG;
    applyI18n();
    draw();
  });

  ['grain', 'holo'].forEach(function (key) {
    var range = $(key + 'Range');
    var out = $(key + 'Out');
    range.addEventListener('input', function () {
      state[key] = +range.value;
      out.textContent = range.value;
      scheduleDraw();
    });
  });

  Object.keys(OV_MAP).forEach(function (id) {
    $(id).addEventListener('input', scheduleDraw);
  });

  function setVisaClass(value) {
    state.type = 'visa';
    state.category = value;
    setField('inCategory', value);
    document.querySelectorAll('.tab').forEach(function (b) {
      b.classList.toggle('active', b.getAttribute('data-type') === 'visa');
    });
    genNo(true);
    draw();
  }

  $('btnVisaC').addEventListener('click', function () { setVisaClass('C · Visitor'); });
  $('btnVisaD').addEventListener('click', function () { setVisaClass('D · Resident'); });
  $('btnGenNo').addEventListener('click', function () { genNo(false); });
  $('btnRandom').addEventListener('click', fillSample);
  $('btnReset').addEventListener('click', resetAll);

  /* ---------------- 照片 ---------------- */

  function loadPhotoFile(file) {
    if (!file || !/^image\//.test(file.type)) return;
    var fr = new FileReader();
    fr.onload = function () {
      state.photo = String(fr.result);
      $('photoPreview').src = state.photo;
      $('photoDrop').classList.add('has-img');
      draw();
    };
    fr.readAsDataURL(file);
  }

  function loadNudeFile(file) {
    if (!file || !/^image\//.test(file.type)) return;
    var fr = new FileReader();
    fr.onload = function () {
      state.nudePhoto = String(fr.result);
      $('nudePreview').src = state.nudePhoto;
      $('nudeDrop').classList.add('has-img');
      draw();
    };
    fr.readAsDataURL(file);
  }
  $('nudeInput').addEventListener('change', function (e) {
    if (e.target.files && e.target.files[0]) loadNudeFile(e.target.files[0]);
  });
  $('nudeDrop').addEventListener('dragover', function (e) { e.preventDefault(); });
  $('nudeDrop').addEventListener('drop', function (e) {
    e.preventDefault();
    if (e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0]) loadNudeFile(e.dataTransfer.files[0]);
  });
  $('btnClearNude').addEventListener('click', function () {
    state.nudePhoto = '';
    $('nudePreview').removeAttribute('src');
    $('nudeDrop').classList.remove('has-img');
    $('nudeInput').value = ''; draw();
  });

  $('photoInput').addEventListener('change', function (e) {
    if (e.target.files && e.target.files[0]) loadPhotoFile(e.target.files[0]);
  });

  $('photoDrop').addEventListener('dragover', function (e) { e.preventDefault(); });
  $('photoDrop').addEventListener('drop', function (e) {
    e.preventDefault();
    if (e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0]) {
      loadPhotoFile(e.dataTransfer.files[0]);
    }
  });

  $('btnClearPhoto').addEventListener('click', function () {
    state.photo = '';
    $('photoPreview').removeAttribute('src');
    $('photoDrop').classList.remove('has-img');
    $('photoInput').value = '';
    draw();
  });

  /* ---------------- 签字板 ---------------- */

  var sigCanvas = $('sigPad');
  var sigCtx = sigCanvas.getContext('2d');
  sigCtx.lineWidth = 4;
  sigCtx.lineCap = 'round';
  sigCtx.lineJoin = 'round';
  sigCtx.strokeStyle = '#1b3650';
  var drawing = false;

  function sigPos(e) {
    var r = sigCanvas.getBoundingClientRect();
    return {
      x: (e.clientX - r.left) * (sigCanvas.width / r.width),
      y: (e.clientY - r.top) * (sigCanvas.height / r.height)
    };
  }

  sigCanvas.addEventListener('pointerdown', function (e) {
    e.preventDefault();
    drawing = true;
    sigCanvas.setPointerCapture(e.pointerId);
    var p = sigPos(e);
    sigCtx.beginPath();
    sigCtx.moveTo(p.x, p.y);
    sigCtx.lineTo(p.x + 0.1, p.y + 0.1);
    sigCtx.stroke();
  });

  sigCanvas.addEventListener('pointermove', function (e) {
    if (!drawing) return;
    e.preventDefault();
    var p = sigPos(e);
    sigCtx.lineTo(p.x, p.y);
    sigCtx.stroke();
  });

  function endSig() {
    if (!drawing) return;
    drawing = false;
    state.signature = sigCanvas.toDataURL('image/png');
    draw();
  }

  sigCanvas.addEventListener('pointerup', endSig);
  sigCanvas.addEventListener('pointercancel', endSig);
  sigCanvas.addEventListener('pointerleave', function () { if (drawing) endSig(); });

  $('btnClearSig').addEventListener('click', function () {
    sigCtx.clearRect(0, 0, sigCanvas.width, sigCanvas.height);
    state.signature = '';
    draw();
  });

  /* 全屏签字板 */
  var fullCanvas = $('sigFullPad');
  var fullCtx = fullCanvas.getContext('2d');
  var fullDrawing = false;

  function fullStrokeStyle() {
    fullCtx.lineWidth = 6;
    fullCtx.lineCap = 'round';
    fullCtx.lineJoin = 'round';
    fullCtx.strokeStyle = '#1b3650';
  }

  function fullPos(e) {
    var r = fullCanvas.getBoundingClientRect();
    return {
      x: (e.clientX - r.left) * (fullCanvas.width / r.width),
      y: (e.clientY - r.top) * (fullCanvas.height / r.height)
    };
  }

  $('btnFullSig').addEventListener('click', function () {
    $('sigOverlay').hidden = false;
    var dpr = 2;
    fullCanvas.width = Math.max(600, window.innerWidth * dpr);
    fullCanvas.height = Math.max(300, (window.innerHeight - 56) * dpr);
    fullCtx.clearRect(0, 0, fullCanvas.width, fullCanvas.height);
    fullStrokeStyle();
    if (state.signature) {
      var im = new Image();
      im.onload = function () {
        var sc = Math.min((fullCanvas.width - 80) / im.width, (fullCanvas.height - 80) / im.height, 1.5);
        fullCtx.drawImage(im, (fullCanvas.width - im.width * sc) / 2,
          (fullCanvas.height - im.height * sc) / 2, im.width * sc, im.height * sc);
        fullStrokeStyle();
      };
      im.src = state.signature;
    }
  });

  fullCanvas.addEventListener('pointerdown', function (e) {
    e.preventDefault(); fullDrawing = true;
    fullCanvas.setPointerCapture(e.pointerId);
    fullStrokeStyle();
    var p = fullPos(e);
    fullCtx.beginPath(); fullCtx.moveTo(p.x, p.y);
    fullCtx.lineTo(p.x + 0.1, p.y + 0.1); fullCtx.stroke();
  });
  fullCanvas.addEventListener('pointermove', function (e) {
    if (!fullDrawing) return;
    e.preventDefault(); var p = fullPos(e);
    fullCtx.lineTo(p.x, p.y); fullCtx.stroke();
  });
  function endFullSig() { if (fullDrawing) { fullDrawing = false; } }
  fullCanvas.addEventListener('pointerup', endFullSig);
  fullCanvas.addEventListener('pointercancel', endFullSig);

  $('btnSigCancel').addEventListener('click', function () { $('sigOverlay').hidden = true; });
  $('btnSigSave').addEventListener('click', function () {
    state.signature = fullCanvas.toDataURL('image/png');
    sigCtx.clearRect(0, 0, sigCanvas.width, sigCanvas.height);
    var im = new Image();
    im.onload = function () {
      var sc = Math.min((sigCanvas.width - 12) / im.width, (sigCanvas.height - 14) / im.height);
      sigCtx.drawImage(im, (sigCanvas.width - im.width * sc) / 2,
        (sigCanvas.height - im.height * sc) / 2, im.width * sc, im.height * sc);
    };
    im.src = state.signature;
    $('sigOverlay').hidden = true;
    draw();
  });

  /* ---------------- 鉴权与导出 ---------------- */

  function authHash() {
    return window.VDLAuth.hash(coreOf(currentState()));
  }

  function saveBlob(blob, ext) {
    PDF.download(blob, filename() + ext);
    setStatus('statusExport');
  }

  $('btnPng').addEventListener('click', function () {
    ensureSeal().then(function () {
      draw();
      canvas.toBlob(function (blob) { if (blob) saveBlob(blob, '.png'); }, 'image/png');
    });
  });

  $('btnJpg').addEventListener('click', function () {
    ensureSeal().then(function () {
      draw();
      canvas.toBlob(function (blob) { if (blob) saveBlob(blob, '.jpg'); }, 'image/jpeg', 0.94);
    });
  });

  function exportPdf() {
    ensureSeal().then(function () {
      draw();
      PDF.fromCanvas(canvas, {
        filename: filename() + '.pdf', quality: 0.98,
        auth: authHash(), sig: state.seal || '', qrPayload: R.qrPayload(currentState())
      });
      setStatus('statusExport');
    });
  }

  $('btnPdf').addEventListener('click', exportPdf);
  $('btnPdfTop').addEventListener('click', exportPdf);
  $('btnPrint').addEventListener('click', function () { draw(); window.print(); });
  $('btnReload').addEventListener('click', function () { location.reload(true); });

  /* ---------------- 真伪检测 ---------------- */

  var verifyFile = null;
  var lastVerify = null;

  function verifyLabel(key) { return I.t(key, LANG); }

  function renderVerifyResult(res) {
    var el = $('verifyResult');
    lastVerify = res;
    if (!res) {
      el.className = 'verify-result';
      el.textContent = verifyLabel('verifyPick');
      return;
    }
    if (res.error) {
      el.className = 'verify-result tampered';
      el.textContent = res.error;
      return;
    }
    if (res.legacy) {
      el.className = 'verify-result tampered';
      el.textContent = verifyLabel('resultLegacy');
      return;
    }
    if (res.unsupportedPdf) {
      el.className = 'verify-result tampered';
      el.textContent = verifyLabel('resultNoMeta');
      return;
    }
    var verdictKey = res.genuine ? 'resultGenuine'
      : (res.verdict === 'counterfeit' ? 'resultCounterfeit' : 'resultTampered');
    el.className = 'verify-result ' + (res.genuine ? 'genuine' : 'tampered');
    var html = '<div class="verdict">' + verifyLabel(verdictKey) + '</div><ul>';
    res.checks.forEach(function (c) {
      var isWarn = c.warn === true && c.ok === false;
      var cls = c.ok === null ? 'neutral' : (c.ok ? 'ok' : (isWarn ? 'neutral' : 'bad'));
      var txt = c.ok === null ? verifyLabel('na')
        : (c.ok ? verifyLabel('pass') : (isWarn ? verifyLabel('warn') : verifyLabel('fail')));
      html += '<li><span>' + verifyLabel(c.key) + '</span><span class="' + cls + '">' + txt + '</span></li>';
    });
    html += '</ul>';
    var meta = res.fileKind === 'pdf'
      ? verifyLabel(res.pdfAuthFound ? 'metaFound' : 'metaMissing')
      : verifyLabel('na');
    var sigLabel = res.sigSource === 'qr' ? 'ECDSA/QR' : (res.sigSource === 'meta' ? 'ECDSA/META' : 'ECDSA/none');
    html += '<div class="diag">' + verifyLabel('verifyKernel') + ' ' + window.VDLVerify.BUILD +
      ' · ' + verifyLabel(res.qrSource === 'meta' ? 'qrFromMeta' : (res.qrText ? 'qrDecoded' : 'qrNotDecoded')) +
      ' · ' + meta + ' · ' + sigLabel + '</div>';
    el.innerHTML = html;
  }

  $('btnPickVerify').addEventListener('click', function () { $('verifyFile').click(); });
  $('verifyFile').addEventListener('change', function (e) {
    verifyFile = e.target.files && e.target.files[0] ? e.target.files[0] : null;
    renderVerifyResult(null);
    if (verifyFile) $('verifyResult').textContent = verifyFile.name;
  });
  $('btnVerify').addEventListener('click', function () {
    if (!verifyFile) { renderVerifyResult(null); return; }
    $('verifyResult').textContent = verifyLabel('verifyReading');
    window.VDLVerify.check(verifyFile).then(renderVerifyResult).catch(function (err) {
      renderVerifyResult({ error: String(err && err.message || err) });
    });
  });

  $('btnSelfTest').addEventListener('click', function () {
    $('verifyResult').textContent = verifyLabel('verifyReading');
    var base = 'ID26031184';
    var s = {
      type: 'id', name: 'SELF TEST', roman: 'SELF TEST', sex: 'X', dob: '2000-01-01',
      issue: '2026-01-01', expiry: '2031-01-01',
      docNo: 'VDL-ID-26031184-' + R.checkDigit(base),
      nat: 'VIDLANDIAN', issuer: 'supreme', category: 'CITIZEN', decision: 'APPROVED',
      place: 'Vidland City', photo: '', nudePhoto: '', signature: '', grain: 35, holo: 45, overrides: {}
    };
    var core = window.VDLAuth.corePayload(R.qrFields(s));
    window.VDLSeal.sign(core).then(function (sig) {
      s.seal = sig;
      var cv = document.createElement('canvas');
      R.render(cv, s, LANG);
      var auth = window.VDLAuth.hash(core);
      var blob = PDF.fromCanvas(cv, { quality: 0.98, auth: auth, sig: sig, qrPayload: R.qrPayload(s) });
      var file = new File([blob], 'selftest.pdf', { type: 'application/pdf' });
      return window.VDLVerify.check(file);
    }).then(renderVerifyResult).catch(function (err) {
      renderVerifyResult({ error: String(err && err.message || err) });
    });
  });

  /* ---------------- 启动 ---------------- */

  applyI18n();
  var initialType = String(location.hash || '').replace('#', '');
  if (['id', 'passport', 'visa', 'pr', 'tr'].indexOf(initialType) >= 0) {
    state.type = initialType;
    state.category = STATUS_BY_TYPE[initialType] || 'CITIZEN';
    genNo(true);
    document.querySelectorAll('.tab').forEach(function (b) {
      b.classList.toggle('active', b.getAttribute('data-type') === initialType);
    });
  }
  Object.keys(FIELD_MAP).forEach(function (id) { setField(id, state[FIELD_MAP[id]]); });
  $('grainOut').textContent = state.grain;
  $('holoOut').textContent = state.holo;
  draw();
  if (location.hash === '#selftest') $('btnSelfTest').click();
})();
