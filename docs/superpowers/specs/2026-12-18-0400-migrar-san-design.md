# Migrar un san que ya empezó — diseño (0.40.0)

Aprobado por Alexis el 18 dic 2026 («Entiendo que sí, que está bien, sí») sobre las tres maquetas de
`docs/maquetas/0400-migrar/` (datos inventados). Todo lo que no dicen las maquetas ni este documento queda al
constructor, con las reglas de siempre del proyecto.

## Para qué

Quien organiza un san que ya va por la mitad (en libreta, en Excel o en un grupo de WhatsApp) hoy no puede pasarlo a
MiSan: la base rechaza un san cuya primera fecha ya pasó («La primera fecha ya pasó.»), y aunque lo aceptara, todas
las cuotas de antes saldrían como atrasadas. Sin esto, quien ya tiene un san andando tiene que esperar meses a que
termine para empezar con MiSan. Con esto se pasa hoy y, desde la próxima fecha, MiSan lleva las cuentas.

## Objetivos

- Una entrada nueva «Migrar un san» en «Nuevo san».
- El san entra completo: todas sus fechas (también las que ya pasaron) y toda su gente, en su orden real.
- Lo que ya pasó queda como pasó: entregas hechas y cuotas pagadas fuera de la app, salvo las que quien organiza
  marque como debidas.
- Desde la primera fecha sin entregar, el san funciona igual que cualquier san activo (pagos, comprobantes,
  confirmar, avisos, cuadre, salidas).

## No objetivos (v1)

- Sanes que se rifan en cada entrega («rifa cada entrega»): no se ofrecen al migrar.
- Traer el historial de comprobantes o pagos parciales de antes.
- Volver a migrar o deshacer una migración.
- Cambiar el «Crear un san» o el «Traerlo de Excel» de hoy: siguen idénticos.

## Anti-objetivos (sería un fracaso aunque funcione)

- Que a alguien le llegue un aviso, WhatsApp o notificación por una cuota o un pago de antes de migrar.
- Que un san normal acepte fechas pasadas.
- Que lo de antes se mezcle con lo de la app de forma que el cuadre o los pagos digan algo falso: lo de antes se ve
  como «Pagado antes de MiSan», nunca como confirmado por alguien en una fecha que no fue.

## Cómo se ve (lo aprobado)

1. **«Nuevo san» → «¿Qué quieres hacer?»**: opción nueva, segunda de la lista, «Migrar un san» con la etiqueta
   «NUEVO» y la línea «Uno que ya empezó en libreta, Excel o WhatsApp» (maqueta 1).
2. **«¿Dónde lo llevas hoy?»** (sin maqueta; mismo estilo de preguntas de «Nuevo san»):
   - «En Excel» — «Subes o pegas tu lista»: el importador de siempre, que acepta fechas pasadas.
   - «En libreta o WhatsApp» — «Te pregunto paso a paso»: el asistente de «Crear un san», que acepta una primera
     fecha pasada, no pregunta cómo se decide el orden (queda «a mano»: quien organiza pone a cada quien en su
     fecha) y no ofrece «rifa cada entrega».
3. Se arma la gente como siempre (lista del Excel, «Armar», invitaciones, «La llevo yo»).
4. **«Empezar el san»** en un san por migrar abre los dos pasos de migración antes de empezar:
   - **«¿Hasta dónde va tu san?»** — «Toca la última entrega que ya se hizo.» Lista de fechas con quién cobra en
     cada una; las de hasta la elegida dicen «✓ Ya cobró»; la siguiente, «Le toca · aquí empieza MiSan». Debajo:
     «Van X de N. Lo de antes queda como pagado. Desde el {fecha siguiente}, MiSan lleva las cuentas y avisa.»
     Botón «Seguir». Debe quedar al menos una fecha sin entregar (maqueta 2).
   - **«¿Alguien quedó debiendo?»** — «Marca quién debe cuotas de antes. Los demás quedan al día.» Dos opciones:
     «No, todos están al día» (la de entrada) y «Sí, hay quien debe», que abre la lista de la gente con − n + y
     «Al día» / «Debe 1 cuota» / «Debe N cuotas». Nota: «Esas cuotas quedan como atrasadas en la app.» Botón
     «Migrar san» (maqueta 3). El tope de cada persona son las fechas de antes en que esa persona debía cuota.
5. Al tocar «Migrar san», en una sola operación: se empieza el san (las mismas reglas de «Empezar el san»), se marca
   lo de antes y el san queda activo.

## Reglas

- Solo quien organiza migra. Solo un san creado desde «Migrar un san» y que todavía no empezó.
- «Lo de antes» = las fechas hasta la elegida (incluida). Cada una queda entregada. Cada cuota que alguien debía en
  esas fechas queda pagada «antes de MiSan», salvo las N más recientes de quien se marcó con N.
- Las cuotas que quedan debidas son atrasos normales de la app (mismo trato que cualquier atraso).
- La primera fecha sin entregar puede estar ya vencida (se migra tarde): es la entrega en curso, con sus atrasos
  normales.
- Lo de antes no avisa a nadie: ni WhatsApp, ni notificaciones, ni recordatorios. Los avisos de siempre empiezan con
  la primera fecha sin entregar.
- Lo de antes se ve como «Pagado antes de MiSan» en pagos, cuadre, Excel del cuadre y lo que vea cada persona; no
  pide comprobante, no está «por confirmar» y no se puede rechazar.
- En un san normal todo sigue igual: las fechas pasadas se siguen rechazando.

### Decisiones tras la revisión del constructor (mías, siguiendo «lo de antes queda como pagado»)

- **Comisión de quien organiza.** En las fechas de antes también queda pagada: la migración escribe, además de las
  cuotas, los pagos de comisión (`ganancia`) que tocaban en esas fechas, confirmados y «antes de MiSan». Nadie queda
  con «Te falta mandarle … de comisión» por una fecha de antes. El asistente no pregunta nada nuevo: la comisión es
  la que tenga el san.
- **«Ya cobró» y entrega en curso.** No cambia la lógica de hoy: el estado de cada fecha sigue saliendo de su fecha,
  como en cualquier san. Las fechas de antes además quedan con `entregada = true` (así `cambiar_fecha` no las mueve);
  hay que comprobar que eso no cambie lo que muestra ninguna pantalla frente a la regla por fecha (por ejemplo el
  «próximo» de `sanes_reales.dart`), y si cambia algo, que coincida con la regla por fecha. Solo se pueden elegir
  como «última entrega hecha» fechas de hoy o anteriores. Si se migra tarde y la siguiente fecha ya pasó, se ve igual
  que un san normal con esa entrega atrasada.
- **Las deudas que se marcan** son atrasos normales: se ven atrasadas y les aplica lo mismo que a cualquier atraso
  (hoy, solo «Recordar pago» a mano). «No avisa a nadie» vale para lo que escribe la migración: ni esos pagos ni la
  migración dejan avisos, notificaciones ni filas en las colas de WhatsApp.
- **Empezar.** Las mismas reglas de «Empezar el san»: quien tenga la invitación sin responder la responde, o quien
  organiza la marca con «La llevo yo», antes de migrar.

## Enfoques considerados

- **A. Pagos reales marcados (elegido).** Al migrar se escriben pagos confirmados de tipo cuota, marcados como
  «antes de MiSan», y las fechas de antes quedan entregadas. Todo lo que ya calcula deudas, atrasos, cuadre y avisos
  (`estado_cuotas` y lo que lo usa) sigue igual y da bien. Hay que cuidar que esos pagos no disparen avisos.
- **B. Regla en `estado_cuotas`.** Guardar «migrado hasta» en el san y que la vista dé por pagado lo de antes.
  No escribe filas, pero toca la vista de la que depende todo el dinero y obliga a enseñar a cada pantalla a mostrar
  pagos que no existen. Más riesgo.
- **C. Solo las fechas que faltan.** Rompe la cuenta del san (las fechas salen del cupo) y pierde quién ya cobró.
  Descartado.

## Base de datos (decidido)

- El san guarda que se está migrando desde que se crea por «Migrar un san» y, al empezar, que ya se migró y hasta qué
  fecha.
- Las reglas de «fecha ya pasada» (`crear_san` en la rama a medida, `armar_san` y cualquier otra de un san en
  formación) se relajan solo para un san por migrar.
- Una función nueva, la única que migra, hace en una transacción: valida (quién, qué san, fecha elegida, deudas),
  corre las reglas y efectos de empezar el san, marca entregadas las fechas de antes, escribe los pagos «antes de
  MiSan» (cuotas: monto = lo que esa persona debía en esa fecha según `estado_cuotas`, a quien recibe como lo decide
  `anotar_pago_por`; comisión: la `ganancia` de esa fecha, como la calcula hoy `estado_cuotas`; todos anotados y
  revisados por quien organiza) y deja el san activo y migrado. Una segunda llamada falla.
- Los pagos «antes de MiSan» se distinguen con su propia marca en `pagos`; `trg_wa_pago` y cualquier otro disparador
  o cola de avisos los ignoran.
- Permisos como el resto de funciones de quien organiza (RLS y `security definer` con el patrón del proyecto).

## App (decidido)

- `lib/pantallas/nuevo.dart`: la opción, «¿Dónde lo llevas hoy?» y el modo migrar del asistente y del importador.
- La barra del san (donde está «Empezar el san»): en un san por migrar, abre los dos pasos y llama a la función nueva.
- Donde se listan pagos (persona, pagos, cuadre, Excel del cuadre): «Pagado antes de MiSan». Un pago de antes no
  genera recibo: la app no lo vio (decisión tras la revisión).
- Web y APK iguales. Versión 0.40.0+148. Para la APK: `novedades/0.40.0.json`.

## Pruebas

- pgTAP nuevo: quién puede, qué san, al menos una fecha sin entregar, solo fechas de hoy o antes como «última
  entrega hecha», tope de deudas, montos y marcas de cuotas y de comisión, fechas entregadas, san activo y migrado,
  segunda llamada, un san normal sigue rechazando fechas pasadas, y que la migración no deja avisos, notificaciones
  ni filas en las colas de WhatsApp.
- Flutter: las pantallas nuevas (textos aprobados, sin desbordes en 360 de ancho con letra 1.3) y los dos caminos.
- Robot de aceptación nuevo R25 «Migrar un san» (Safari en pruebas): por Excel con fechas pasadas calculadas desde
  hoy y comisión, elige hasta dónde va, marca a una persona con 1 cuota, migra y comprueba «Ya cobró», «Pagado antes
  de MiSan», el atraso de esa persona, que nadie debe comisión de antes y la siguiente fecha normal. Los 26
  recorridos deben pasar antes de publicar en real.

## Queda al constructor

Nombres de columnas, de la función y de sus parámetros; cómo se calcula la lista de fechas en el paso a paso antes
de que existan en la base; el orden exacto dentro de la transacción; textos de errores en el estilo de los de hoy;
dónde exactamente va la marca «antes de MiSan» en cada pantalla; y cualquier detalle que las maquetas no fijan,
siguiendo el estilo de la app.
