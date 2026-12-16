# Encargo: MiSan en computadora (app.misan.do)

Para la sesión de Claude que lo tome. Léelo entero antes de tocar nada. El dueño del proyecto usa el
celular: respóndele en español, corto y con la respuesta primero.

## Qué hay hoy

- MiSan es una app Flutter web para llevar sanes. La app real vive en `app.misan.do`.
- Está hecha para teléfono. En pantalla ancha todo va en una columna centrada de 640 px
  (`ColumnaCentrada` y `anchoMaximoApp` en `lib/main.dart`). Dentro de esa columna, `MediaQuery`
  dice 640 de ancho, no el de la ventana: muchas pantallas cuentan con eso.
- La portada (`portada/index.html`, misan.do) ya tiene versión de escritorio. Úsala como referencia
  del lenguaje visual: marca «Flamboyán», Fraunces para titulares e IBM Plex Sans para el resto,
  los mismos colores.

## Qué se pide

Que la app se vea y se use bien en una computadora (1024 px de ancho en adelante), sin cambiar
nada en el teléfono.

1. **Primero una maqueta gráfica, sin programar.** Tres pantallas en 1440 × 900 con datos
   inventados: Inicio (mis sanes), un san por dentro (turnos, miembros, pagos) y Pagos. El dueño la
   aprueba o la corrige. No sigas sin su visto bueno.
2. **Después el plan**, corto: qué cambia en `ColumnaCentrada`, qué navegación lleva el escritorio
   (por ejemplo, menú al lado en vez de barra de abajo), cuántas columnas por pantalla y a partir de
   qué ancho.
3. **Después programar**, pantalla por pantalla, con su prueba antes del código.

## Reglas que no se negocian

- **Por debajo de 720 px la app queda idéntica a hoy.** Los 22 recorridos de aceptación corren en
  WebKit a 390 × 844 y no pueden cambiar de resultado.
- Trabaja solo en la rama `trabajo/escritorio-app` y solo en `lib/`, `test/` y, si hace falta,
  `web/index.html`. No toques `.github/`, `supabase/`, `infra/`, `servicios/`, `portada/`,
  `admin/` ni `robots/`. No cambies la versión de `pubspec.yaml`: la pone quien publica.
- Cada `git push` a la rama corre «Probar rama» (análisis y pruebas). Es la única automatización
  que puedes usar. **No lances** flujos `servidor-*`, `aceptacion` ni ningún otro, **no fusiones a
  `main` y no publiques**. La sesión principal revisa el cambio, lo fusiona y lo publica.
- El repositorio es público. Datos de prueba siempre inventados: ningún nombre, correo, teléfono o
  dirección real en código, pruebas, capturas, mensajes de commit ni registros. No pidas, leas ni
  escribas llaves o contraseñas.
- No cambies textos ni agregues funciones o promesas nuevas. Si hace falta un texto nuevo (un
  rótulo del menú), que se entienda en una sola lectura; se dice «comisión», nunca «ganancia».
- Diseño con criterio propio, que no parezca plantilla. Nada de ensanchar la columna y ya: en
  escritorio el espacio se usa (lista y detalle lado a lado, resumen fijo, tablas donde ayuden).
- Accesibilidad: cada texto que deba leerse va en su propio nodo de `Semantics` (ya hubo un fallo
  por textos fundidos en un grupo sin rótulo), foco de teclado visible, blancos de 44 px o más, y
  todo se puede hacer con teclado y ratón.

## Cómo se comprueba

- Prueba de widget por pantalla en dos tamaños: 1280 × 800 (lo nuevo) y 390 × 844 (igual que hoy).
- `flutter analyze` sin avisos y «Probar rama» en verde.
- Capturas finales en 1440, 1024 y 390 con datos inventados, para que el dueño las vea.

## Qué entregar

La rama subida, un resumen de menos de 150 palabras (qué cambió, qué probaste, qué quedó fuera) y
las capturas. Si algo es ambiguo o es una decisión de negocio, pregunta antes de decidir.
