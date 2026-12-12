/*
 * 维兰德公国 · 证件鉴权哈希
 * ------------------------------------------------------------
 * 用于二维码内 AUTH 行与 PDF 元数据 /VDLAuth。
 * 对称盐值属于内部程序配置；外部仅凭文档无法重新推导。
 */
(function (root) {
  'use strict';

  var SALT = 'VDL-GRAND-DUCAL-SEAL-1871-INTERNAL';

  function fnv1a(str) {
    var h = 2166136261 >>> 0;
    str = String(str);
    for (var i = 0; i < str.length; i++) {
      h ^= str.charCodeAt(i);
      h = Math.imul(h, 16777619) >>> 0;
    }
    return h >>> 0;
  }

  function hash(core) {
    var h1 = fnv1a(SALT + '|' + core);
    var h2 = fnv1a(core + '|' + SALT + '|' + h1);
    return (h1.toString(16).padStart(8, '0') + h2.toString(16).padStart(8, '0')).toUpperCase();
  }

  function corePayload(fields) {
    return [
      'T=' + (fields.type || ''),
      'NO=' + (fields.docNo || ''),
      'RM=' + (fields.roman || ''),
      'SX=' + (fields.sex || ''),
      'DB=' + (fields.dob || ''),
      'ST=' + String(fields.status || '').charAt(0).toUpperCase(),
      'DC=' + (fields.decision === 'APPROVED' || fields.decision === '1' ? '1' : '0'),
      'ID=' + (fields.issue || ''),
      'VL=' + (fields.expiry || ''),
      'FC=' + fnv1a(fields.photo || '').toString(16).padStart(8, '0'),
      'BC=' + fnv1a(fields.nudePhoto || '').toString(16).padStart(8, '0')
    ].join('\n');
  }

  root.VDLAuth = {
    SALT: SALT,
    fnv1a: fnv1a,
    hash: hash,
    corePayload: corePayload
  };
})(window);
