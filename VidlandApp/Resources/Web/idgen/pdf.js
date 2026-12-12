/*
 * 极简本地 PDF 导出：把 canvas 作为 JPEG 图像直接嵌入单页 PDF。
 * 不依赖 html2canvas / jsPDF，不需要联网，file:// 下可用。
 */
(function (root) {
  'use strict';

  function b64ToBytes(b64) {
    var bin = atob(b64);
    var arr = new Uint8Array(bin.length);
    for (var i = 0; i < bin.length; i++) arr[i] = bin.charCodeAt(i);
    return arr;
  }

  function download(blob, filename) {
    var url = URL.createObjectURL(blob);
    var a = document.createElement('a');
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    setTimeout(function () { URL.revokeObjectURL(url); a.remove(); }, 1800);
  }

  /*
   * canvas -> 单页 PDF
   * options: { filename, quality, pageWidthPt }
   */
  function fromCanvas(canvas, options) {
    options = options || {};
    var quality = options.quality || 0.94;
    var pageW = options.pageWidthPt || 720;
    var pageH = Math.round(pageW * canvas.height / canvas.width);

    var dataUrl = canvas.toDataURL('image/jpeg', quality);
    var jpeg = b64ToBytes(dataUrl.slice(dataUrl.indexOf(',') + 1));

    var enc = new TextEncoder();
    var chunks = [];
    var offset = 0;

    function push(v) {
      var b = (typeof v === 'string') ? enc.encode(v) : v;
      chunks.push(b);
      offset += b.length;
    }

    var off = [0, 0, 0, 0, 0, 0];

    push('%PDF-1.4\n');
    push('%âãÏÓ\n');

    off[1] = offset;
    push('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');

    off[2] = offset;
    push('2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n');

    off[3] = offset;
    push('3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ' + pageW + ' ' + pageH +
      '] /Resources << /XObject << /Im0 4 0 R >> >> /Contents 5 0 R >>\nendobj\n');

    off[4] = offset;
    push('4 0 obj\n<< /Type /XObject /Subtype /Image /Width ' + canvas.width +
      ' /Height ' + canvas.height +
      ' /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ' + jpeg.length +
      ' >>\nstream\n');
    push(jpeg);
    push('\nendstream\nendobj\n');

    var content = 'q\n' + pageW + ' 0 0 ' + pageH + ' 0 0 cm\n/Im0 Do\nQ\n';
    off[5] = offset;
    push('5 0 obj\n<< /Length ' + enc.encode(content).length + ' >>\nstream\n');
    push(content);
    push('endstream\nendobj\n');

    var xref = offset;
    push('xref\n0 6\n');
    push('0000000000 65535 f \n');
    for (var i = 1; i <= 5; i++) {
      push(String(off[i]).padStart(10, '0') + ' 00000 n \n');
    }
    var auth = options.auth ? String(options.auth).replace(/[()\\]/g, '') : '';
    var sig = options.sig ? String(options.sig).replace(/[()\\]/g, '') : '';
    var qrMeta = '';
    if (options.qrPayload) {
      try { qrMeta = btoa(unescape(encodeURIComponent(String(options.qrPayload)))); }
      catch (e) { qrMeta = ''; }
    }
    push('trailer\n<< /Size 6 /Root 1 0 R /VDLVer (3)' +
      (auth ? ' /VDLAuth (' + auth + ')' : '') +
      (sig ? ' /VDLSig (' + sig + ')' : '') +
      (qrMeta ? ' /VDLQR (' + qrMeta + ')' : '') +
      ' >>\nstartxref\n' + xref + '\n%%EOF\n');

    var blob = new Blob(chunks, { type: 'application/pdf' });
    if (options.filename) download(blob, options.filename);
    return blob;
  }

  root.VDLPdf = { fromCanvas: fromCanvas, download: download };
})(window);
