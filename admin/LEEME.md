# Back office de MiSan (página)

Página estática, sin framework ni compilación. Solo habla con el servidor por el cliente de Supabase
(`auth.*` y `rpc('admin_…')`). La URL de la API es `location.origin`; la llave pública sale de `./config.json`
(`{"entorno":"pruebas"|"piloto","anon":"…"}`, lo genera el despliegue; hay un molde en `config.ejemplo.json`).

## Archivos
- `index.html`, `admin.css`, `admin.js`: la página. Sin scripts ni estilos en línea.
- `vendor/supabase.js`: `@supabase/supabase-js` **2.120.0** (UMD, copiado de npm sin cambios). Para subir de versión:
  `npm pack @supabase/supabase-js@X.Y.Z`, copiar `package/dist/umd/supabase.js` y anotar la versión aquí.
- `fuentes/`: copia de `assets/fonts/*.ttf` (Fraunces e IBM Plex Sans).
- `comprobar.py`: revisa la política de contenido (`python3 admin/comprobar.py`).
- `pruebas/`: `python3 admin/pruebas/probar.py` (Playwright + chromium, API simulada con datos inventados;
  el servidor de pruebas pone la misma política de contenido que el real).
  `python3 admin/pruebas/probar.py --capturas CARPETA` guarda capturas a 390, 1280 y 1440 px.

## Política de contenido con la que debe servirse
`default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' data:; font-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'`

## Aspecto
- Sigue la maqueta aprobada de `docs/maquetas/back-office/` (lenguaje de la app en computadora): menú lateral de tinta
  desde 1024 px; por debajo, barra de tinta arriba con el menú en una fila que se desliza.
- Iconos y logo: trazos copiados de `maqueta.html`, construidos por el script (`icono(nombre, tamaño)`, `logoMarca()`,
  `logoPalabra()`). Sin archivos de imagen ni SVG en el HTML.
- El contador rojo de Reportes del menú y los números de las píldoras salen de `admin_reportes` con `p_limite: 1` por
  estado; «Todos» pide `admin_reportes` con `p_estado: null`.

## Notas
- Estados de reporte que ofrece la página: `abierto`, `en_revision`, `resuelto`, `descartado` (el contrato no los lista; ajustar en `ESTADOS_REPORTE` de `admin.js` si la base usa otros).
- El filtro de estado de sanes sale de las claves de `admin_resumen().sanes` (solo si la persona ve Resumen).
- El dibujo QR de las capturas es un dibujo falso con forma de QR; no se puede escanear.


## Errores de la app y Visitas (0.45.2)
- `admin_errores_app(p_dias)` (1, 7 o 30) y `admin_visitas(p_dias)` (7, 30 o 90). La forma del JSON se traduce en un solo sitio: `ADAPTADOR`, en `admin.js`.
- No tienen permiso propio: «Errores de la app» se ve con el de Reportes y «Visitas» con el de Resumen (`PERMISO_DE`, en `admin.js`).
- Si el servidor no tiene la función (404 o 42883), la sección dice «Todavía no disponible en este servidor.».

## Pulido (dic 2026)
- Estados de reporte: abierto, visto, resuelto, descartado. Se aplican al tocarlos (con «Deshacer»); el mismo error de la app repetido se junta en un renglón.
- Direcciones: `#reportes/<id>`, `#personas/persona/<id>`, `#personas/san/<id>`, `#avisos/fallos`, `#bitacora/versiones`. El atrás del navegador vuelve de la ficha a la lista.
- En el teléfono el menú va fijo abajo con «Más» (Bitácora y Accesos).
- Una sola confirmación, en línea (sin `<dialog>`). El Plus de un san se cambia desde «último recurso», al final de la ficha.
- La base ganó `supabase/migrations/20261219010000_panel_pulido.sql` (solo funciones `admin_*` y la restricción de estados de `reportes`).
