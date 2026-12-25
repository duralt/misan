# Portada de misan.do

Página estática de presentación: `index.html`, con su CSS y su JS en `recursos/` (ver «Recursos con huella»). En inglés y francés: ver «Idiomas», al final.
No usa frameworks, compilación, analítica ni cookies. **Nada externo**: las fuentes se sirven desde `portada/fuentes/`.

- Un solo DOM para celular y computadora. **Menos de 1024 px**: el diseño de celular (columna de
  640 px centrada). **Desde 1024 px**: el de escritorio (contenedor de 1280 px; ninguna sección con «título a un
  lado y contenido al otro»). Lo de escritorio vive en el `@media (min-width:1024px)` de `portada.css`; las piezas que
  solo existen en una de las dos vistas llevan la clase `solo-pc` o `solo-cel`. El estilo va por clases (no en línea).
- **Orden (decisión del 18 dic 2026):** la apertura (`#inicio`) es la oferta fija desde el primer segundo —arriba el
  gancho «¿Te vuelves un lío al llevar el san?» y el h1 «Tu san claro: cada quien ve cuánto pone, cuándo cobra y quién
  ya pagó.»— y debajo la calculadora con la ronda (`#calcula`). Luego metas, «Cómo funciona» (tres pasos, la película
  y los vídeos), lo que MiSan hace, lo que MiSan es y lo que no es (con el registro de la ONAPI y la copia cifrada de
  cada noche), para quién es, planes, preguntas y el cierre (que repite el san de la visita: «Tu san de la boda:
  cobras el …»). Nada rota ni se mueve en la apertura.
- **El contenido se escribe una sola vez, dentro de `#app`** (así se lee sin JavaScript y sale desde el primer momento). Lo que
  cambia (calculadora, metas, preguntas, botones, barra) tiene además su plantilla, `TPL` en `recursos/portada.<huella>.js`, que el
  script usa para repintar. Usa huecos `{%x%}`, `<sc-if value="{%x%}">` y `<sc-for list="{%lista%}" as="x">`; el motor no
  rehace los nodos que no cambian, así que un campo de texto no pierde el foco ni el cursor mientras se escribe.
- Bloques `data-fijo="nombre"` (cabecera, oferta, «Cómo funciona», lo que hace, confianza, para quién, promesas, lema, pie): están
  solo en `#app`. En `TPL` va el mismo elemento vacío y el motor lo deja quieto (ni su contenido ni sus atributos). Un texto de
  ahí se cambia solo en `index.html`.
- Lo que no es fijo se cambia en los dos sitios, o la página «salta» al primer clic (lo revisa `probar_idiomas.py`). `#app` es `TPL`
  pintado con el estado inicial **en modo PRE** (`window.__MISAN_PRE__ = true` antes del motor): las fechas salen «—» y el enlace a
  la app sin datos, porque se calculan solo con JS al abrir (así no se ve una fecha vieja).
- **Calculadora** (las mismas cuentas que la app, `lib/calculadora.dart`): «Números» de 4 a 20 (uno por fecha),
  cuota con atajos RD$500 a RD$5,000 u «Otro monto» (entero de 1 a 9,999,999), «Cada cuánto», «Primer cobro» (de hoy en
  adelante; por defecto dentro de una semana) y «Comisión de quien organiza» de 0 % a 10 % (por defecto 0). Fechas con
  las reglas de la app: semanal el mismo día de la semana, mensual el mismo día del mes, quincenal ese día y el de 15
  días después (o antes), el 31 contado como 30. «Te llegan» = tu turno − tu cuota − la comisión (si hay); quien
  organiza no se cobra comisión en su turno. La ronda es la de la app: puestos unidos por una raya (llena hasta tu
  turno, punteada después), la fecha corta debajo y «Tú» sobre tu puesto.
- Todos los botones para crear dicen «Arma tu san gratis» y abren
  `https://app.misan.do/#/nuevo?cuota=<RD$ entero>&numeros=<n>&frecuencia=<semanal|quincenal|mensual>&primero=<AAAA-MM-DD>`
  con lo de la calculadora (si la app no lo entiende, abre «Nuevo san» vacío). «Entrar» es solo para iniciar sesión.
  Debajo de los principales: «Entras con tu correo · sin contraseña · sin tarjeta».
- **Barra de celular** (`.barra`): «Arma tu san gratis» con tu turno y lo que te llega. Aparece cuando no se ve ningún
  botón `[data-cta]` y se esconde cuando hay uno en pantalla (clase `con-barra` en `<html>`).
- **La película** (`#peli`, en «Cómo funciona»; dibujo y reproductor en `recursos/pelicula.<huella>.js`, sus animaciones en
  `pelicula.<huella>.css`; sin JavaScript se ve su cuadro final, `pelicula-cel` y `pelicula-pc.<huella>.webp`, que hace
  `python3 portada/generar_encuesta_imagen.py --pelicula`: córrelo si cambia el final, y después `traducir.py`): la escena de celular (390 × 460, `.e-escena`) y la panorámica de
  escritorio (1200 × 460, `.e-ancha`, clases `pz…`), con la misma narración (`.e-narra`). Arranca cuando se ve y se
  pausa si sale de la vista; el botón de la esquina dice «Pausar», «Seguir» y, al terminar, «Ver de nuevo» (los bucles
  se detienen: clase `quieta`). Con «reducir movimiento» queda quieta en el cuadro final y solo corre si la persona toca
  «Ver la película». Cuenta lío → MiSan → calma y salta las metas (tienen su propia sección): el guion adelanta todas
  sus animaciones de 11.85 s a 29.3 s de la línea de tiempo original (33 s). Cada `@keyframes` va doble (`_a`/`_b`):
  «Ver de nuevo» alterna `.ra`/`.rb` en `#peli`. Los seis cuadritos (`.pzc`) se llenan de dos en dos con los actos.
- «Cómo funciona» lleva los vídeos (`data-fijo="videos"`, clases `vd-…`): un reproductor y la lista; primero los de un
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
- **Fuentes** (`portada/fuentes/`, con huella y sus licencias OFL): Fraunces normal (peso 500–800, opsz 144 y SOFT 50
  fijos) e itálica 600, recortadas al juego latino; IBM Plex Sans 400–700 tal cual, en woff2.
- **Registro propio de la portada (modo Persuadir)**, distinto del de la app (DESIGN.md): Fraunces con SOFT 50 en
  600–700 para la voz (títulos, frases grandes, números de la ronda como en la app); IBM Plex Sans con cifras tabulares
  para todo dato (montos, fechas, «Te llegan»; «RD$» al 60 %); el ámbar puede ser texto solo sobre fondo oscuro.
  Sin etiquetas encima de los títulos, sin números de sección (los números son solo de los turnos), sin sellos ni
  tarjetas iguales: las listas son renglones de libreta.
- Se comprueba con `python3 portada/comprobar.py` (un solo h1 y que sea la oferta, calculadora arriba, película en
  «Cómo funciona» con «Pausar», sin corchetes ni huecos, textos obligatorios y prohibidos, ids sin repetir, enlaces
  internos que existen, enlace a la app y a «Nuevo san», vídeos, fuentes, recursos e imagen para compartir con huella,
  HTML menor de 90 KB).
- Para ver la página, abre `portada/index.html` en el navegador o sirve la carpeta: `python3 -m http.server -d portada`.
- La versión pública no promete lo que aún no existe: sin testimonios, cápsulas, contacto ni «quién está detrás»
  (pendiente de Alexis), ni cifras del piloto. La palabra es «comisión»; «cobrar» es solo recibir el turno.

## Recursos con huella (`portada/recursos/`)

- `comun.css` (fuentes, selector de idioma, «Saltar al contenido»: todas las páginas y `404.html`), `portada.css`, `pelicula.css`,
  `encuesta.css`, `portada.js`, `pelicula.js` y `encuesta.js`. Lo propio de las legales y de `404.html` son 2 KB y sigue en línea.
- Se llaman `nombre.<huella>.css`: 8 cifras del sha256 del contenido, así el navegador los guarda un año. **Se edita ese mismo
  archivo y se corre `python3 -I portada/traducir.py`**: le cambia el nombre, corrige las referencias de todas las páginas y rehace los
  JS traducidos (`portada.en.<huella>.js`…, que no se editan). `comprobar.py` falla si una referencia no existe, si la huella no es la del
  contenido o si sobra un archivo.
- El HTML que va dentro del JS se marca así: ``/*html*/`…` `` (`TPL` y las escenas de la película). `traducir.py` lo traduce como el de una página.
- **CSS crítico** (portada y encuesta): el `<style>` del `<head>` es lo que necesita la parte de arriba. Lo saca `traducir.py`
  (`critico()`) de las mismas hojas: las reglas cuyas clases, ids y etiquetas están en el `<body>` antes de la primera
  `<link rel="stylesheet">`. No se edita: `comprobar.py` falla si queda viejo. Las hojas completas van en el `<body>`, justo donde
  acaba esa parte (en la portada, antes de «Cambia los datos de tu san», `#datos`; `TPL` lleva ahí dos `<link data-fijo="hoja">` vacíos): no frenan el pintado de lo de arriba y funcionan sin JavaScript.
- **Letra provisional** (`comun.css`): Arial, Roboto o Georgia del aparato, ajustadas al ancho y alto de Plex y Fraunces, para que
  nada se mueva cuando llegan las nuestras.
- Se precargan Fraunces y Plex 400 en las legales (`PRECARGA`), Plex 400 en la encuesta y ninguna en la portada: ahí atrasaban el
  primer pintado. En la portada siguen en línea la clase `js`, `tr()` y el aviso de idioma.

## Buscadores, íconos y accesibilidad

- `sitemap.xml` lo escribe `traducir.py` (12 páginas con sus alternates); `robots.txt`, `site.webmanifest` y `404.html` se editan a mano.
  `comprobar.py` falla si el sitemap no coincide con las páginas que existen.
- **`404.html`**: una sola página en los tres idiomas, `noindex`, todo con rutas absolutas. El servidor debe darla con estado 404.
- **JSON-LD** (solo en la portada de cada idioma): lo arma `traducir.py` (`datos_estructurados`). Las preguntas salen del arreglo `GRUPOS`
  de `portada.js`: no se escriben aparte. Solo se dice lo que la página ya dice.
- **Íconos** (`favicon.ico`, `icono-192.png`, `icono-512.png`, `apple-touch-icon.png`): `python3 portada/generar_encuesta_imagen.py --iconos` los
  dibuja desde el SVG en línea de `index.html`, que sigue siendo la primera opción. Los enlaces van en `ICONOS` (`traducir.py`) y en `404.html`.
- **Letra en `rem`** (px ÷ 16), menos la película, que es un dibujo. Con la letra del navegador agrandada en un celular se aplica
  `@media (max-width:19.9em)`: con la letra normal, a 320 px o más, nunca entra.
- **Zonas táctiles de 44 px** a menos de 1024 px: relleno en los enlaces dentro de un texto, `::before` en el pie y el selector de idioma.
- Los puestos de la ronda no llevan `aria-label`: su nombre es su contenido («Turno 07 Tú, 15 abr»), con «Turno» y el nombre en `.oculto`.

## Encuesta pública (`portada/encuesta/`, se sirve en `https://misan.do/encuesta/`)

- `encuesta/index.html`, con `encuesta.css` y `encuesta.js` en `../recursos/` (sin frameworks, sin nada externo).
  Una pregunta por pantalla, con la ronda de 12 puestos arriba. Las preguntas viven en el arreglo `Q` de `encuesta.js` (claves `p1`…`p12`).
- **Entrada** (`inicio`): franja oscura con la ronda en anillo (12 puestos que se encienden uno a uno; quieta con «reducir movimiento»),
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
- **Imagen para compartir**: `python3 portada/generar_encuesta_imagen.py` (Playwright) escribe `compartir/encuesta.<huella>.jpg`,
  borra la anterior y actualiza los `<meta>` de la página.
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
  traducción (clave `texto|algo`), p. ej. en la barra de celular o en los globos de la película.
- **Bloques `<!--idiomas:cabeza|arriba|pie|aviso-->…<!--/idiomas-->`** (canonical, hreflang, selector ES · EN · FR y el aviso «Read this
  page in English»): los escribe `traducir.py` también en las páginas en español. El aviso sale solo en español (portada y encuesta),
  si el navegador prefiere inglés o francés; no redirige, no usa cookies y recuerda si se cerró (`misan_idioma_cerrado`).
- **Legales:** el español sale de `tools/generar_legales.py`; **después** se corre `traducir.py`, que llena los bloques de
  idioma y genera en/fr. `generar_legales.py --comprobar` no mira esos bloques, así que los dos quedan en verde; `comprobar.py` corre ambos.
  En en/fr llevan arriba que la versión en español es la que vale.
- Los vídeos y las imágenes para compartir siguen en español. Enlaces a Android: `/android/en/` y `/android/fr/`.
- **Encuesta:** guarda los mismos códigos en los tres idiomas y pide el código de correo con `data: {idioma}`.
- **Pruebas:** `python3 portada/probar_idiomas.py [--capturas CARPETA]` (12 páginas a 320, 390 y 1280 px, `#app` = `TPL`, calculadora,
  sin JavaScript, segunda página, CSS crítico, aviso, axe, zonas táctiles, letra al 150 %, `404.html`, JSON-LD e íconos). Necesita `axe_playwright_python`.
- **No se publican:** `traducir.py`, `idiomas/` y `probar_idiomas.py` (además de los de arriba).
