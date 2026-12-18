# Novedades de cada versión de la APK

Un archivo por versión: `novedades/<versión>.json` (la versión de `pubspec.yaml`, sin la compilación).

```json
{"version": "0.39.1", "fecha": "AAAA-MM-DD", "nuevo": ["…"], "arreglado": ["…"]}
```

- Se escribe en palabras de quien usa la app, una idea por línea, 1 a 120 caracteres, hasta 6 por lista.
- Sin datos reales ni nombres de personas.
- «Android · APK» no avisa una versión sin su archivo: lo copia al servidor y `infra/publicar_apk.sh` arma con él
  la página `https://<portada>/android/` y los campos de `ultima.json` que la app muestra en el aviso.
- La tarjeta del aviso enseña las 3 primeras de «nuevo»; la página, todas.
