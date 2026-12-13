// Núcleo compartido por la página y la prueba: arma una llave Ed25519 en formato OpenSSH.
function unir() { let n = 0; for (const a of arguments) n += a.length; const r = new Uint8Array(n); let o = 0; for (const a of arguments) { r.set(a, o); o += a.length; } return r; }
function u32(n) { return new Uint8Array([(n >>> 24) & 255, (n >>> 16) & 255, (n >>> 8) & 255, n & 255]); }
function txt(s) { return new TextEncoder().encode(s); }
function cad(b) { if (typeof b === 'string') b = txt(b); return unir(u32(b.length), b); }
function b64(u) { let s = ''; for (let i = 0; i < u.length; i++) s += String.fromCharCode(u[i]); return btoa(s); }
function armarOpenSSH(semilla, publica, comentario, azar4) {
  const blobPub = unir(cad('ssh-ed25519'), cad(publica));
  let priv = unir(azar4, azar4, cad('ssh-ed25519'), cad(publica), cad(unir(semilla, publica)), cad(comentario));
  const relleno = [];
  for (let i = 1; (priv.length + relleno.length) % 8 !== 0; i++) relleno.push(i);
  priv = unir(priv, new Uint8Array(relleno));
  const todo = unir(txt('openssh-key-v1\0'), cad('none'), cad('none'), cad(''), u32(1), cad(blobPub), cad(priv));
  const lineas = b64(todo).match(/.{1,70}/g).join('\n');
  return {
    privada: '-----BEGIN OPENSSH PRIVATE KEY-----\n' + lineas + '\n-----END OPENSSH PRIVATE KEY-----\n',
    publica: 'ssh-ed25519 ' + b64(blobPub) + ' ' + comentario
  };
}
async function crearLlave(comentario) {
  const par = await crypto.subtle.generateKey({ name: 'Ed25519' }, true, ['sign', 'verify']);
  const p8 = new Uint8Array(await crypto.subtle.exportKey('pkcs8', par.privateKey));
  const pub = new Uint8Array(await crypto.subtle.exportKey('raw', par.publicKey));
  if (p8.length !== 48 || pub.length !== 32) throw new Error('formato inesperado');
  const semilla = p8.slice(16);
  return armarOpenSSH(semilla, pub, comentario, crypto.getRandomValues(new Uint8Array(4)));
}
if (typeof module !== 'undefined') module.exports = { crearLlave };
