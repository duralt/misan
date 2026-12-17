# Textos cambiados en las pantallas del teléfono (0.37.0)

Solo el teléfono (y la APK). La computadora no cambia. «Lector» = lo que dice el lector de pantalla (y lo que leen
los robots en el árbol de accesibilidad).

## Para los robots (`robots/aceptacion.py`)

- **`flujo_excel` (línea 888) y el recorrido de la línea 1909** tocan `^Nuevo san$` desde Inicio. Con al menos un
  san, Inicio ya no tiene «Nuevo san» (junto a «Ver todos» no cabe a 320 px con letra 1.3×): está en la pestaña
  Sanes. Sin sanes sigue en Inicio. Si la cuenta del robot tiene sanes, debe ir antes a «Sanes».
- Ningún recorrido busca en Inicio un san terminado o cancelado (revisado): Inicio ahora solo lista sanes vivos.
- Siguen igual para los robots: «Hola, » (el lector dice «Hola, {nombre}»), la cuota de Pagos (el lector sigue
  diciendo «{san}. Cuota del jue 17 dic 2026: RD$…»), «Pagar mi cuota», «Adjuntar comprobante», «Ya pagué»,
  «Agregar personas» / «Personas y fechas», «Empezar el san», «Tus cuotas y lo que falta confirmar», «Para ahora»,
  «Más adelante» (en el lector).
- **San que se arma (teléfono, líneas 2135 y 2328):** abajo ya no sale «Falta que acepten N de M. Ver quiénes ›» ni
  «Falta(n) …: hay … y el san es de …» cuando el bloque de arriba lo dice. Buscar «Para empezar faltan N» /
  «Para empezar falta(n) {N números|N personas}», «Aceptaron X de Y» y «Ver quiénes faltan» (abre «Invitaciones»).
  Esa razón sigue en el tooltip de «Empezar el san». Las demás razones («Agrega al menos otra persona.», «Falta poner
  quién cobra en cada fecha.», cambios sin guardar) siguen abajo.

## Etiquetas de sección (todas las pantallas)

| Antes | Ahora | Pantalla |
|---|---|---|
| «Te toca», «Tus sanes», «Para organizar (N)», «Para ahora», «Más adelante», «Ya pagados», «Sin terminar» (título de grupo) | Se ven en MAYÚSCULAS pequeñas; el lector las dice igual que antes | Inicio, Pagos, Sanes |

## Inicio

| Antes | Ahora |
|---|---|
| Banda «Inicio» con la fecha larga y la marca (con gorrito en Navidad) | Cabecera sobre el papel: la marca pequeña (con gorrito en Navidad, decorativa) a la izquierda, «Hola,» y el nombre en dos renglones (lector «Hola, {nombre}»); la fecha larga ya no sale |
| Título «Te toca» | Ficha roja «TE TOCA» / «TE TOCA HOY» (lector «Te toca» / «Te toca hoy») |
| «1 cuota por pagar · RD$X» | Monto grande «RD$X», «Cuota del {jueves 17 dic} · {san}» y botón «Pagar mi cuota» (abre esa cuota) |
| «N cuotas por pagar · RD$X» | Monto grande, «N cuotas por pagar · {sanes}» y botón «Ver mis cuotas» (nuevo; lleva a Pagos) |
| «N pago(s) por confirmar» | Cuadrito con N + «Pago por confirmar» / «Pagos por confirmar» + «Revisa si te llegó el dinero.» |
| «N invitación(es) sin responder» | Cuadrito con N + «Invitación sin responder» / «Invitaciones sin responder» + nombres de los sanes |
| Íconos «+» (tooltip «Nuevo san») y «Calculadora» en la banda | «Ver todos» junto a «Tus sanes» (con sanes) o «Nuevo san» (sin sanes); «Unirme con un código» y «Calculadora» como botones abajo («Unirme» ahora sale siempre) |
| Tarjeta: «Por números · administras · en marcha», «RD$X el número · próxima fecha … · cobra …» y la ronda | Píldora «En marcha» / «Armándose» / «Terminado» / «Cancelado»; «Por números · administras · {personas}»; rayas por fecha con «Fecha i de n · hoy» y «Tú cobras en la K» / «Hoy cobras tú» / «Cobra(n) …» |
| — | Nuevo: «Ningún san en marcha» · «Los terminados están en Sanes.» (si todos están terminados) |
| — | Nuevo: icono «Compartir invitación» en la tarjeta del san que organizo y se arma |

## Pagos

| Antes | Ahora |
|---|---|
| Banda «Pagos» | Cabecera «Pagos» · «Tus cuotas y lo que falta confirmar» (mismos textos) |
| — | Nuevo arriba: «POR PAGAR AHORA» RD$X «1 cuota / N cuotas»; «POR CONFIRMAR» N «pago(s) que te enviaron» |
| Fila «{san}» + «Cuota del jue 17 dic 2026: RD$X» | Tarjeta «Cuota del {jueves 17 dic}», «{san} · RD$X» y botón «Pagar» (lector como antes) |
| Fila «N pagos por confirmar» → la revisión | Sección «TE ENVIARON»: «{nombre} · RD$X», «Cuota/Comisión/Pago del 17 dic · {san}» y botón «Revisar» (lector «Revisar el pago de {nombre}»), que abre la revisión de hoy. No hay «Me llegó» en Pagos |

## Pagar mi cuota

| Antes | Ahora |
|---|---|
| «{san} · jue 17 dic 2026» arriba a la izquierda | Arriba al centro: «CUOTA DEL JUEVES 17 DIC», el monto grande y debajo «{san} · jue 17 dic 2026» |
| «Te toca pagar RD$X» (título grande) | Igual, como línea de estado bajo el monto (también «Cuota pagada · …» y «Enviado … · falta que confirmen») |
| — | Nuevo: botón «Copiar el monto» |
| — | Nuevo: «1 · Envíaselo a {nombre}» y «2 · Adjunta el comprobante» |
| Ícono de persona | Iniciales de quien cobra |
| — (maqueta: «Ya se la envié» y «Le avisamos a quien organiza») | **No adoptado**: sigue «Ya pagué» (los robots lo tocan y «Ya se la envié» ya es el botón de la comisión); «quien organiza» no siempre es quien cobra |

## San

| Antes | Ahora |
|---|---|
| Barra de arriba con el nombre en una línea | Cabecera sobre el papel: nombre en Fraunces (hasta dos renglones), «Compartir invitación» (si se puede invitar) y el menú |
| Línea «RD$X el número · mensual · N fechas» y «{personas}» | Píldoras «RD$X el número», «N fechas», «{personas}» (lector: la línea de antes y las personas) |
| — | Nuevo bloque: «Para empezar faltan N» (o «Faltan …: hay … y el san es de …», o «Ya aceptaron todos»), «Aceptaron X de Y», «Invitar» y «Ver quiénes faltan» |
| Fila «Invitaciones · N sin aceptar» | No sale mientras está el bloque (mismo destino que «Ver quiénes faltan») |
| La ronda | «FECHAS» con un cuadrito por fecha, «La K es hoy, {jueves 17 dic}» / «Próxima: la K, …», leyenda «Hoy» / «Próxima» y «Tú cobras en la K» |
| Barra de abajo: «Agregar personas», «Invitar», «Personas y fechas», «Sortear», «Empezar el san» | Una fila: «Agregar personas» (si no hay nadie más) o «Personas y fechas», «Sortear» (si se sortea en la app) y «Empezar el san» (con candado si no se puede, y el porqué en su tooltip). «Invitar» pasó al bloque de arriba |
| «Falta que acepten N de M. Ver quiénes ›» / «Falta(n) …: hay … y el san es de …» bajo los botones | No salen si el bloque de arriba ya lo dice (siguen en el tooltip de «Empezar el san»); las demás razones y «Dejarlo en N» siguen abajo |

## Sanes y Perfil

| Antes | Ahora |
|---|---|
| Banda «Sanes» / «Perfil» | Cabecera sobre el papel con los mismos textos |
| Sanes: todos los sanes en el orden de siempre | Vivos primero; terminados y cancelados después, bajo «TERMINADOS» (nuevo) |

## Tema oscuro (Flamboyán)

Fondo, tarjeta, capa elevada, borde, tinta y tinta suave «por capas» (colores de la maqueta); los botones llenos de
estas pantallas van en rojo y los enlaces en ámbar.
