#!/usr/bin/env bash
# Le pone el sha del commit a main.dart.js y a flutter_bootstrap.js de una carpeta ya compilada,
# para que el navegador no se quede con una versión vieja. Uso: fijar_cache.sh <carpeta>
set -e
dir="$1"
sha=$(git rev-parse --short=8 HEAD)
cd "$dir"
test -f main.dart.js
mv main.dart.js "main.$sha.dart.js"
n=$(grep -o 'main\.dart\.js' flutter_bootstrap.js | wc -l)
echo "main.dart.js aparece $n vez/veces en flutter_bootstrap.js:"
grep -n -o '.\{0,50\}main\.dart\.js.\{0,30\}' flutter_bootstrap.js || true
if [ "$n" -lt 1 ]; then
  echo "::error::main.dart.js no aparece en flutter_bootstrap.js ($dir)"
  exit 1
fi
# Se cambian todas las referencias a la vez para que ninguna apunte al nombre viejo.
sed -i "s/main\.dart\.js/main.$sha.dart.js/g" flutter_bootstrap.js
echo "::notice::referencias a main.dart.js cambiadas en flutter_bootstrap.js ($dir): $n"
if [ -f flutter_service_worker.js ]; then
  sed -i "s/\"main\.dart\.js\"/\"main.$sha.dart.js\"/g" flutter_service_worker.js
fi
m=$(grep -o 'flutter_bootstrap\.js"' index.html | wc -l)
if [ "$m" -ne 1 ]; then
  echo "::error::flutter_bootstrap.js aparece $m veces en index.html (debe ser 1)"
  exit 1
fi
sed -i "s/flutter_bootstrap\.js\"/flutter_bootstrap.js?v=$sha\"/" index.html
# version.json: solo si algún script lo pide.
if [ -f version.json ] && grep -qs 'version\.json' flutter_bootstrap.js index.html flutter_service_worker.js; then
  mv version.json "version.$sha.json"
  sed -i "s/version\.json/version.$sha.json/g" flutter_bootstrap.js index.html flutter_service_worker.js 2>/dev/null || true
fi
# Prueba: ya no queda ningún main.dart.js sin sha.
if [ -e main.dart.js ] || grep -qs 'main\.dart\.js' flutter_bootstrap.js index.html; then
  echo "::error::quedó un main.dart.js sin sha ($dir)"
  exit 1
fi
grep -q "main.$sha.dart.js" flutter_bootstrap.js
grep -q "flutter_bootstrap.js?v=$sha" index.html
sed -i "s/__SHA__/$sha/" index.html
! grep -q "__SHA__" index.html
# ahora.json: la versión publicada, para que la app abierta sepa cuándo hay una más nueva y ofrezca actualizar.
# Se lee siempre fresca (la app le añade ?t=…), por eso no lleva sha en el nombre.
raiz="$(git rev-parse --show-toplevel)"
ver=$(grep -m1 '^version:' "$raiz/pubspec.yaml" | sed 's/^version:[[:space:]]*//')
printf '{"version":"%s","sha":"%s"}\n' "$ver" "$sha" > ahora.json
grep -q "\"version\":\"$ver\"" ahora.json
echo "::notice::caché fijada con $sha ($dir) · ahora.json $ver"
