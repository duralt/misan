# MiSan 0.39.0 — APK completa y «Administrar» en un solo lugar

Pedidos de Alexis (18 dic 2026): «hay que dar una app completa tal como funciona en la web app» y que «Administrar» lleve al panel completo «para no estar abriendo una cosa aquí y otra allá».

## Por qué
La APK compila las versiones `*_vm.dart` de varias piezas, que eran dobles para las pruebas: en Android no hacen nada. Inventario (lectura de `lib/`, 18 dic):
- **Enlaces** (`abrirEnlace`): todo botón que abre WhatsApp u otro enlace. → arreglado en 0.38.2.
- **Archivos**: `descargarBytes` no guarda nada pero la app dice «Listo: descargamos…» (Excel del cuadre, Excel completo del san, plantilla); `elegirArchivo` (importar Excel), `elegirImagen` («Tomar o elegir foto»), `elegirComprobante` («Adjuntar comprobante», «Cambiar») devuelven nada.
- **Almacén local** (`almacenDelNavegador` → `AlmacenNulo`): no guarda la apariencia, el código de invitación a medio usar, la reapertura tras cerrar ni el borrador de «Nuevo san».
- **Entrar por enlace**: los enlaces https de invitación (`/u/…`, `/d/…`) abren el navegador, no la APK (el manifiesto solo tiene `misan://app`).
- **Barra del sistema**: el color que la web pone a la barra del navegador no tiene equivalente.
- La sesión sí persiste (supabase_flutter guarda en el teléfono) y el aviso de versión nueva de la APK sí funciona.
- El panel completo (`api.misan.do/admin/`) ya tiene Reportes (reportes de personas y errores de la app); le faltan las Opiniones, que hoy solo están en la pantalla «Administración de MiSan» de la app.

## Reglas
Mismo comportamiento y mismos textos que la web salvo donde Android obliga (diálogos del sistema). Nada cambia en la web salvo «Administración de MiSan». Datos de prueba inventados. El panel nunca se muestra dentro de otra página (mantiene `frame-ancestors 'none'`). La firma fija de Android no cambia y la llave nunca se imprime.

## 1. App en Android (`lib/`, `test/`, `pubspec.yaml`; y `android/app/src/main/AndroidManifest.xml` + `android/app/build.gradle.kts` solo para lo que se dice aquí)
- **Elegir archivo / imagen / comprobante**: selector del sistema (dependencia `file_picker`; para fotos con opción de cámara, `image_picker`). Mismos tipos y límites que la web: importar acepta los mismos formatos que hoy; el comprobante sale como imagen ≤ 300 KB igual que en la web (reducir tamaño y calidad hasta que quepa; si no cabe, el mismo mensaje de error que la web). Cancelar = como hoy en la web (nada pasa).
- **Descargar**: diálogo «Guardar» del sistema (`file_picker` `saveFile` con los bytes) con el mismo nombre de archivo que la web. «Listo: descargamos…» solo cuando de verdad se guardó; si la persona cancela, no se dice nada; si falla, el mismo aviso de fallo que la web.
- **Almacén local**: implementación con `shared_preferences` (lecturas síncronas: iniciar antes de `runApp`). Mismas claves que la web.
- **Entrar por enlace (App Links)**: filtro `https` con `autoVerify` para el anfitrión de la app de ese entorno (`app.misan.do` en real, `qa.misan.do` en QA; por `manifestPlaceholders` desde la variable que ya usa el flujo de la APK) y las rutas que hoy acepta `rutaDelEnlace` (`/u/`, `/d/`, `/sanes`, `/pagos`, `/perfil`). La ruta de entrada se lee igual que en la web.
- **Barra del sistema**: el mismo color que la web pone a la barra del navegador, con `SystemChrome`.
- Pruebas Dart con dobles para cada pieza nueva (elegir, guardar, almacén, ruta de entrada); ninguna prueba toca la plataforma.

## 2. «Administración de MiSan» abre el panel completo
- La fila sigue visible solo para quien administra (`soy_admin`, como hoy). Subtítulo: «Panel completo. Te pide tu código de verificación.» Al tocarla se abre `{MISAN_URL}/admin/`: en la web en una pestaña nueva; en Android dentro de la app con la vista de navegador del sistema (`LaunchMode.inAppBrowserView`), y si no se puede, en el navegador.
- Se quita la pantalla de reportes de la app (ruta `/admin`, `admin_real.dart`) y lo que solo ella usaba; la comprobación `soy_admin` se queda.
- **Base** (`supabase/`): `public.admin_opiniones(p_limite integer default 50, p_desde integer default 0, p_con_prueba boolean default false) returns jsonb`, con `admin_exigir('reportes', 1)`: `{"total": int, "promedio": numeric|null, "por_puntaje": {"1": int, … "5": int}, "ultimos_7_dias": int, "filas": [{"id", "creado", "puntaje", "comentario", "momento", "version", "persona": {"id", "nombre"}, "de_prueba"}]}`. Más nuevas primero; `p_limite` 1–200; totales respetan `p_con_prueba`. Solo `authenticated` puede ejecutarla.
- **Panel** (`admin/`): en Reportes, un selector «Reportes · Opiniones». Opiniones: promedio y cantidad, barras por puntaje (5→1), lista (puntaje, comentario, momento, versión, nombre, fecha) con «Ver más», opción de incluir cuentas de prueba como hoy en la app.

## 3. Servidor (`infra/`)
`https://{anfitrión de la app}/.well-known/assetlinks.json` para App Links, generado en el servidor a partir del certificado de la firma fija (paquete `com.misanrd.misan`, huella SHA-256 con dos puntos). Solo el certificado público; la llave nunca sale de su carpeta. `Content-Type: application/json`, sin redirecciones.

## Pruebas y entrega
Web: los 25 recorridos en Safari antes de real (cambia la fila de Perfil). Android: pruebas Dart con dobles + lista corta para que Alexis pruebe en su teléfono antes de anunciar nada: abrir WhatsApp, adjuntar comprobante, tomar foto, importar Excel, descargar el cuadre, cerrar y abrir la app (apariencia y borrador), abrir un enlace de invitación con la APK instalada, «Administración de MiSan».

## Descartado
- Mostrar el panel dentro de la app (iframe/WebView): obliga a quitar la protección contra ser mostrado dentro de otra página.
- Compartir en vez de guardar para las descargas: la web guarda; el diálogo «Guardar» es lo más parecido.

Versión `0.39.0+145` (la 0.38.2+144 es solo el arreglo de enlaces de la APK).
