# Herramientas de idiomas

El español se escribe en el código y es la clave: `tr('Guardar')`, `tr('Debes {dinero}', {'dinero': x})`. Las traducciones viven en
`assets/idiomas/en.json` y `fr.json`. Todo es Python 3 sin nada que instalar y se corre desde la raíz del repo.

**En cada versión nueva:** se programa en español como siempre → `envolver.py` → se mira `informe.md` → `claves.py` → se traducen las
claves que falten → `comprobar.py --estricto`.

## `envolver.py [--comprobar] [rutas…]`
Envuelve en `tr(…)` los textos para la gente de `lib/`, quita los `const` que estorban, convierte en captador las constantes con texto
y agrega la importación de `idioma.dart`. Lo ya envuelto no se toca: correrlo dos veces no cambia nada.
- `--comprobar` no escribe; lista lo que cambiaría y sale con 1 si hay algo.
- Sin rutas, también escribe `informe.md`: lo que parece texto y no se envolvió, con su motivo.

Marcas para decirle qué hacer (al final de la línea, o en bloque hasta `// idiomas: dentro`):
- `// idiomas: no` · bloque `// idiomas: fuera`: es un dato (nombres inventados, códigos, lo que va al servidor). No se traduce.
- `// idiomas: clave` · bloque `// idiomas: claves`: está en una constante y se traduce al mostrarlo, con `tr(variable)`.
- `// idiomas: clave (día)`: igual, con contexto. Para lo que en español se escribe igual con dos sentidos («mar»: marzo o martes): se
  muestra con `trx('día', variable)` y en los catálogos la clave es `día|mar` (se traduce solo lo de después de la barra).
- `// idiomas: columna 2`: al final de una tabla `a|b|c`, su segunda columna son textos que se traducen al mostrarlos.

Una palabra suelta en minúsculas (`'confirmado'`) puede ser un dato: el guion no la envuelve, la anota. Si es texto, `tr('…')` a mano.
Lo que va en `ErrorDeServidor('…')` se queda en español, sin `tr`: se traduce al mostrarlo y el código lee el original. También es clave.
Los textos de `enum` y de clases `const` llevan campo privado y captador: `String get titulo => tr(_titulo);`.

## `dart_textos.py`
El lector de textos de Dart y el clasificador que usan las demás. Las reglas de «no envolver» están en las listas `EXCLUIR_HONDO`,
`EXCLUIR_CERCA`, `EXCLUIR_NOMBRE` y `NO_SE_TRADUCEN`; si aparece una función nueva que recibe datos, se agrega ahí y se le hace su prueba.

## `servidor.py [--lista]`
Saca de `supabase/migrations/` los mensajes que la base manda a la gente, de la última definición de cada función. `%` y `%s` quedan
como `{0}`, `{1}`…. Sin nada, enseña los mensajes dinámicos o armados a pedazos, que conviene mirar; con `--lista`, todas las claves.

## `claves.py`
Escribe `claves.json`: cada texto que se traduce, en qué archivos sale y si es de la app o del servidor. `"neutra": true` = sin letras
fuera de los valores, no necesita traducción. Se corre después de `envolver.py` y se sube con el cambio.

## `comprobar.py [--estricto]`
Compara las claves (las calcula de nuevo, no lee `claves.json`) con los dos catálogos e imprime
`IDIOMAS: N claves · faltan en: A · faltan fr: B · valores distintos: C · sobran: D` y hasta 30 ejemplos de cada cosa. «Valores
distintos»: la traducción no trae los mismos `{valores}`. Con `--estricto` sale con 1 si A, B o C no son cero.

## Pruebas
`python3 -m unittest discover -s tools/idiomas/pruebas`

El glosario y los criterios de traducción están en `GLOSARIO.md` (léelo antes de traducir textos nuevos).
