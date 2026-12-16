# Portada de misan.do

Página estática de presentación: `index.html` (un solo archivo, con CSS y JS en línea).
No usa frameworks, compilación, analítica ni cookies. Lo único externo es Google Fonts.

- Un solo DOM para celular y computadora. **Menos de 1024 px**: el diseño de celular (columna de
  640 px centrada). **Desde 1024 px**: el diseño de escritorio aprobado (contenedor de 1200 px; ninguna
  sección con «título a un lado y contenido al otro»). Lo de escritorio vive en el `@media (min-width:1024px)`
  del `<style>`; las piezas que solo existen en una de las dos vistas llevan la clase `solo-pc` o `solo-cel`.
- El contenido está duplicado a propósito: el HTML ya armado dentro de `#app` (se ve sin JS)
  y la plantilla `#tpl` que el script usa para repintar las partes interactivas
  (metas, calculadora, «cómo funciona», «para quién», preguntas). La plantilla usa huecos `{%x%}`,
  `<sc-if value="{%x%}">` y `<sc-for list="{%lista%}" as="x">`; el motor no rehace los nodos que no cambian,
  así que un campo de texto no pierde el foco ni el cursor mientras se escribe.
- `#app` debe ser el resultado de pintar `#tpl` con el estado inicial: si cambias la plantilla, cambia
  `#app` igual (o regenéralo desde el render en el navegador), o la página «salta» al primer clic.
- Bloques `data-fijo="nombre"`: contenido estático que solo está en `#app` (la película de celular, el
  escenario de escritorio, los pasos y las tarjetas de escritorio). En `#tpl` va el mismo elemento vacío y el
  motor lo deja quieto. Así la película no pesa el doble.
- El escenario de escritorio (`<!-- ESCENARIO ESCRITORIO … -->`, `data-fijo="escena-pc"`) es la película en
  panorámico (1200 × 460): el lío → llega MiSan → las seis metas a lo ancho → la ronda se vuelve el símbolo.
  Dura lo mismo que la de celular (33 s más el lema) y usa la misma narración (los `<p>` de `.e-narra`). Reusa el
  arte y muchas clases animadas del celular (`esc1`, `ex1`…, `libab`, `vibra`, `hop0`…, `clogo`, `cword`, `lw`); lo
  propio lleva el prefijo `pz` y su CSS está entre `/* == película panorámica (escritorio) == */` y su `fin`. Cada
  `@keyframes` va doble (`_a`/`_b`): «Ver de nuevo» alterna `.ra`/`.rb` en `#arranque` para reiniciar. Los 8
  cuadritos bajo el escenario (`.pzc`) se llenan de dos en dos con los actos. La película arranca sola siempre,
  también con movimiento reducido; en ese caso, mientras corre, el botón dice «Detener la animación» (salta al
  cuadro final quieto, clase `detenida` en `<html>`) y luego vuelve a «Ver de nuevo». El resto de la página sí
  respeta el movimiento reducido.
- Calculadora: atajos RD$500 a RD$5,000 y «Otro monto» (entero de 1 a 9,999,999), de 4 a 20 personas.
- «Cómo funciona» muestra un reproductor solo si la constante `VIDEO_URL` del script tiene un enlace `https://`
  (hoy está vacía: no se publica un botón de reproducir muerto).
- Se comprueba con `python3 portada/comprobar.py` (un solo h1, sin corchetes ni huecos,
  textos obligatorios y prohibidos, ids sin repetir, enlaces internos que existen, enlace a la app,
  peso menor de 600 KB).
- Para ver la página, abre `portada/index.html` en el navegador.
- La versión pública no promete lo que aún no existe: sin testimonios, cápsulas ni contacto.
