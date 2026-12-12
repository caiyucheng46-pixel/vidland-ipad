/*
 * 维兰德公国 · 大公文书数字签名权威
 * ------------------------------------------------------------
 * 内部签名密钥（模拟 HSM 固化密钥），仅官方制发终端持有。
 * 私钥不可导出；对外只公开公钥，由 verify.js 内嵌用于验签。
 * 任何外部副本（含伪造端）都没有本文件的私钥，因此无法签发
 * 能通过验签的文书 —— 这正是 ULTRA 档"官方内部通道"的价值。
 */
(function (root) {
  'use strict';

  /* 内部签名私钥：ECDSA P-256，extractable=false */
  var PRIVATE_JWK = {
    kty: 'EC', crv: 'P-256',
    x: '3DqKrQndccVjH5Qr7BI5v8QtGaU9-dAMbaUcBcx7DaA',
    y: 'saqa25XlRrbf5dkSZEvqRJNwocwJhJRTdLD81NDh4Qg',
    d: 'fZcWHdNWM-pqxu7KgIfQWjS0r42XWVaxvBnfHz1Tk7k'
  };

  var keyPromise = null;

  function b64u(buf) {
    var b = new Uint8Array(buf), s = '';
    for (var i = 0; i < b.length; i++) s += String.fromCharCode(b[i]);
    return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  }

  function key() {
    if (!keyPromise) {
      keyPromise = root.crypto.subtle.importKey(
        'jwk', PRIVATE_JWK, { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign']
      );
    }
    return keyPromise;
  }

  /* 对规范化载荷做 ECDSA-SHA256 签名，返回 base64url */
  function sign(core) {
    return key().then(function (k) {
      return root.crypto.subtle.sign(
        { name: 'ECDSA', hash: 'SHA-256' }, k, new TextEncoder().encode(String(core))
      );
    }).then(function (sig) { return b64u(sig); });
  }

  root.VDLSeal = {
    BUILD: '1',
    sign: sign,
    hasPrivateKey: true
  };
})(window);
