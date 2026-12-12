/*
 * 维兰德公国 · 三枚法定电子印章（独立版）
 * ------------------------------------------------------------
 * 原代码位置：vidland-core.js 第 1117-1330 行 "STATUTORY ELECTRONIC SEALS"
 * 本文件把印章绘制部分完整抽出，不依赖项目里的任何模块、词库或服务端，
 * 直接 <script src="vidland-seals.js"></script> 就能用。
 *
 * 三枚印章：
 *   chancellery  金色，放射线 + 银行票据式扭索纹 + 大公冠冕
 *   ministry     绿色，月桂枝环 + 摊开的市民登记册
 *   security     红色，珠点国玺边 + 盾牌与五角星
 * 印章铭文固定为英文，不随界面语言变化，和实体钢印一致。
 *
 * 常用法：
 *   // 1) 画到已有画布上
 *   VidlandSeals.drawSeal(ctx, 200, 200, 90, 'chancellery');
 *
 *   // 2) 单独取出一枚印章的 canvas（透明背景，默认 2 倍高清）
 *   var cv = VidlandSeals.renderSeal('security', { size: 512 });
 *   document.body.appendChild(cv);
 *
 *   // 3) 下载成 PNG
 *   VidlandSeals.download('ministry', { size: 1024 });
 *
 * 说明：原版印章按半径约 54px 的绝对坐标绘制，这里以 54 为基准半径做等比
 * 缩放，因此传任意 r 都不会变形；r=52/54/55 时与原证书图基本一致。
 * ------------------------------------------------------------
 */
(function (root, factory) {
  var api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  root.VidlandSeals = api;
})(typeof window !== 'undefined' ? window : globalThis, function () {
  'use strict';

  var BASE_R = 54;

  /* 字体串，和原项目一致：铭文衬线、页脚无衬线 */
  function font(size, weight, serif) {
    return (weight ? weight + ' ' : '') + size + 'px ' +
      (serif ? '"Georgia","Times New Roman","Songti SC","Noto Serif CJK SC",serif'
             : '"Segoe UI","Helvetica Neue","Microsoft YaHei",sans-serif');
  }

  /* ---------------- 通用零件 ---------------- */
  function sealRing(ctx, r, w, color) {
    ctx.strokeStyle = color; ctx.lineWidth = w;
    ctx.beginPath(); ctx.arc(0, 0, r, 0, Math.PI * 2); ctx.stroke();
  }
  function sealBeads(ctx, r, n, size, color) {
    ctx.fillStyle = color;
    for (var i = 0; i < n; i++) {
      var a = i * Math.PI * 2 / n;
      ctx.beginPath(); ctx.arc(Math.cos(a) * r, Math.sin(a) * r, size, 0, 7); ctx.fill();
    }
  }
  function sealRays(ctx, r1, r2, n, color) {
    ctx.save(); ctx.strokeStyle = color;
    for (var i = 0; i < n; i++) {
      var a = i * Math.PI * 2 / n;
      ctx.lineWidth = i % 2 ? 0.9 : 1.8;
      ctx.beginPath();
      ctx.moveTo(Math.cos(a) * r1, Math.sin(a) * r1);
      ctx.lineTo(Math.cos(a) * r2, Math.sin(a) * r2);
      ctx.stroke();
    }
    ctx.restore();
  }
  /* 票据式扭索纹：两层错位玫瑰花窗 */
  function sealGuilloche(ctx, r, petals, color) {
    ctx.save(); ctx.strokeStyle = color; ctx.lineWidth = 0.85; ctx.globalAlpha = 0.62;
    [0, 1].forEach(function (phase) {
      ctx.beginPath();
      for (var i = 0; i <= 360; i++) {
        var a = i * Math.PI / 180;
        var rr = r * (0.90 + 0.085 * Math.cos(petals * a + phase * Math.PI / petals));
        var x = Math.cos(a) * rr, y = Math.sin(a) * rr;
        i ? ctx.lineTo(x, y) : ctx.moveTo(x, y);
      }
      ctx.closePath(); ctx.stroke();
    });
    ctx.restore();
  }
  function sealLaurel(ctx, r, color) {
    ctx.save(); ctx.strokeStyle = color; ctx.fillStyle = color; ctx.lineWidth = 1.35;
    for (var s = -1; s <= 1; s += 2) {
      ctx.beginPath();
      for (var i = 0; i <= 22; i++) {
        var t = i / 22, a = 1.44 - t * 1.62;
        var x = s * Math.cos(a) * r, y = Math.sin(a) * r;
        i ? ctx.lineTo(x, y) : ctx.moveTo(x, y);
      }
      ctx.stroke();
      for (var j = 0; j < 8; j++) {
        var f = j / 7, a2 = 1.39 - f * 1.50;
        var px = s * Math.cos(a2) * r, py = Math.sin(a2) * r;
        ctx.save(); ctx.translate(px, py);
        ctx.rotate((s > 0 ? a2 : Math.PI - a2) + 0.85);
        ctx.globalAlpha = 0.88;
        ctx.beginPath(); ctx.ellipse(0, 0, 6.4, 2.25, 0, 0, Math.PI * 2); ctx.fill();
        ctx.restore();
      }
    }
    ctx.restore();
  }
  function sealStar(ctx, cx, cy, rOut, rIn, color, points) {
    ctx.save(); ctx.translate(cx, cy); ctx.fillStyle = color;
    ctx.beginPath();
    for (var i = 0; i < points * 2; i++) {
      var a = -Math.PI / 2 + i * Math.PI / points;
      var rr = i % 2 ? rIn : rOut;
      var x = Math.cos(a) * rr, y = Math.sin(a) * rr;
      i ? ctx.lineTo(x, y) : ctx.moveTo(x, y);
    }
    ctx.closePath(); ctx.fill(); ctx.restore();
  }
  function sealCrown(ctx, color) {
    ctx.save(); ctx.fillStyle = color;
    ctx.beginPath();
    ctx.moveTo(-21, 13); ctx.lineTo(-21, -7); ctx.lineTo(-10.5, 2.5);
    ctx.lineTo(0, -17); ctx.lineTo(10.5, 2.5); ctx.lineTo(21, -7);
    ctx.lineTo(21, 13); ctx.closePath(); ctx.fill();
    ctx.fillRect(-22, 12, 44, 5);
    [-21, 0, 21].forEach(function (x) {
      ctx.beginPath(); ctx.arc(x, -10, 2.7, 0, 7); ctx.fill();
    });
    ctx.strokeStyle = color; ctx.lineWidth = 1.4;
    ctx.beginPath(); ctx.moveTo(-14, 8); ctx.lineTo(14, 8); ctx.stroke();
    ctx.restore();
  }
  function sealBook(ctx, color) {
    ctx.save(); ctx.strokeStyle = color; ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(-22, -5); ctx.quadraticCurveTo(-11, -13, 0, -5);
    ctx.quadraticCurveTo(11, -13, 22, -5);
    ctx.lineTo(22, 13); ctx.quadraticCurveTo(11, 5, 0, 13);
    ctx.quadraticCurveTo(-11, 5, -22, 13); ctx.closePath(); ctx.stroke();
    ctx.beginPath(); ctx.moveTo(0, -5); ctx.lineTo(0, 13); ctx.stroke();
    ctx.lineWidth = 0.9;
    [-16, -12, -8, 8, 12, 16].forEach(function (x) {
      ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x + (x < 0 ? 3 : -3), 7); ctx.stroke();
    });
    sealStar(ctx, 0, -25, 8.5, 3.6, color, 8);
    ctx.restore();
  }
  function sealShield(ctx, color) {
    ctx.save(); ctx.strokeStyle = color; ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(-19, -17); ctx.lineTo(19, -17); ctx.lineTo(19, 4);
    ctx.quadraticCurveTo(19, 19, 0, 26);
    ctx.quadraticCurveTo(-19, 19, -19, 4); ctx.closePath(); ctx.stroke();
    ctx.lineWidth = 3.1;
    ctx.beginPath();
    ctx.moveTo(0, -14); ctx.lineTo(0, 21);
    ctx.moveTo(-16, -2); ctx.lineTo(16, -2);
    ctx.stroke();
    ctx.restore();
  }
  /* 铭文沿上半弧逐字排布（约 ±88°），避免下方文字倒置 */
  function sealArcText(ctx, text, radius, color, size) {
    var chars = String(text).split('');
    var step = (Math.PI * 0.98) / Math.max(chars.length, 1);
    var total = step * (chars.length - 1);
    var start = -Math.PI / 2 - total / 2;
    ctx.save();
    ctx.fillStyle = color; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.font = font(size, '700', true);
    chars.forEach(function (ch, i) {
      var a = start + i * step;
      ctx.save();
      ctx.translate(Math.cos(a) * radius, Math.sin(a) * radius);
      ctx.rotate(a + Math.PI / 2);
      ctx.fillText(ch, 0, 0);
      ctx.restore();
    });
    ctx.restore();
  }

  /* ---------------- 三枚印章的配色与铭文 ---------------- */
  var THEMES = {
    chancellery: { ink: '#8a6622', soft: '#c39a4a',
      legend: 'GRAND DUCAL CHANCELLERY', foot: 'EST. MDCCCLXXI' },
    ministry:    { ink: '#1f6647', soft: '#4a9870',
      legend: 'MINISTRY OF NATURALISATION', foot: 'CIVIC INTEGRATION' },
    security:    { ink: '#a22121', soft: '#c4594b',
      legend: 'STATE SECURITY DEPARTMENT', foot: 'GRAND DUCHY OF VIDLAND' }
  };
  var KINDS = ['chancellery', 'ministry', 'security'];
  var LABELS = {
    chancellery: '大公政务署 · 冠冕金章',
    ministry: '归化部 · 月桂绿章',
    security: '安全部 · 盾星红章'
  };

  /*
   * 绘制一枚印章。
   *   ctx      画布上下文
   *   cx, cy   圆心（按 ctx 当前坐标系）
   *   r        外圆半径，任意大小都等比缩放
   *   kind     'chancellery' | 'ministry' | 'security'
   *   opts     { tilt 旋转弧度, alpha 透明度, theme 覆盖 ink/soft/legend/foot }
   */
  function drawSeal(ctx, cx, cy, r, kind, opts) {
    opts = opts || {};
    var base = THEMES[kind] || THEMES.chancellery;
    var th = {};
    Object.keys(base).forEach(function (k) { th[k] = base[k]; });
    if (opts.theme) Object.keys(opts.theme).forEach(function (k) { th[k] = opts.theme[k]; });
    var ink = th.ink, soft = th.soft;
    var r0 = BASE_R;

    ctx.save();
    ctx.translate(cx, cy);
    ctx.rotate(opts.tilt || 0);
    ctx.scale(r / BASE_R, r / BASE_R);
    ctx.globalAlpha = opts.alpha == null ? (kind === 'chancellery' ? 0.92 : 0.85) : opts.alpha;
    ctx.lineJoin = 'round'; ctx.lineCap = 'round';

    /* 只有大公金章带压印金属光泽 */
    if (kind === 'chancellery') {
      var g = ctx.createRadialGradient(-r0 * 0.30, -r0 * 0.34, 2, 0, 0, r0 - 6);
      g.addColorStop(0, 'rgba(230,196,116,0.44)');
      g.addColorStop(0.55, 'rgba(198,158,78,0.16)');
      g.addColorStop(1, 'rgba(198,158,78,0)');
      ctx.fillStyle = g;
      ctx.beginPath(); ctx.arc(0, 0, r0 - 6, 0, Math.PI * 2); ctx.fill();
    }

    sealRing(ctx, r0, 3.3, ink);
    sealRing(ctx, r0 - 6, 1.05, ink);

    if (kind === 'chancellery') {
      sealRays(ctx, r0 - 10, r0 - 7, 36, soft);
      sealBeads(ctx, r0 - 25, 42, 1.45, ink);
      sealGuilloche(ctx, r0 * 0.60, 9, soft);
      sealRing(ctx, r0 * 0.44, 1.6, ink);
      sealCrown(ctx, ink);
    } else if (kind === 'ministry') {
      sealLaurel(ctx, r0 - 27, soft);
      ctx.save(); ctx.setLineDash([2, 3]);
      sealRing(ctx, r0 * 0.50, 1.15, ink);
      ctx.restore();
      sealBook(ctx, ink);
    } else {
      sealBeads(ctx, r0 - 25, 44, 1.35, ink);
      ctx.save(); ctx.strokeStyle = soft; ctx.lineWidth = 0.9;
      for (var i = 0; i < 72; i++) {
        var a = i * Math.PI / 36;
        ctx.beginPath();
        ctx.moveTo(Math.cos(a) * (r0 - 22), Math.sin(a) * (r0 - 22));
        ctx.lineTo(Math.cos(a) * (r0 - 19), Math.sin(a) * (r0 - 19));
        ctx.stroke();
      }
      ctx.restore();
      sealRing(ctx, r0 * 0.50, 1.5, ink);
      sealShield(ctx, ink);
      sealStar(ctx, 0, -2, 7.5, 3.1, ink, 5);
    }

    var fs = th.legend.length > 25 ? 8.2 : th.legend.length > 20 ? 8.9 : 9.6;
    sealArcText(ctx, th.legend, r0 - 15, ink, fs);
    ctx.fillStyle = ink; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.font = font(7.4, '700', false);
    ctx.fillText('★  ' + th.foot + '  ★', 0, r0 - 12);
    ctx.restore();
  }

  /* 三个单独入口，便于只取其中一枚 */
  function drawChancellery(ctx, cx, cy, r, opts) { return drawSeal(ctx, cx, cy, r, 'chancellery', opts); }
  function drawMinistry(ctx, cx, cy, r, opts)     { return drawSeal(ctx, cx, cy, r, 'ministry', opts); }
  function drawSecurity(ctx, cx, cy, r, opts)     { return drawSeal(ctx, cx, cy, r, 'security', opts); }

  /* 证书长图里的三角落款位置，留作对照（需自行准备 1240px 宽画布） */
  function drawSeals(ctx, triTop, triBottom, opts) {
    drawSeal(ctx, 470, triTop + 44, 52, 'ministry', opts);
    drawSeal(ctx, 1075, triTop + 44, 55, 'chancellery', opts);
    drawSeal(ctx, 782, triBottom + 44, 54, 'security', opts);
  }

  /*
   * 生成单枚印章 canvas（默认透明背景）。
   *   opts { size 边长px(默认512), radius 半径(默认 size*0.45),
   *          scale 像素倍率(默认2), background 背景色, tilt, alpha, theme, canvas 复用画布 }
   */
  function renderSeal(kind, opts) {
    if (typeof document === 'undefined') throw new Error('renderSeal 需要浏览器或 canvas 环境');
    opts = opts || {};
    var size = opts.size || 512;
    var dpr = opts.scale || 2;
    var radius = opts.radius || size * 0.45;
    var canvas = opts.canvas || document.createElement('canvas');
    canvas.width = Math.round(size * dpr);
    canvas.height = Math.round(size * dpr);
    if (canvas.style) {
      canvas.style.width = size + 'px';
      canvas.style.height = size + 'px';
    }
    var ctx = canvas.getContext('2d');
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, size, size);
    if (opts.background) {
      ctx.fillStyle = opts.background;
      ctx.fillRect(0, 0, size, size);
    }
    drawSeal(ctx, size / 2, size / 2, radius, kind, opts);
    return canvas;
  }

  function toDataURL(kind, opts) {
    return renderSeal(kind, opts).toDataURL('image/png');
  }

  /* 浏览器里下载单枚 PNG；Node 环境请改用 canvas.toBuffer() */
  function download(kind, opts, filename) {
    opts = opts || {};
    var canvas = renderSeal(kind, opts);
    var name = filename || ('vidland-seal-' + kind + '.png');
    return new Promise(function (resolve) {
      if (canvas.toBlob) {
        canvas.toBlob(function (blob) {
          var url = URL.createObjectURL(blob);
          var a = document.createElement('a');
          a.href = url; a.download = name;
          document.body.appendChild(a); a.click();
          setTimeout(function () { URL.revokeObjectURL(url); a.remove(); }, 1500);
          resolve(canvas);
        }, 'image/png');
      } else {
        var a2 = document.createElement('a');
        a2.href = canvas.toDataURL('image/png'); a2.download = name;
        document.body.appendChild(a2); a2.click(); a2.remove();
        resolve(canvas);
      }
    });
  }

  return {
    BASE_R: BASE_R,
    KINDS: KINDS,
    THEMES: THEMES,
    LABELS: LABELS,
    drawSeal: drawSeal,
    drawOfficialSeal: drawSeal,             /* 原项目里的函数名，同义 */
    drawChancellery: drawChancellery,
    drawMinistry: drawMinistry,
    drawSecurity: drawSecurity,
    drawSeals: drawSeals,
    renderSeal: renderSeal,
    toDataURL: toDataURL,
    download: download
  };
});
