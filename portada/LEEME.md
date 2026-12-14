# Portada de misan.do

Página estática de presentación: `index.html` (un solo archivo, con CSS y JS en línea).
No usa frameworks, compilación, analítica ni cookies. Lo único externo es Google Fonts.

- El contenido está duplicado a propósito: el HTML ya armado dentro de `#app` (se ve sin JS)
  y la plantilla `#tpl` que el script usa para repintar las partes interactivas
  (metas, demostración, calculadora, «cómo funciona», «para quién», preguntas).
- Se comprueba con `python3 portada/comprobar.py` (un solo h1, sin corchetes ni huecos,
  textos obligatorios y prohibidos, enlace a la app, peso menor de 600 KB).
- Para ver la página, abre `portada/index.html` en el navegador.
- La versión pública no promete lo que aún no existe: sin testimonios, cápsulas ni contacto.
