# Avisos automáticos por WhatsApp — plan de construcción

> **Para quien ejecuta:** cada tarea la hace un agente distinto en su carpeta; el cerebro revisa el diff y las
> pruebas antes de fusionar. Los pasos llevan casilla (`- [ ]`).

**Meta:** que MiSan entregue solo, por la WhatsApp Cloud API oficial, cuatro avisos a quien vinculó su WhatsApp.

**Arquitectura:** la base decide qué se manda y lo deja en la cola `mensajes`; un servicio pequeño propio
(«avisos») recibe el webhook de Meta y vacía la cola. La app solo vincula y muestra el estado.

**Piezas:** Postgres (migración + pg_cron), Python 3 (servicio), Caddy/compose (servidor), Flutter (app), robots Playwright.

**Diseño:** `docs/superpowers/specs/2026-12-14-avisos-whatsapp-design.md`

## Reglas para todas las tareas
- Solo la API oficial de Meta. Ninguna librería no oficial.
- Llaves de Meta: solo en el servidor y como secretos de GitHub. Nunca en el repo, la app ni los registros.
- Teléfonos enmascarados en cualquier registro (`•••1234`). El repo es público.
- Nombres de prueba inventados. Nada de `/home/claude/excel_alexis/`.
- Los robots y las pruebas nunca apuntan al entorno real; en QA el servicio corre en `WA_MODO=simulado`.
- Textos de las plantillas, tal cual (parámetros con nombre, idioma `es`, categoría utilidad):
  - `recordatorio_pago`: «MiSan: mañana, {{fecha}}, toca pagar tu cuota de {{monto}} en el san {{san}}. Si ya pagaste, avísalo en la app.»
  - `te_toca_cobrar`: «MiSan: este {{fecha}} te toca cobrar {{monto}} en el san {{san}}. Entra a la app para ver cómo va.»
  - `pago_confirmado`: «MiSan: {{organiza}} confirmó tu pago de {{monto}} en el san {{san}}. Ya quedó anotado.»
  - `pago_avisado`: «MiSan: {{nombre}} avisó su pago de {{monto}} en el san {{san}}. Entra a verificarlo.»
- Respuestas libres: al vincular «Listo, {nombre}. Desde ahora MiSan te avisa por aquí. Para dejar de recibirlos escribe BAJA.»;
  a BAJA «Listo. MiSan ya no te escribe por aquí. Puedes volver a activarlo en la app cuando quieras.»;
  código vencido o desconocido «Ese código no sirve o ya venció. Entra a MiSan y pide uno nuevo.»
- Decisiones tomadas: víspera a las 13:00 UTC (9:00 a. m. RD); gratis para todos los sanes hasta la fecha de
  `avisos_config.wa_gratis_hasta`; tope diario `avisos_config.wa_tope_diario` = 150; tres intentos por mensaje.
- Hechos de Meta comprobados el 14 dic 2026: se cobra cada plantilla entregada, también dentro de la ventana de
  24 h; 1,000 mensajes libres de servicio gratis al mes por número; el webhook se firma con HMAC-SHA256 del cuerpo
  con el secreto de la app (`X-Hub-Signature-256: sha256=…`) y Meta reintenta hasta 7 días, así que hay que
  deduplicar; token de usuario del sistema con `business_management`, `whatsapp_business_management` y
  `whatsapp_business_messaging`; el número se agrega, se verifica y además se REGISTRA con PIN de dos pasos.

## En qué fijarse al revisar (lo que el diseño implica y ninguna prueba obvia cubre)
1. El mismo webhook llega dos veces (reintento de Meta): no se vincula ni se responde dos veces.
2. Alguien manda un código que no es suyo o ya vencido: no se vincula nada y no se filtra a quién pertenecía.
3. Dos fechas de dos sanes caen mañana para la misma persona: recibe un aviso por san, no uno duplicado ni uno solo.
4. El servicio se cae a media entrega: el mensaje vuelve a salir una vez, no queda «tomado» para siempre.
5. Se llega al tope diario: lo que sobra queda `omitido` con su motivo y no se intenta al día siguiente como si fuera nuevo.

---

### Tarea 1 — Base (carpeta `supabase/`)
**Archivos:** crear `supabase/migrations/20261214160000_avisos_whatsapp.sql`; crear `supabase/tests/160_avisos_whatsapp.sql`.

**Produce (firmas exactas, esquema `public`):**
- Para la app (rol `authenticated`):
  - `wa_pedir_codigo() returns table(codigo text, numero text, vence timestamptz)` — código de 6 caracteres sin
    letras confusas, vale 30 min, uno vigente por persona; `numero` sale de `avisos_config.wa_numero_publico`
    (solo dígitos); si no hay número configurado, error `avisos_no_disponibles`.
  - `wa_estado() returns jsonb` → `{"disponible":bool,"vinculado":bool,"termina_en":"1234"|null,"desde":timestamptz|null}`.
  - `wa_quitar() returns void`.
- Para el servicio (rol nuevo `avisos_worker`, sin más permisos; también `service_role`):
  - `wa_recibir(p_wa text, p_texto text, p_mensaje_id text) returns jsonb` →
    `{"accion":"vinculado"|"baja"|"codigo_invalido"|"nada","responder":text|null}`; idempotente por `p_mensaje_id`.
  - `wa_tomar(p_max int default 20) returns table(id bigint, destino text, plantilla text, datos jsonb, intentos smallint)` —
    canal `whatsapp`, pendientes y no tomados en los últimos 5 min, `for update skip locked`; aplica el tope diario.
  - `wa_resultado(p_id bigint, p_ok boolean, p_wa_mensaje_id text, p_error text) returns void`.
  - `wa_entrega(p_wa_mensaje_id text, p_estado text, p_error text) returns void` (delivered, read, failed).
  - `wa_plantilla(p_nombre text, p_estado text) returns void`.
- Encolado: `encolar_avisos_vispera(p_hoy date default (now() at time zone 'America/Santo_Domingo')::date) returns int`
  programada con pg_cron `0 13 * * *` (mismo patrón tolerante que `limpiar-borradores`), y disparador sobre
  `pagos` para `pago_avisado` y `pago_confirmado`. `datos` lleva exactamente los parámetros de cada plantilla,
  ya formateados (fecha corta en español, monto como lo muestra la app). `destino` = teléfono en dígitos.
- Columnas nuevas mínimas: en `mensajes` una clave única de no-duplicado, `tomado_en`, id de Meta y entrega;
  en `personas_privado` fecha del permiso de WhatsApp; tabla `avisos_config(clave text primary key, valor text)`.

- [ ] Paso 1: escribir `160_avisos_whatsapp.sql` con, al menos: vincular con código bueno; código vencido; código
      ajeno; BAJA; webhook repetido; víspera con dos sanes; interruptor `dia_antes` apagado; san sin avisos activos;
      sin duplicados al correr dos veces; tope diario; reintento hasta `fallo`; disparadores de pago respetan
      `te_envian_cuota` y `confirman_pago`. Correrla y ver que falla.
- [ ] Paso 2: escribir la migración. Reusar las funciones que ya calculan cuánto paga y cuánto cobra cada quien.
- [ ] Paso 3: correr todas las pruebas de `supabase/tests` y `verificar_antes_de_subir.sql`.
- [ ] Paso 4: commit en rama `trabajo/avisos-base`. NO subir la base a ningún entorno.

### Tarea 2 — Servicio y servidor (carpetas `servicios/avisos/` e `infra/`)
**Archivos:** crear `servicios/avisos/avisos.py`, `servicios/avisos/Dockerfile`, `servicios/avisos/pruebas/test_avisos.py`,
`servicios/avisos/LEEME.md`; modificar `infra/stack/compose.yml`, la plantilla del frente de la API, `infra/crear_entorno.sh`
(ajustes `WA_*` y contraseña del rol `avisos_worker`) y `infra/salud.sh`.

**Consume:** las funciones `wa_*` de la tarea 1, con su firma exacta.

**Produce:** servicio HTTP en el puerto 8080: `GET /wa/webhook` (saludo de Meta), `POST /wa/webhook` (firma, deduplicado,
responde 200 de inmediato), `GET /wa/salud`. Bucle cada 20 s: `wa_tomar` → envío → `wa_resultado`. Ajustes:
`WA_MODO` (`simulado`|`real`), `WA_TOKEN`, `WA_PHONE_ID`, `WA_APP_SECRET`, `WA_VERIFY_TOKEN`, `WA_API_VERSION`, `AVISOS_DSN`.

- [ ] Paso 1: pruebas con `unittest` y un Meta de mentira local: firma buena y mala; saludo; mensaje de texto
      entrante llama `wa_recibir` y manda la respuesta; estados `delivered/failed` llaman `wa_entrega`; modo simulado
      no hace ninguna llamada externa; error 5xx de Meta → `wa_resultado(ok=false)`; teléfonos enmascarados en la salida.
- [ ] Paso 2: implementar con lo mínimo (biblioteca estándar + un cliente de Postgres).
- [ ] Paso 3: compose, ruta `/wa/*` en el frente de la API de cada entorno, ajustes por entorno, salud.
- [ ] Paso 4: commit en rama `trabajo/avisos-servicio`.

### Tarea 3 — App (carpetas `lib/`, `test/`)
**Consume:** `wa_pedir_codigo`, `wa_estado`, `wa_quitar`.
- [ ] En «Qué te avisamos»: bloque WhatsApp con sus tres estados, la casilla «Quiero recibir los avisos de mi san
      por WhatsApp. Puedo quitarlos cuando quiera.» y el botón que abre `https://wa.me/<numero>?text=Quiero recibir los avisos de MiSan. Mi código es <codigo>`.
- [ ] Al volver a la app, refresca `wa_estado` hasta ver «vinculado». Si `disponible` es falso, el bloque no sale.
- [ ] Línea nueva en el aviso de privacidad (texto del diseño). Quien organiza ve cuántas personas lo tienen vinculado.
- [ ] Pruebas de widget primero; versión 0.35.0; rama `trabajo/0.35.0-avisos-whatsapp`.

### Tarea 4 — Robots (carpeta `robots/`)
- [ ] Recorrido R20 en QA (modo simulado): pedir código en la app → simular el mensaje entrante llamando `wa_recibir`
      con la llave de servicio de QA → ver «vinculado» en la app → avisar un pago y confirmarlo → comprobar en
      `mensajes` que `pago_avisado` y `pago_confirmado` quedaron `enviado` → BAJA → el siguiente aviso no se encola.

### Tarea 5 — Flujos y puesta en marcha (cerebro)
- [ ] Fusionar `infra/ovh` en main (solo añade `infra/`).
- [ ] Flujo para instalar/actualizar el servicio en un entorno y flujo para dar de alta las cuatro plantillas y leer su estado.
- [ ] Subir la base a QA con el candado de commit; aceptación con R20; después, entorno real en modo `real`.

### Tarea 6 — Con Alexis (pasos que solo él puede hacer)
SIM nueva; cuenta de negocio de Meta con su correo personal; app de Meta; usuario del sistema y token; método de
pago en la cuenta de WhatsApp; agregar, verificar y registrar el número con PIN; pegar las llaves como secretos de GitHub.
