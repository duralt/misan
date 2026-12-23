# La app en tres idiomas (0.45.0) — plan

> Se ejecuta con agentes por carpeta (Fable dirige; Opus el guion; Sonnet app, base y robots; Haiku revisa).

**Meta:** la app completa en español (por defecto), inglés y francés, con selector al entrar y en Perfil.
**Diseño:** `docs/superpowers/specs/2026-12-23-app-en-tres-idiomas-0450.md` · **Maquetas:** `docs/maquetas/0450-idiomas/`

## Reglas para todos
- En español la app debe quedar IGUAL, letra por letra: las pruebas que ya existen pasan sin tocarlas.
- Función de traducción: `tr` (no `t`: ese nombre ya se usa para el tema). Plural: `tn`. Servidor: `trServidor`.
- Claves = el texto en español tal como queda en el código; valores con nombre entre llaves: `{total}`.
- No se traducen: MiSan, MiSan Plus, «¡Chin a chin, todos llegan!», «san», nombres propios, dinero.
- Datos de prueba inventados. Nada de `.github/`. Cada agente solo toca sus carpetas y empuja solo su rama.
- Versión `0.45.0+158`. Migración `20261224010000_idioma.sql`.

## Contrato entre las partes

### `lib/idioma.dart` (lo escribe App; Guion usa las mismas firmas)
```dart
enum Idioma { es('es', 'Español'), en('en', 'English'), fr('fr', 'Français');
  const Idioma(this.codigo, this.nombre); final String codigo; final String nombre;
  static Idioma deCodigo(String? codigo); }            // desconocido o null → Idioma.es
ValueListenable<Idioma> get idiomaEnUso;
String tr(String es, [Map<String, Object?>? valores]);  // reemplaza cada {clave}; sin traducción → español
String tn(num n, String uno, String otros, [Map<String, Object?>? valores]); // n == 1 → uno; pone {n}
String trServidor(String mensaje);                      // texto exacto o plantilla con {0}, {1}…
Future<void> iniciarIdioma();                           // al arrancar: lee lo guardado en el aparato y carga su catálogo
Future<void> cambiarIdioma(Idioma idioma);              // carga el catálogo, guarda en el aparato y avisa
bool get idiomaElegidoAqui;                             // la persona eligió idioma en este aparato
void fijarIdiomaParaPruebas(Idioma idioma, {Map<String, String>? catalogo});
```
- Catálogos: `assets/idiomas/en.json` y `assets/idiomas/fr.json`, objeto plano `{"español": "traducción"}`.
- Claves del servidor: el mensaje en español con `{0}`, `{1}`… donde la base pone `%` o `%s`.
- `trServidor`: primero texto exacto; si no, la plantilla con más texto fijo que encaje entera; cada valor capturado
  pasa por el catálogo si es una clave exacta; si nada encaja, devuelve el mensaje tal cual.

### Base
- `personas.idioma text not null default 'es' check (idioma in ('es','en','fr'))`
- `public.mi_idioma() returns text` (con sesión; sin fila → `'es'`)
- `public.poner_idioma(p_idioma text) returns void` (otro valor → `Ese idioma no está disponible.`)

### Herramientas (`tools/idiomas/`)
- `envolver.py [--comprobar]`: envuelve literales de `lib/`; repetible; deja `tools/idiomas/informe.md` con lo que no pudo.
- `claves.py`: escribe `tools/idiomas/claves.json` = `[{"clave","donde":[archivos],"origen":"app"|"servidor"}]`.
- `comprobar.py [--estricto]`: imprime `IDIOMAS: N claves · faltan en: A · faltan fr: B · valores distintos: C · sobran: D`.

## Tareas

### 1 · Guion (Opus) — rama `trabajo/0450-envolver` — `tools/idiomas/` y, para validar, `lib/`
- Lector de literales de Dart (comillas simples, dobles, triples, crudas, `$x`, `${…}` con cadenas anidadas, cadenas
  pegadas) y clasificador «es texto para la gente».
- No envolver: importaciones, anotaciones, `Key`/`ValueKey`, `RegExp` y cadenas crudas, claves de mapa e índices,
  comparaciones (`==`, `!=`, `contains`, `startsWith`…), `case`, nombres de tabla/columna/función, formatos de fecha,
  `assert`/`print`/`debugPrint`/errores de programación, lo ya envuelto, `lib/idioma.dart`, generados.
- Interpolación → valores con nombre (`$nombre` → `{nombre}`; `${a.b}` → `{b}`; `${f(x)}` → `{f}`; repetidos con número).
- `const`: quitar los `const` que encierran un literal envuelto; declaraciones `const`/`static const` de nivel superior
  con texto → captador (`get`) cuando tienen tipo escrito; lo demás al informe.
- Importar `idioma.dart` con ruta relativa donde haga falta.
- Pruebas del guion en `tools/idiomas/pruebas/` (se corren aquí, sin Flutter). Validar en la rama: «Probar rama» con
  0 errores y las mismas pruebas pasando.
- A mano tras el guion: enums y clases `const` con etiquetas (campo privado + captador que traduce), valores por
  defecto, listas de meses y días.

### 2 · App (Sonnet) — rama `trabajo/0450-app` — `lib/`, `test/`, `assets/idiomas/`, `pubspec.yaml`
- `lib/idioma.dart` según el contrato; guardar la elección con el almacén que ya usa «Apariencia».
- `lib/widgets/selector_idioma.dart`: pastilla (`PastillaIdioma`) y hoja (`mostrarHojaIdioma`).
- Pastilla en `MarcoEntrar`; fila «Idioma» en Perfil › La app, antes de «Apariencia».
- `main.dart`: `supportedLocales` es/en/fr, `locale` del idioma en uso, y la app se vuelve a crear al cambiar.
- Cuenta: tras entrar, si aquí no se eligió → `mi_idioma()`; si se eligió → `poner_idioma`. Al cambiar con sesión → `poner_idioma`.
- Errores del servidor: `ErrorDeServidor` muestra `trServidor(mensaje)` y conserva el original para el código que lo lee.
- Pruebas: `test/idioma_0450_test.dart` (tr, tn, trServidor, deCodigo) y `test/idioma_ui_0450_test.dart` (pastilla,
  hoja, Perfil, cambio de idioma con un catálogo de prueba). Versión `0.45.0+158`.

### 3 · Base (Sonnet) — rama `trabajo/0450-base` — `supabase/`
- Migración y `supabase/tests/99_idioma.sql`; correr `base-de-datos.yml` en su rama.

### 4 · Junta (Fable)
- Unir 2 y 3, traer las herramientas de 1, correr `envolver.py` sobre la junta, arreglos a mano (agente 1),
  `claves.py`, traducciones por tandas (Sonnet), `comprobar.py --estricto`, revisión (Haiku).

### 5 · Robots (Sonnet) — rama `trabajo/0450-robots` — `robots/`
- R29 (inglés) y R30 (francés): elegir idioma al entrar, entrar, Inicio, «Nuevo san» (primeros pasos), Perfil, volver a
  español. Capturas y lista de textos visibles para cazar español suelto.

### 6 · Publicar en pruebas, 31 recorridos, capturas a Alexis, y a real con su visto bueno

## Qué revisar con lupa
- Un texto usado a la vez como etiqueta y como dato de lógica (comparado, guardado o enviado al servidor): no se traduce el dato.
- Texto guardado en la base desde la app (nombre de plantilla, notas): se guarda en el idioma de quien lo escribe; no envolver datos.
- Mensajes del servidor que la app lee con expresiones regulares: deben leer el original en español.
- `final` de nivel superior o `static` con texto: se calcula una vez y se quedaría en el idioma viejo → captador.
- Frases armadas a pedazos que en inglés o francés cambian de orden.
- Textos largos en francés (20 % más): desbordes.
