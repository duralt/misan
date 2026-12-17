# Plan técnico: back office nuevo (`admin/`)

Encargo: `docs/relevo/2026-12-16-back-office-nuevo.md`. Vara: `docs/maquetas/back-office/` (1440×900).

## Principio
Se cambia cómo se pinta; la lógica (entrada, segundo paso, sesión, inactividad, `rpc()`, errores, niveles,
confirmaciones, paginación) no se toca. Única lectura nueva: `admin_reportes` con `p_limite: 1` por estado
(conteos de las píldoras y del contador rojo del menú). «Todos» usa la misma función con `p_estado: null`
(la base ya lo admite: sin filtro).

## Piezas comunes (admin.js)
- `icono(nombre, tamaño)`: SVG de trazo con `createElementNS`; trazos copiados de `maqueta.html`. El espacio de
  nombres SVG lo da el propio navegador (DOMParser), así no hay direcciones escritas en el código.
- `logo()`: la marca (cuadro rojo con los puntos) y la palabra «MiSan» en trazos, igual que la maqueta.
- `etiqueta(texto, tono)`: píldora suave con punto (tonos `verde`, `oro`, `rojo`, `tinta`, `neutro`).
- `cabecera` de página dentro de `mostrar()`: `header.cab` con `h2` (gancho `#panel h2`), línea de apoyo y una
  zona de acciones; el cuerpo sigue en `#panel .cuerpo`.
- `titulo(texto)`: título de bloque en Fraunces con raya de tinta de 2 px.
- Tablas: cabecera `.tabla-cab` y filas `.fila` (rejilla); en teléfono se apilan.
- `style.setProperty` solo para el largo de los tramos de la barra de sanes.

## HTML (index.html)
- `header.barra` pasa a ser el menú lateral (≥1024 px) o la barra de tinta de arriba (<1024 px): logo,
  «Back office» + `#entorno`, `#menu` (se muda aquí desde `#v-app`), pie con `#quien` (avatar, nombre, rol) y `#salir`.
- Entrada: `body` sin clase `en-app` → fondo de tinta, logo arriba y la ficha de papel centrada.
- `irA()` solo añade `body.en-app` cuando se ve `#v-app`.

## Etapas (commit y pruebas en cada una)
a. Armazón + piezas base + Resumen (fichas de atención, de un vistazo, barra de sanes, en línea).
b. Avisos: tres fichas de canal (`.wa .salud .etiqueta` = WhatsApp), plantillas con su para qué, fallos (fuera
   de `.lista .fila`), límites en fila con UN botón; el botón de pausa en la cabecera dentro de un `.wa`.
c. Reportes: píldoras con conteo, tabla + ficha del elegido (al lado en computadora, debajo de su fila en
   teléfono), control de tres opciones sobre el `select[aria-label='Nuevo estado']` (que sigue siendo el control
   real para teclado y lector), nota, Guardar, «Ver su ficha».
d. Personas y sanes, fichas, Bitácora y versiones, Quién entra.
e. Entrada (correo, código, segundo paso), aviso y diálogo.
f. Teléfono: barra arriba, menú deslizable, una columna; sin desbordes a 360/390/1024/1440.
g. Repaso con capturas a 1280, 1440 y 390.

## Ganchos que se conservan
Todos los ids de la lista del encargo, `#menu button[data-sec]`, `#panel h2`, `#panel .cuerpo`, `.fila`,
`button.fila`, `.fila-titulo`, `.fila-meta`, `.ficha-cab h2`, `form.buscar`, `.alta`, `role="tab"`, `.wa …`,
`form.wa-limites`, `.wa-campo`, `.wa .nota`, `.reporte`, `select[aria-label='Nuevo estado']`, `#dlg…`.
El contador del menú va en `::after` (atributo `data-cuenta`) para que el texto del botón siga siendo el título.

## Pruebas
Se ajustan las que miraban el aspecto viejo (textos de WhatsApp, nota interna, formulario por reporte) y se añaden:
fichas de atención que navegan, la oscura es la primera con cifra, cero tranquilo, «Nada pide tu atención ahora.»,
conteos de Reportes, elegir un reporte, «Ver su ficha», menú de teléfono a la vista, sin desbordes a 360/390/1024/1440.
