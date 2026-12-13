// Crea una llave SSH con el MISMO código que usa la página «Llave de MiSan» y la escribe en disco.
// Solo para el ensayo: comprueba que una llave hecha en el navegador sirve con OpenSSH de verdad.
const { crearLlave } = require('./llave_nucleo.js');
const fs = require('fs');
const destino = process.argv[2];
if (!destino) { console.error('uso: llave_de_pagina.js <archivo>'); process.exit(2); }
crearLlave('misan-ci').then((k) => {
  fs.writeFileSync(destino, k.privada, { mode: 0o600 });
  fs.writeFileSync(destino + '.pub', k.publica + '\n');
}).catch((e) => { console.error(String(e)); process.exit(1); });
