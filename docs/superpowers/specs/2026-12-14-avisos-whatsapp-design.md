# Avisos automáticos por WhatsApp (primera versión) — diseño

Estado: BORRADOR, pendiente del visto bueno de Alexis (textos y tres decisiones marcadas «DECIDE ALEXIS»).

## Para qué
Hoy MiSan deja el recordatorio listo y quien organiza lo manda a mano (enlace wa.me). El pedido: que MiSan
lo mande solo, por el WhatsApp oficial, para que quien organiza no tenga que perseguir a nadie y el grupo
confíe en que las cuentas se mueven. Además vuelve verdad la promesa «MiSan te lo recuerda por WhatsApp».

## Qué entra
Cuatro avisos, solo a personas con cuenta que vincularon su WhatsApp escribiendo ellas primero:
1. `recordatorio_pago` — la víspera de una fecha, a quien le toca pagar y no ha avisado su pago.
2. `te_toca_cobrar` — la víspera, a quien cobra en esa fecha.
3. `pago_confirmado` — a quien pagó, cuando quien organiza confirma.
4. `pago_avisado` — a quien organiza, cuando alguien avisa su pago.

## Qué no entra (ahora)
Mensajes de promoción, mensajes a grupos, respuestas automáticas de conversación, SMS, avisos a gente sin
cuenta (`miembros_contacto`), aviso del mismo día y de atraso (quedan los interruptores, apagados).

## Lo que haría de esto un fracaso
Usar librerías no oficiales; mandar a quien no lo pidió; números de teléfono en registros públicos;
una cuenta de Meta más alta de lo previsto; que un robot de pruebas escriba a una persona real.

## Límites
- Presupuesto: unos US$100 para seis meses. Plantilla de utilidad ≈ US$0.011 por mensaje entregado.
- Cuenta nueva de Meta: 250 personas distintas por día fuera de la ventana de 24 h.
- Fuera de esa ventana solo salen plantillas aprobadas (categoría utilidad, idioma `es`, sin promoción).
- Las llaves de Meta viven solo en el servidor (y como secretos de GitHub para instalarlas). Nunca en la app ni en el repo.
- Todo se prueba en QA; los robots nunca apuntan al entorno real.

## Caminos considerados
- **A. Servicio pequeño propio en el servidor («avisos») — ELEGIDO.** Un contenedor con dos tareas: recibir
  el webhook de Meta y vaciar la cola `mensajes`. La base decide qué se manda; el servicio solo entrega.
  Fácil de probar con un Meta de mentira y de apagar sin tocar la app.
- B. Todo dentro de Postgres con `pg_net`. Sin servicio nuevo, pero el webhook entraría por PostgREST y no
  se puede comprobar la firma de Meta sobre el cuerpo exacto. Descartado.
- C. Añadir el servicio de funciones de Supabase. Es una pieza más pesada para el mismo trabajo. Descartado por ahora.

## Cómo funciona

### 1. Vincular (la persona escribe primero)
- La app llama `wa_pedir_codigo()`: devuelve un código de 6 letras/números (vale 30 min) y el número público de MiSan.
- La app abre `https://wa.me/<número>?text=Quiero recibir los avisos de MiSan. Mi código es XXXXXX`.
- La persona lo envía. Meta llama al webhook; el servicio comprueba la firma y pasa teléfono y texto a
  `wa_recibir(telefono, texto)`, que: encuentra el código, guarda el teléfono en `personas_privado.telefono`,
  pone `telefono_validado_en`, añade `whatsapp` a `ajustes_avisos.canales` y anota la fecha del permiso.
- Respuesta libre (dentro de las 24 h): «Listo, {nombre}. Desde ahora MiSan te avisa por aquí. Para dejar de
  recibirlos escribe BAJA.»
- «BAJA» (o quitarlo en la app) saca `whatsapp` de sus canales y lo confirma con un mensaje.
- Del texto que llega no se guarda nada salvo que coincidió un código o fue BAJA.

### 2. Qué se pone en la cola
- Trabajo diario de `pg_cron` a las 13:00 UTC (9:00 a. m. RD) — DECIDE ALEXIS la hora: para cada san con avisos
  activos y cada fecha que cae mañana, encola `recordatorio_pago` (interruptor personal `dia_antes`) y
  `te_toca_cobrar`.
- Disparadores sobre `pagos`: al pasar a `enviado` → `pago_avisado` a quien organiza (`te_envian_cuota`);
  al pasar a `confirmado` → `pago_confirmado` a quien pagó (`confirman_pago`).
- Sin duplicados: clave única por plantilla + persona + san + fecha o pago.
- San con avisos activos: DECIDE ALEXIS — propuesta: gratis para todos los sanes mientras dure el piloto
  (un ajuste del servidor); después, solo con Plus (`planes_plus`).

### 3. Entrega (servicio «avisos»)
- Toma pendientes de `mensajes` con canal `whatsapp`, llama a la API de Meta con la plantilla y sus datos,
  y marca `enviado` (con el id de Meta) o `fallo` (con el código). Hasta 3 intentos.
- Tope diario configurable (`WA_TOPE_DIARIO`, propuesta 150): lo que pase del tope queda `omitido` con su motivo.
- Los estados que manda Meta (entregado, fallido) actualizan la fila.
- Dos modos: `simulado` (no llama a Meta; marca enviado como simulado) y `real`. QA arranca en simulado;
  el entorno real pasa a `real` cuando el número esté registrado y las plantillas aprobadas.

### 4. En la app
- En «Qué te avisamos», bloque WhatsApp: «Vincular mi WhatsApp» / «Vinculado al número que termina en 1234» / «Quitar».
- Casilla de permiso — DECIDE ALEXIS el texto: «Quiero recibir los avisos de mi san por WhatsApp. Puedo quitarlos cuando quiera.»
- Quien organiza ve cuántas personas del san lo tienen vinculado.
- Aviso de privacidad, una línea nueva (la aprueba Alexis): «Si vinculas tu WhatsApp, MiSan usa tu número
  solo para mandarte los avisos de tu san. Esos mensajes viajan por WhatsApp (Meta).»

### 5. En el servidor
- Servicio `avisos` en el compose, detrás del Caddy del frente en `/wa/webhook` del nombre de la API de cada entorno.
- Acceso a la base con un rol propio que solo puede ejecutar las funciones `wa_*`.
- Ajustes nuevos por entorno: `WA_MODO`, `WA_TOKEN`, `WA_PHONE_ID`, `WA_APP_SECRET`, `WA_VERIFY_TOKEN`,
  `WA_NUMERO_PUBLICO`, `WA_TOPE_DIARIO`.
- La comprobación de salud del servidor incluye el servicio.
- En los registros los teléfonos salen enmascarados.

## Plantillas (DECIDE ALEXIS los textos)
1. `recordatorio_pago`: «MiSan: mañana, {{fecha}}, toca pagar tu cuota de {{monto}} en el san {{san}}. Si ya pagaste, avísalo en la app.»
2. `te_toca_cobrar`: «MiSan: este {{fecha}} te toca cobrar {{monto}} en el san {{san}}. Entra a la app para ver cómo va.»
3. `pago_confirmado`: «MiSan: {{organiza}} confirmó tu pago de {{monto}} en el san {{san}}. Ya quedó anotado.»
4. `pago_avisado`: «MiSan: {{nombre}} avisó su pago de {{monto}} en el san {{san}}. Entra a verificarlo.»
5. `pago_avisado_org` (15 dic, decisión de Alexis: avisar también a quien organiza; solo quien recibe puede confirmar): «MiSan: {{nombre}} avisó su pago de {{monto}} a {{recibe}} en el san {{san}}. Quien cobra lo confirma.» Los textos viven en `servicios/avisos/plantillas.json` (fuente única) y se dan de alta con el flujo «WhatsApp · plantillas».

## Pruebas
- Base: pruebas de las reglas de encolado (quién recibe, interruptores, sin duplicados, san sin avisos).
- Servicio: firma del webhook, lectura de mensajes, tope diario, reintentos, contra un Meta de mentira.
- Recorrido nuevo de aceptación (QA, modo simulado): vincular con un mensaje firmado de prueba → avisar un pago →
  confirmarlo → comprobar que cada aviso quedó en la cola como enviado y que BAJA lo corta.
- Antes de pasar a real: una prueba con el número de prueba de Meta hacia el teléfono de Alexis.

## Lo que le toca a Alexis
SIM nueva; cuenta de negocio de Meta con su correo personal; poner él mismo contraseñas y códigos;
aprobar textos, hora, tope y si es gratis durante el piloto.

## Lo que queda a criterio de quien lo construye
Nombres internos, forma de los archivos del servicio, lenguaje del servicio (propuesta: Python con lo mínimo).
