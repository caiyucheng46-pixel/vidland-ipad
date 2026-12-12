/*
 * 维兰德公国 · 最高国玺（SUPREME SEAL OF THE GRAND DUCHY）
 * ------------------------------------------------------------
 * 本文件为证件生成器新绘制的独立印章，不复用项目里已有的三枚机关章。
 * 形制：双层珠链外环 + 48 道放射光线 + 12 瓣银行票据式扭索纹 +
 *       五尖冠冕 + 盾牌十字星 + 月桂枝 + 拉丁铭文飘带。
 * 铭文默认全英文（证件版面强制英文），可在生成器高级自定义中覆盖。
 */
(function (root) {
  'use strict';

  var BASE = 60;
  var SANS = '"Segoe UI","Helvetica Neue","Microsoft YaHei",sans-serif';
  var SERIF = '"Georgia","Times New Roman","Songti SC","Noto Serif CJK SC",serif';

  function font(size, weight, serif) {
    return (weight || '700') + ' ' + size + 'px ' + (serif ? SERIF : SANS);
  }

  function ring(ctx, r, w, c) {
    ctx.strokeStyle = c; ctx.lineWidth = w;
    ctx.beginPath(); ctx.arc(0, 0, r, 0, Math.PI * 2); ctx.stroke();
  }

  function beads(ctx, r, n, size, c) {
    ctx.fillStyle = c;
    for (var i = 0; i < n; i++) {
      var a = i * Math.PI * 2 / n;
      ctx.beginPath();
      ctx.arc(Math.cos(a) * r, Math.sin(a) * r, size, 0, Math.PI * 2);
      ctx.fill();
    }
  }

  function rays(ctx, r1, r2, n, c1, c2) {
    for (var i = 0; i < n; i++) {
      var a = i * Math.PI * 2 / n;
      ctx.strokeStyle = i % 2 ? c1 : c2;
      ctx.lineWidth = i % 4 === 0 ? 1.7 : 0.85;
      ctx.beginPath();
      ctx.moveTo(Math.cos(a) * r1, Math.sin(a) * r1);
      ctx.lineTo(Math.cos(a) * r2, Math.sin(a) * r2);
      ctx.stroke();
    }
  }

  function guilloche(ctx, r, petals, c1, c2) {
    ctx.save();
    ctx.lineWidth = 0.8;
    for (var layer = 0; layer < 3; layer++) {
      ctx.strokeStyle = layer === 1 ? c2 : c1;
      ctx.globalAlpha = layer === 1 ? 0.72 : 0.52;
      ctx.beginPath();
      for (var i = 0; i <= 540; i++) {
        var a = i * Math.PI * 2 / 540;
        var rr = r * (0.86 + 0.085 * Math.cos(petals * a + layer * 2.08) +
          0.022 * Math.sin((petals * 2) * a - layer));
        var x = Math.cos(a) * rr, y = Math.sin(a) * rr;
        if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
      }
      ctx.closePath(); ctx.stroke();
    }
    ctx.restore();
  }

  function star(ctx, cx, cy, ro, ri, c, pts) {
    ctx.save(); ctx.translate(cx, cy); ctx.fillStyle = c;
    ctx.beginPath();
    for (var i = 0; i < pts * 2; i++) {
      var a = -Math.PI / 2 + i * Math.PI / pts;
      var r = i % 2 ? ri : ro;
      var x = Math.cos(a) * r, y = Math.sin(a) * r;
      if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
    }
    ctx.closePath(); ctx.fill(); ctx.restore();
  }

  /* 五尖冠冕：比机关章的冠冕多两颗宝石与内嵌珠环 */
  function crown(ctx, gold, deep) {
    ctx.save();
    ctx.fillStyle = gold;
    ctx.beginPath();
    ctx.moveTo(-26, 15); ctx.lineTo(-26, -8); ctx.lineTo(-13, 2);
    ctx.lineTo(0, -23); ctx.lineTo(13, 2); ctx.lineTo(26, -8);
    ctx.lineTo(26, 15); ctx.closePath(); ctx.fill();
    ctx.fillRect(-28, 14, 56, 6);
    ctx.strokeStyle = deep; ctx.lineWidth = 1.5;
    ctx.beginPath(); ctx.moveTo(-18, 8); ctx.lineTo(18, 8); ctx.stroke();
    [-26, -13, 0, 13, 26].forEach(function (x, i) {
      ctx.fillStyle = i === 2 ? '#c33a2e' : gold;
      ctx.beginPath(); ctx.arc(x, i === 2 ? -24 : (Math.abs(x) === 26 ? -9 : -2), 3.1, 0, Math.PI * 2); ctx.fill();
    });
    ctx.strokeStyle = deep; ctx.lineWidth = 1.1;
    ctx.beginPath(); ctx.moveTo(-22, 18); ctx.lineTo(22, 18); ctx.stroke();
    ctx.restore();
  }

  function shield(ctx, gold, deep) {
    ctx.save();
    ctx.strokeStyle = deep; ctx.lineWidth = 2.1;
    ctx.beginPath();
    ctx.moveTo(-22, -14); ctx.lineTo(22, -14); ctx.lineTo(22, 4);
    ctx.quadraticCurveTo(22, 22, 0, 30);
    ctx.quadraticCurveTo(-22, 22, -22, 4); ctx.closePath(); ctx.stroke();
    ctx.strokeStyle = gold; ctx.lineWidth = 3.4;
    ctx.beginPath();
    ctx.moveTo(0, -11); ctx.lineTo(0, 24);
    ctx.moveTo(-18, 0); ctx.lineTo(18, 0);
    ctx.stroke();
    star(ctx, 0, 2, 8.6, 3.6, deep, 5);
    ctx.restore();
  }

  function laurel(ctx, r, gold) {
    ctx.save();
    ctx.strokeStyle = gold; ctx.fillStyle = gold; ctx.lineWidth = 1.4;
    for (var s = -1; s <= 1; s += 2) {
      ctx.beginPath();
      for (var i = 0; i <= 24; i++) {
        var t = i / 24, a = 1.52 - t * 1.72;
        var x = s * Math.cos(a) * r, y = Math.sin(a) * r;
        if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
      }
      ctx.stroke();
      for (var j = 0; j < 9; j++) {
        var f = j / 8, a2 = 1.46 - f * 1.58;
        var px = s * Math.cos(a2) * r, py = Math.sin(a2) * r;
        ctx.save(); ctx.translate(px, py);
        ctx.rotate((s > 0 ? a2 : Math.PI - a2) + 0.82);
        ctx.globalAlpha = 0.9;
        ctx.beginPath(); ctx.ellipse(0, 0, 6.8, 2.3, 0, 0, Math.PI * 2); ctx.fill();
        ctx.restore();
      }
    }
    ctx.restore();
  }

  /* 上半弧逐字排布 */
  function arcText(ctx, text, radius, color, size) {
    var chars = String(text || '').split('');
    var step = (Math.PI * 1.02) / Math.max(chars.length, 1);
    var total = step * (chars.length - 1);
    var start = -Math.PI / 2 - total / 2;
    ctx.save();
    ctx.fillStyle = color;
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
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

  /*
   * ctx     目标画布上下文
   * cx,cy   圆心（当前坐标系）
   * r       外半径
   * opts    { legend, foot, motto, tilt, alpha, ink, gold, deep }
   */
  function draw(ctx, cx, cy, r, opts) {
    opts = opts || {};
    var ink = opts.ink || '#8e1e1e';
    var gold = opts.gold || '#b18a3c';
    var deep = opts.deep || '#5f1414';
    var legend = opts.legend || 'GRAND DUCAL SEAL · VIDLAND';
    var foot = opts.foot || 'VIDLANDIA · MDCCCLXXI';
    var motto = opts.motto || 'FIDES · ORDO · DIGNITAS';

    ctx.save();
    ctx.translate(cx, cy);
    ctx.rotate(opts.tilt || 0);
    ctx.scale(r / BASE, r / BASE);
    ctx.globalAlpha = opts.alpha == null ? 0.92 : opts.alpha;
    ctx.lineJoin = 'round'; ctx.lineCap = 'round';

    /* 压印金属光泽底 */
    var foil = ctx.createRadialGradient(-18, -22, 2, 0, 0, BASE - 4);
    foil.addColorStop(0, 'rgba(255,228,164,0.50)');
    foil.addColorStop(0.52, 'rgba(196,151,66,0.22)');
    foil.addColorStop(1, 'rgba(196,151,66,0)');
    ctx.fillStyle = foil;
    ctx.beginPath(); ctx.arc(0, 0, BASE - 4, 0, Math.PI * 2); ctx.fill();

    /* 外环、珠链、放射线 */
    ring(ctx, BASE, 3.6, ink);
    ring(ctx, BASE - 5, 1.2, gold);
    ring(ctx, BASE - 10, 2.1, ink);
    beads(ctx, BASE - 2.5, 60, 1.5, gold);
    rays(ctx, BASE - 14, BASE - 10.5, 48, ink, gold);
    beads(ctx, BASE - 25, 52, 1.15, ink);

    /* 铭文 */
    var fs = legend.length > 34 ? 8.0 : legend.length > 28 ? 8.8 : 9.7;
    arcText(ctx, legend, BASE - 17, ink, fs);
    ctx.fillStyle = ink;
    ctx.font = font(7.6, '700', true);
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.fillText('★  ' + foot + '  ★', 0, BASE - 15.5);

    /* 内层扭索纹与月桂 */
    guilloche(ctx, BASE * 0.60, 12, ink, gold);
    laurel(ctx, BASE - 33, gold);
    ring(ctx, BASE * 0.47, 1.3, ink);

    /* 中心纹章 */
    crown(ctx, gold, deep);
    ctx.save(); ctx.translate(0, 10); shield(ctx, gold, deep); ctx.restore();

    /* 拉丁铭文飘带 */
    ctx.save();
    ctx.globalAlpha *= 0.95;
    ctx.fillStyle = 'rgba(255,248,232,0.88)';
    ctx.beginPath();
    ctx.moveTo(-25, 37); ctx.lineTo(25, 37); ctx.lineTo(20, 45); ctx.lineTo(-20, 45); ctx.closePath();
    ctx.fill();
    ctx.strokeStyle = ink; ctx.lineWidth = 0.9; ctx.stroke();
    ctx.fillStyle = deep;
    ctx.font = font(6.8, '700', true);
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.fillText(motto, 0, 41);
    ctx.restore();

    ctx.restore();
  }

  root.VDLSupremeSeal = {
    BASE: BASE,
    draw: draw
  };
})(window);
