# Back office nuevo: encargo

**Qué es.** Rehacer la cara del back office (`admin/`) con el lenguaje de la app en computadora. El dueño vio la maqueta
y la aprobó tal cual («está nítido, me encantó»). Dijo del panel actual: «está como anticuado… esos botones están como
que quisiste salir de eso rápido». La vara es la maqueta, no «parecido».

**Referencias (en `docs/maquetas/back-office/`):**
- `1-resumen.png`, `2-avisos.png`, `3-reportes.png`: las tres pantallas aprobadas, a 1440×900.
- `maqueta.html`: el código de la maqueta (todo con estilos en línea: sirve para copiar medidas, colores, iconos SVG y el
  logo; NO se copia tal cual, el panel no admite estilos en línea).
- `app-real-1-inicio.png`, `app-real-3-pagos.png`: la app real en computadora, de donde sale el lenguaje.

## Reglas que no se negocian
1. Solo se toca `admin/` (y tu plan técnico en `docs/superpowers/plans/`). Nada de `.github/`, `supabase/`, `robots/`,
   `lib/`, `infra/`, `portada/`. No se publica ni se ejecutan flujos: eso lo hace quien dirige.
2. **La lógica no cambia.** Entrada por correo y código, segundo paso (alta y código), sesión en `sessionStorage`, cierre
   por inactividad, `rpc()`, traducción de errores, niveles y permisos (`nivelDe`, dueño), confirmaciones, paginación. Se
   cambia cómo se PINTA. Mismas funciones del servidor con los mismos argumentos; solo se permite una lectura extra:
   `admin_reportes` con `p_limite: 1` para saber cuántos hay en cada estado.
3. **Seguridad igual que hoy.** Sin estilos en línea (`style="…"`, `<style>`), sin scripts en línea, sin manejadores en
   atributos, sin dominios externos (las letras salen de `admin/fuentes/`). Los datos entran con `textContent`, nunca
   con `innerHTML`. `python3 admin/comprobar.py` debe seguir diciendo «Bien». Para valores que cambian (el ancho de una
   barra) usa SVG con atributos o `elemento.style.setProperty` desde el script, que la política permite.
4. Datos de ejemplo siempre inventados. Sin emojis. Todo en español, claro en una lectura. La palabra es «comisión»,
   nunca «ganancia».
5. Lo que el robot de aceptación y las pruebas usan para encontrar cosas **se conserva** (son ganchos, no estilo):
   - ids: `#entorno #quien #salir #contenido #cargando #v-correo #correo-aviso #f-correo #in-correo #correo-error
     #v-codigo #codigo-correo #f-codigo #in-codigo #codigo-error #codigo-otro #v-mfa-alta #qr #clave #f-mfa-alta
     #in-mfa-alta #mfa-alta-error #v-mfa-codigo #f-mfa-codigo #in-mfa-codigo #mfa-codigo-error #v-app #menu #panel
     #aviso #dlg #dlg-titulo #dlg-texto #dlg-no #dlg-si`
   - menú: `#menu button[data-sec=resumen|personas|avisos|reportes|bitacora|accesos]`, visibles sin abrir nada (también
     en teléfono); el título de la sección en `#panel h2`; el cuerpo en `#panel .cuerpo`.
   - listas: `#panel .fila` (y `button.fila` cuando la fila se pulsa), `.fila-titulo`, `.fila-meta`; `.ficha-cab h2`;
     `#panel form.buscar` con `input[type=search]` y `button[type=submit]`; `.alta` con `input[type=email]`,
     `select[aria-label=Rol]` y `button[type=submit]`; pestañas con `role="tab"`.
   - Avisos: `.wa`, `.wa .salud .etiqueta` (textos «Encendido», «En pausa», «Falta el número de MiSan»),
     `.wa .lista .fila .fila-titulo` (los cinco nombres de plantilla, en su orden), botones «Pausar los envíos»,
     «Sí, pausar», «Reanudar los envíos»; `form.wa-limites` con un `.wa-campo` por campo (su `label` con el mismo
     texto de hoy), `button[type=submit]` «Guardar cambios», la nota `.wa .nota` «Límites guardados.» y los errores
     bajo el campo con los textos de hoy. Quien solo mira no ve `button`, `input`, `select` ni `textarea` dentro de `.wa`.
   - Reportes: cada reporte es un `#panel .reporte` que contiene su texto; para quien edita hay un
     `select[aria-label='Nuevo estado']` o un control equivalente QUE CONSERVE ese `select` accesible (puede ir oculto
     a la vista si el control segmentado lo maneja, pero debe existir y funcionar con teclado y lector), un `textarea`
     y un `form`; quien solo mira no ve ninguno de los tres.
   - el diálogo `#dlg[open]` con `#dlg-si`/`#dlg-no`; la etiqueta de entorno en `#entorno`.
   Si un gancho estorba de verdad al diseño, no lo quites: dilo en el informe.

## El lenguaje (sale de la maqueta y de la app)
- Colores: tinta `#241612`, crema `#F7F2EE` (fondo), papel `#FFFCFA` (fichas), rojo `#A8341F` (acción principal y
  alertas), oro `#F2B33D` (lo activo en el menú, la cifra de la ficha oscura), borde `#EAD9CF`, texto suave `#6E5148`,
  café `#4A2C22`/`#7A5040`, vino `#7A2416` sobre rosa `#FBE3D6`, ámbar `#FCEBC2` con `#6B4A00`, verde `#1F5134` sobre
  `#D7E9DF`, neutro `#EFE6E0`, hueso `#F7EEE8`, error `#8C1D18`.
- Letras: Fraunces 600 para títulos y cifras grandes (es lo que usa la app real); IBM Plex Sans para lo demás. Cifras
  con `font-variant-numeric: tabular-nums`.
- Piezas: menú lateral oscuro de 248 px (logo, «Back office» + etiqueta de entorno en oro, secciones con icono de
  trazo, la activa en oro con barra a la izquierda, contador rojo en Reportes si hay abiertos, abajo quién eres y
  «Salir»); cabecera de página (línea pequeña roja opcional, título de 50 px, línea de apoyo); título de bloque en
  Fraunces con raya de tinta de 2 px debajo; fichas de papel con borde y radio 16; estados como píldoras suaves con
  punto de color (ya no cajas en mayúsculas); botones de 44–48 px de alto y radio 12 (rojo lleno = principal, borde =
  secundario, tinta = elegido); campos de 44–46 px con borde `#D9C4B8` y radio 10; tablas con cabecera pequeña en
  mayúsculas y raya de tinta, fila elegida en papel con borde rojo a la izquierda.

## Pantallas
**Resumen** (ver `1-resumen.png`). Arriba a la derecha, la salud del servidor. «Pide tu atención»: tres fichas con la
cifra grande que llevan a su sección: reportes abiertos → Reportes; pagos por revisar; avisos fallidos (24 h) → Avisos.
La ficha oscura es la primera que tenga más de cero, en ese orden; las que están en cero salen tranquilas («0», sin
rojo). Si las tres están en cero, una sola línea: «Nada pide tu atención ahora.» Textos de apoyo: «Sin responder.»,
«Esperan que quien cobra los confirme.», «En las últimas 24 horas.» «De un vistazo»: personas (y nuevas en 7 días),
sanes (suma de estados; «N en marcha»), pagos confirmados en 7 y en 30 días, avisos enviados en 24 h (y en cola).
«Sanes por estado»: barra de una línea con sus tres tramos y la lista debajo. «Lo que está en línea»: las piezas que
trae `versiones`. Quien no tiene permiso de resumen ve lo que hoy.

**Avisos** (ver `2-avisos.png`). Arriba a la derecha el botón de pausar o reanudar (con su confirmación de hoy). Tres
fichas de canal: WhatsApp (estado, «Hoy · N personas conectadas», enviados, en cola, omitidos, fallidos), Correo y
Notificaciones (el canal `push` se llama «Notificaciones» a la vista). «Plantillas en Meta» con una línea que dice para
qué sirve cada una (texto fijo, está en la maqueta) y su estado. «Últimos fallos». «Límites de WhatsApp»: los cuatro
campos en una fila con UN botón «Guardar cambios» (el formulario de hoy, misma lógica y mismos textos de error).

**Reportes** (ver `3-reportes.png`). Filtros en píldoras: Abiertos, Vistos, Resueltos, Todos, con su número. A la
izquierda la tabla (fecha, persona, qué dice a dos líneas, estado); a la derecha el reporte elegido: quién y cuándo, el
texto completo, «Pantalla · Versión», el estado como control de tres opciones, la nota interna, «Guardar» y «Ver su
ficha» (abre la ficha de esa persona, la que ya existe). Al entrar queda elegido el primero. Sin reportes: un vacío
dicho con claridad, no una tabla hueca.

**Las demás, con las mismas piezas:** Personas y sanes (pestañas, buscador, tabla; fichas de persona y de san con su
cabecera, sus datos en dos columnas y MiSan Plus con su confirmación), Bitácora y versiones (pestañas; tabla de
fecha · quién · qué hizo), Quién entra (tabla de accesos y el alta en una ficha), y la entrada (correo, código,
segundo paso): una ficha de papel centrada sobre el fondo de tinta, con el logo arriba.

**En teléfono (menos de 1024 px).** Barra de tinta arriba con el logo, la etiqueta de entorno y «Salir»; debajo, el
menú como fila que se desliza de lado (los seis botones siguen a la vista, sin cajón que abrir). Todo en una columna;
en Reportes el reporte elegido se abre debajo de su fila; los límites, uno bajo otro. Sin desbordes a 360 px.

## Pruebas y entrega
- `admin/pruebas/probar.py` (hoy 38): se ajustan las que dependían del aspecto y se AÑADEN las de lo nuevo (fichas de
  atención que navegan, la oscura es la primera con cifra, el estado tranquilo en cero; conteos de Reportes; elegir un
  reporte; «Ver su ficha»; menú de teléfono a la vista; sin desbordes a 360, 390, 1024 y 1440). Ninguna prueba de
  seguridad o de permisos se quita ni se afloja. `admin/comprobar.py` en «Bien».
- Capturas con `python3 admin/pruebas/probar.py --capturas /tmp/admin-nuevo` (a 1280 y a 390). Míralas tú antes de
  entregar, junto a la maqueta, y corrige lo que no se parezca.
- Commits pequeños en español en la rama `trabajo/admin-nuevo`, `git push`. Informe de menos de 300 palabras: qué quedó
  (archivo:línea), resultado exacto de las pruebas, en qué te apartaste de la maqueta y por qué, y qué ganchos tocaste.
