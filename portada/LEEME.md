# Portada de misan.do

Página estática de presentación: `index.html`, con su CSS y su JS en `recursos/` (ver «Recursos con huella»). En inglés y francés: ver «Idiomas», al final.
No usa frameworks, compilación, analítica ni cookies. **Nada externo**: las fuentes se sirven desde `portada/fuentes/`.

- **Diseño: «El almanaque»** (0.45.8; maqueta en `docs/maquetas/0456-portada-almanaque/`). Tu fecha es la hoja de hoy de un taco: rectas,
  sin esquinas redondas ni sombras; naranja lleno solo arriba y en el cierre, y papel, crema y tinta en medio.
- **Colores** (`:root` de `comun.css`): `--naranja` `#A8341F`, el exacto de la app, elegido por el dueño; `--papel` `#FFFCFA`, `--mesa` `#F7F2EE`, `--tinta`
  `#241612`, `--gris` `#6E5148`, `--linea` `#EAD9CF`, `--raya` `#D5BFB3`, `--ambar` `#F2B33D`. Con el naranja: papel 6.5:1, crema 5.9:1. El ámbar no es texto
  sobre naranja (3.6:1): solo adorno. El gris no va sobre naranja ni tinta.
- Un solo DOM para celular y computadora. **Menos de 1100 px (68.75em)**: una columna de 680 px. **Desde ahí**: escritorio (1280 px). Los cortes van
  en `em`: con la letra del navegador agrandada, una computadora usa la columna. `solo-pc` es lo que solo existe en escritorio.
- **Orden:** arriba el gancho, el h1 y el taco (`#calcula`) con los turnos; una franja con tres frases de «es / no es»; la calculadora y los meses
  (`#datos`); metas, «Cómo funciona» (tres pasos y los vídeos), lo que hace, lo que es y no es, para quién, planes, preguntas y el cierre.
- **El contenido se escribe una sola vez, dentro de `#app`** (así se lee sin JavaScript). Lo que cambia (el taco, la calculadora, metas, botones,
  barra) tiene además su plantilla, `TPL` en `recursos/portada.<huella>.js`, con la que se repinta. Usa huecos `{%x%}`, `<sc-if value="{%x%}">`
  y `<sc-for list="{%lista%}" as="x">`; el motor no rehace los nodos que no cambian, así que un campo no pierde el foco ni el cursor.
- Bloques `data-fijo="nombre"` (cabecera, oferta, franja, como, hace, confianza, quien, promesas, preguntas, lema, pie): están solo en `#app`; en `TPL` va
  el mismo elemento vacío y el motor lo deja quieto. **Un texto de ahí se cambia solo en `index.html`.**
- **Lo que no es fijo se cambia en `TPL`** y luego se corre `python3 portada/probar_idiomas.py --repintar`, que vuelve a escribir esa parte de `#app` pintada
  **en modo PRE** (`window.__MISAN_PRE__`), y después `traducir.py`. PRE es lo que se ve sin JavaScript: el ejemplo del 15 de enero al 30 de mayo,
  sin año, sin día de la semana y sin meses, y el enlace a la app sin datos (así no queda una fecha vieja escrita).
- **El taco:** el día en grande (`.j-d`), «Cobras el jueves 15 de abril» (con el año si falta casi uno), lo que te llega y los turnos (`.puesto`: tachado = ya
  cobró, naranja = tú). Arriba quedan los bordes de las hojas arrancadas (`.talones`, hasta 6) y abajo las que faltan (`.quedan`, hasta 4). El borde
  roto es una máscara, `--borde` en la clase `.rasgado`; la usan también los pasos, los planes y el cierre.
- **La animación** (`abre()` y `suelta()`, en `portada.js`): al abrir pasan cuatro hojas en un segundo hasta tu fecha; al cambiar de fecha cae la hoja vieja.
  Son copias dentro de `.vuela` (vacía en la página, oculta a los lectores de pantalla) que se quitan solas. No mueven nada, la fecha se lee
  desde el principio y con «reducir movimiento» no salen. Sustituye a la película «De la libreta a MiSan», que se quitó en la 0.45.8.
- **Los meses** (`.meses`): recuadro = ya cobraron, naranja = tú, tinta = faltan. Con más de seis se ven seis, con el tuyo dentro, y «Ver los N meses».
- **Preguntas:** todas escritas en la página, en `<details>`. Con JavaScript se ve un tema a la vez; sin él, los tres con su título. El JSON-LD sale de ahí.
- **Calculadora** (las mismas cuentas que la app, `lib/calculadora.dart`): «Números» de 4 a 20 (uno por fecha),
  cuota con atajos RD$500 a RD$5,000 u «Otro monto» (entero de 1 a 9,999,999), «Cada cuánto», «Primer cobro» (de hoy en
  adelante; por defecto dentro de una semana) y «Comisión de quien organiza» de 0 % a 10 % (por defecto 0). Fechas con
  las reglas de la app: semanal el mismo día de la semana, mensual el mismo día del mes, quincenal ese día y el de 15
  días después (o antes), el 31 contado como 30. «Te llegan» = tu turno − tu cuota − la comisión (si hay); quien
  organiza no se cobra comisión en su turno.
- Todos los botones para crear dicen «Arma tu san gratis» y abren
  `https://app.misan.do/#/nuevo?cuota=<RD$ entero>&numeros=<n>&frecuencia=<semanal|quincenal|mensual>&primero=<AAAA-MM-DD>`
  con lo de la calculadora (si la app no lo entiende, abre «Nuevo san» vacío). «Entrar» es solo para iniciar sesión.
  Debajo de los principales: «Entras con tu correo · sin contraseña · sin tarjeta».
- **Barra de celular** (`.barra`): «Arma tu san gratis» con tu turno y lo que te llega. Aparece cuando no se ve ningún
  botón `[data-cta]` y se esconde cuando hay uno en pantalla (clase `con-barra` en `<html>`).
- «Cómo funciona» lleva los vídeos (clases `vd-…`): un reproductor y la lista; primero los de un
  minuto y al final el completo, con su duración y su peso. Los archivos están en `portada/videos/` y se sirven desde el
  mismo dominio. Cada botón de la lista lleva `data-v` (vídeo vertical), `data-pv` (su carátula) y, si existe,
  `data-hv`/`data-ph` (horizontal): en computadora se usa el horizontal si lo hay; en celular, siempre el vertical.
  Ningún vídeo se descarga hasta tocar (`preload="none"`); si no carga, se dice y se puede intentar otra vez. Los
  nombres llevan una huella de 8 cifras (`nombre.3fa9c2b1.mp4`) para que el servidor los guarde en caché un año: si
  cambias un archivo, cambia su nombre. Las carátulas (720×1280 y miniatura 180×320) son un cuadro real de la app
  sacado del propio vídeo.
- **Subtítulos** (`videos/subtitulos/nombre.<es|en|fr>.<huella>.vtt`): solo «crear un san» y «cómo funciona» (vertical y
  horizontal comparten voz). El botón del vídeo los nombra con `data-sub-es/en/fr`. En `/en/` y `/fr/` salen encendidos; en
  español, apagados (la imagen ya lleva letras). Se editan y `traducir.py` les pone la huella; `comprobar.py` exige en
  en/fr las mismas pistas y tiempos que en es, 2 líneas y 40 letras como mucho. Los demás vídeos no tienen guion revisado.
- **Fuentes** (`portada/fuentes/`, con huella y sus licencias OFL): «Sofia Titulos» (Sofia Sans Extra Condensed, peso 800–900: títulos, botones y números
  grandes) y «Sofia Sans» (400–800: el texto). Variables, recortadas al juego latino y a esos pesos: 38 KB las dos. No hay cursiva.
- Se comprueba con `python3 portada/comprobar.py` (un solo h1 y que sea la oferta, el taco arriba con su ejemplo, animación que
  respeta «reducir movimiento», naranja exacto, preguntas completas, sin corchetes ni huecos, textos obligatorios y prohibidos, ids sin repetir, enlaces
  internos que existen, enlace a la app y a «Nuevo san», vídeos, fuentes, recursos e imagen para compartir con huella,
  HTML menor de 70 KB).
- Para ver la página, abre `portada/index.html` en el navegador o sirve la carpeta: `python3 -m http.server -d portada`.
- La versión pública no promete lo que aún no existe: sin testimonios, cápsulas, contacto ni «quién está detrás»
  (pendiente de Alexis), ni cifras del piloto. La palabra es «comisión»; «cobrar» es solo recibir el turno.

## Recursos con huella (`portada/recursos/`)

- `comun.css` (fuentes, colores, cabecera, botón, pie, selector de idioma y «Saltar al contenido»: todas las páginas y `404.html`), `portada.css`,
  `encuesta.css`, `portada.js` y `encuesta.js`. Lo propio de las legales y de `404.html` son 2 KB y sigue en línea.
- Se llaman `nombre.<huella>.css`: 8 cifras del sha256 del contenido, así el navegador los guarda un año. **Se edita ese mismo
  archivo y se corre `python3 -I portada/traducir.py`**: le cambia el nombre, corrige las referencias de todas las páginas y rehace los
  JS traducidos (`portada.en.<huella>.js`…, que no se editan). `comprobar.py` falla si una referencia no existe, si la huella no es la del
  contenido o si sobra un archivo.
- El HTML que va dentro del JS se marca así: ``/*html*/`…` `` (`TPL`). `traducir.py` lo traduce como el de una página.
- **CSS crítico** (portada y encuesta): el `<style>` del `<head>` es lo que necesita la parte de arriba. Lo saca `traducir.py`
  (`critico()`) de las mismas hojas: las reglas cuyas clases, ids y etiquetas están en el `<body>` antes de la primera
  `<link rel="stylesheet">`. No se edita: `comprobar.py` falla si queda viejo. Las hojas completas van en el `<body>`, justo donde
  acaba esa parte (en la portada, antes de la calculadora, `#datos`; `TPL` lleva ahí dos `<link data-fijo="hoja">` vacíos): no frenan el pintado de lo de arriba y funcionan sin JavaScript.
- **Letra provisional** (`comun.css`): Arial o Roboto del aparato, ajustada al ancho y alto de las nuestras, para que nada se mueva cuando llegan.
- Se precargan las dos fuentes en las legales (`PRECARGA`), la del texto en la encuesta y **ninguna en la portada**: medido en red lenta, precargarlas ahí atrasa
  el primer pintado de 0.28 a 0.43 s. Por lo mismo, el JSON-LD va al final del `<body>`. En la portada siguen en línea la clase `js`, `tr()` y el guion del aviso de idioma (en el `<head>`: dentro del `<body>` atrasaba el primer pintado).

## Buscadores, íconos y accesibilidad

- `sitemap.xml` lo escribe `traducir.py` (12 páginas con sus alternates); `robots.txt`, `site.webmanifest` y `404.html` se editan a mano.
  `comprobar.py` falla si el sitemap no coincide con las páginas que existen.
- **`404.html`**: una sola página en los tres idiomas, `noindex`, todo con rutas absolutas. El servidor debe darla con estado 404.
- **JSON-LD** (solo en la portada de cada idioma): lo arma `traducir.py` (`datos_estructurados`). Las preguntas salen de los
  `<details>` de la página: no se escriben aparte. Solo se dice lo que la página ya dice.
- **Íconos** (`favicon.ico`, `icono-192.png`, `icono-512.png`, `apple-touch-icon.png`): `python3 portada/generar_encuesta_imagen.py --iconos` los
  dibuja desde el SVG en línea de `index.html`, que sigue siendo la primera opción. Los enlaces van en `ICONOS` (`traducir.py`) y en `404.html`.
- **Letra en `rem`** (px ÷ 16). Con la letra del navegador agrandada en un celular se aplica
  `@media (max-width:19.9em)`: con la letra normal, a 320 px o más, nunca entra.
- **Zonas táctiles de 44 px** a menos de 1100 px; los enlaces dentro de un texto llevan relleno.
- Los turnos no llevan `aria-label`: su nombre es su contenido («Turno 7, Tú, 15 abr»), con «Turno» y el nombre en `.oculto`.

## Encuesta pública (`portada/encuesta/`, se sirve en `https://misan.do/encuesta/`)

- `encuesta/index.html`, con `encuesta.css` y `encuesta.js` en `../recursos/` (sin frameworks, sin nada externo).
  Una pregunta por pantalla, con la ronda de 12 puestos arriba. Las preguntas viven en el arreglo `Q` de `encuesta.js` (claves `p1`…`p12`).
- **Entrada** (`inicio`): franja naranja con la ronda en anillo (12 puestos que se encienden uno a uno; quieta con «reducir movimiento»),
  tarjeta del premio («Tus 2 primeros sanes con MiSan Plus, gratis.»), botón «Empezar» y la línea de consentimiento con «Privacidad».
  Cabe entera sin scroll en 390×700 y 360×640. El pie de privacidad solo va en la entrada y en el final; el cierre repite la franja con la ronda completa.
- **Modo prueba** (`?o=prueba`): cinta «Modo prueba · estas respuestas no cuentan»; si ya había terminado, empieza limpio con id nuevo;
  las despedidas traen «Probar otra vez». Sin ese parámetro, quien termina ve la despedida y no repite.
- **Filtro de «Nunca he estado en uno»**: pantalla `f1` (parte del puesto 1). Se guarda en `p1` como `nunca_si`, `nunca_tal_vez` o
  `nunca_no` (mientras no contesta, `nunca`). «No» termina (`p_terminada = true`) con una despedida; «Sí» y «Tal vez» saltan a `p11`.
- Datos: POST JSON al mismo origen (`/encuesta/api/...`); la página no lleva llaves, las pone el servidor. Se guarda tras cada
  respuesta (cada envío lleva todo, así un fallo de red se repara solo en el siguiente paso). Progreso en `localStorage`
  (`misan_encuesta_v1`; `misan_encuesta_hecha_v1` marca que ya terminó). El `access_token` nunca se guarda.
- El precio de `p11` (99, 125 o 199) se sortea una vez y queda guardado.
- **Imagen para compartir**: `python3 portada/generar_encuesta_imagen.py` (Playwright) escribe `compartir/encuesta.<huella>.jpg`; con
  `--portada`, `compartir/misan.<huella>.jpg`. Borra la anterior y actualiza los `<meta>` de su página; después, `traducir.py`.
- **Pruebas**: `python3 portada/encuesta/probar.py [--capturas]` (Playwright; sirve `portada/` en 127.0.0.1 y simula la API).
- `generar_encuesta_imagen.py` y `encuesta/probar.py` **no son parte del sitio**: el workflow de publicar debe quitarlos del paquete
  (junto a `comprobar.py` y `LEEME.md`): `rm -f "$pkg/generar_encuesta_imagen.py" "$pkg/encuesta/probar.py"`.

## Idiomas (`/en/` y `/fr/`)

- **La fuente es el HTML en español.** `portada/en/` y `portada/fr/` los genera `traducir.py` y se guardan en el repositorio: no se
  editan a mano. Catálogos: `idiomas/en.json` y `idiomas/fr.json` («español → traducción», según `tools/idiomas/GLOSARIO.md`).
- **Si cambias un texto en español:** `python3 -I portada/traducir.py --faltan en` dice qué claves faltan; ponlas en los dos
  catálogos, corre `python3 -I portada/traducir.py` y luego `comprobar.py`, que falla si algo está viejo, falta, sobra, no
  coinciden los huecos o las etiquetas, o queda español suelto (excepciones: `IGUALES` y `FIJOS`, en `traducir.py`).
- **En el JS**, todo texto que ve la persona va como `tr('…', { x: valor })`: en español devuelve lo mismo; en los generados se cambia
  el literal. Nunca se traducen los códigos (`semanal`, `nunca_si`…). `data-ctx="algo"` en un elemento da a ese texto otra
  traducción (clave `texto|algo`); p. ej., en la barra de celular.
- **Bloques `<!--idiomas:cabeza|arriba|pie|aviso|datos-->…<!--/idiomas-->`** (canonical, hreflang, el desplegable de idioma, que es un `<details>` sin JavaScript, los del pie, JSON-LD y el aviso «Read this
  page in English»): los escribe `traducir.py` también en las páginas en español. El aviso sale solo en español (portada y encuesta),
  si el navegador prefiere inglés o francés; no redirige, no usa cookies y recuerda si se cerró (`misan_idioma_cerrado`).
- **Legales:** el español sale de `tools/generar_legales.py`; **después** se corre `traducir.py`, que llena los bloques de
  idioma y genera en/fr. `generar_legales.py --comprobar` no mira esos bloques, así que los dos quedan en verde; `comprobar.py` corre ambos.
  En en/fr llevan arriba que la versión en español es la que vale.
- Los vídeos y las imágenes para compartir siguen en español. Enlaces a Android: `/android/en/` y `/android/fr/`.
- **Encuesta:** guarda los mismos códigos en los tres idiomas y pide el código de correo con `data: {idioma}`.
- **Pruebas:** `python3 portada/probar_idiomas.py [--capturas CARPETA]` (12 páginas a 320, 390 y 1280 px, `#app` = `TPL`, calculadora, el almanaque y su animación,
  sin JavaScript, segunda página, CSS crítico, aviso, axe, zonas táctiles, letra al 150 %, `404.html`, JSON-LD e íconos). Necesita `axe_playwright_python`.
- **No se publican:** `traducir.py`, `idiomas/` y `probar_idiomas.py` (además de los de arriba).
