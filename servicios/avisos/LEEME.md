# Servicio «avisos» (WhatsApp)

Entrega los avisos de MiSan por la **WhatsApp Cloud API oficial de Meta** (nada de librerías no oficiales). La base
decide qué se manda y lo deja en la cola `mensajes`; este servicio solo entrega y recibe el webhook.
Diseño: `docs/superpowers/specs/2026-12-14-avisos-whatsapp-design.md`.

## Qué hace
- `GET /wa/webhook` — saludo de Meta: devuelve `hub.challenge` solo si `hub.verify_token` coincide con `WA_VERIFY_TOKEN`.
- `POST /wa/webhook` — comprueba `X-Hub-Signature-256` (HMAC-SHA256 del cuerpo crudo con `WA_APP_SECRET`, en tiempo
  constante). Sin cabecera 401, firma mala 403, cuerpo > 256 KB 413, sin `Content-Length` 411; nada de eso se procesa.
  Con firma buena pasa a la base: texto entrante → `wa_recibir(p_wa, p_texto, p_mensaje_id, p_usuario)` (y manda la respuesta libre que la base devuelva),
  `user_id_update` → `wa_usuario_cambio(p_anterior, p_actual)`,
  estados `delivered`/`read`/`failed` → `wa_entrega` (solo el código de error de Meta), estados de plantilla →
  `wa_plantilla` (`es`) o `wa_plantilla_idioma` (`en`, `fr`), según `message_template_language` (solo `es`, `en`, `fr` exactos;
  `en_US` y demás se ignoran; sin el campo, `es`). Meta repite eventos hasta 7 días: el servicio recuerda los ya procesados y la base es idempotente.
  Cada evento del lote se procesa aislado: fallo transitorio de la base (conexión, función aún sin subir) → 503 al final
  (Meta reintenta; la base ignora repetidos); excepción de negocio de una función → se anota solo el código y se sigue (200).
  Plantillas: solo los cuatro nombres de MiSan llegan a la base. Freno por remitente: 5 `codigo_invalido` en una hora y
  sus mensajes de esa hora ya no se pasan a la base (en memoria, acotado a 10 000 números, sin teléfonos en disco ni registros).
  Recursos: máx. 64 conexiones, 12 POST a la vez (el siguiente recibe 503 sin leer el cuerpo), 5 s en total para leer el cuerpo,
  `Content-Length` solo dígitos ASCII (si no, 400). La respuesta libre se manda después de contestar a Meta.
- **Quién escribe (teléfono y/o BSUID).** Quien tiene nombre de usuario en WhatsApp llega sin `messages[].from`, solo con
  `from_user_id` (BSUID, `^[A-Z]{2}\.[A-Za-z0-9]{1,128}$`). La identidad es el teléfono (`from` solo dígitos) y/o el BSUID
  (`from_user_id`; un `from` con forma de BSUID se toma como BSUID). Basta con uno: `wa_recibir` recibe `p_wa = null` si no hay
  teléfono y `p_usuario = null` si no hay BSUID. Solo se descarta (`parte=from`) si no hay ninguno válido. Freno por remitente y
  memoria de repetidos usan el teléfono si hay; si no, el BSUID. Los estados (`statuses`) casan por el id del mensaje, no por `recipient_id`.
- **Cómo se envía.** Teléfono (dígitos) → `"to": "<dígitos>"`. BSUID → `"recipient": "<BSUID>"` y **sin** `"to"` (si van los dos, Meta usa `to`).
  Vale para la respuesta libre (texto) y para las plantillas. Si hay teléfono, se usa el teléfono. `destino` con otra forma → `destino_invalido`.
  El error `131062` (ese mensaje no admite BSUID) se anota como `meta_131062`, como cualquier otro código; el reintento lo decide la base.
- **`user_id_update`.** Hay que **suscribir ese campo del webhook en la app de Meta** (Webhooks → WhatsApp Business Account → `user_id_update`);
  mientras no se suscriba, el código queda listo y no recibe nada. Forma esperada (según la documentación de Meta):
  `value.user_id_update[].user_id.previous` / `.current`; solo si los dos tienen forma de BSUID se llama a `wa_usuario_cambio`.
  Fallo transitorio de la base → 503 (Meta reintenta); de negocio → se anota el código y se sigue.
- **Botón «compartir número».** Si `wa_recibir` devuelve `"boton_numero": true`, la respuesta sale como mensaje interactivo
  `request_contact_info` (mismo `to`/`recipient` que el texto). Si Meta lo rechaza (no 2xx: `meta_<código>` o `http_<estado>`) se reintenta UNA vez como
  texto simple y queda `boton_rechazado codigo=…`; un fallo de red no cuenta como rechazo. En simulado no sale nada.
- **Contacto compartido.** Entrante `type = "contacts"`: solo vale un contacto con `origin == "contact_request"` exacto (otro `origin` →
  `entrante_ignorado motivo=contacto_reenviado`; si ningún contacto trae `origin`, `contacto_sin_origen`). Número = `phones[0].wa_id` y, si no sirve, `phones[0].phone`; solo dígitos, 6 a 20 (si ninguno →
  `motivo=contacto_sin_numero`). Se llama a `wa_numero_compartido(p_wa, p_usuario, p_telefono, p_mensaje_id)` y su `responder` sale como texto.
  Mismos repetidos y mismo freno que los textos. Registro: `entrante id=h:… de=… via=… tipo=contacto accion=… responde=…` (sin el número).
- **Consumo.** En modo real y con `WA_WABA_ID`, tras el primer ciclo de entrega y luego cada 30 min (`CADA_CONSUMO_S = 1800`): `GET {waba}?fields=pricing_analytics…`
  (del día 1 del mes en hora RD, UTC−4, hasta ahora), `GET {phone_id}?fields=quality_rating,messaging_limit_tier` y `GET {waba}?fields=currency`;
  cada consulta con plazo de 8 s (`PLAZO_CONSUMO_S`); si falla la primera no se hacen las otras; suma por (día RD, tipo, categoría) y llama a `wa_consumo_guardar(p_dias, p_estado)`. Token solo en la cabecera `Authorization`.
  Registro: `consumo ok dias=N puntos=N` o `consumo fallo=<red|http_N|meta_N|forma_inesperada|base …>` (sin llaves ni ids); un fallo no tumba el servicio.
- `GET /wa/salud` — `{"ok", "modo", "base", "ultimo_ciclo"}`. Siempre 200 si el proceso vive; `base` dice si el último
  ciclo llegó a Postgres. No sale por internet (el frente solo expone `/wa/webhook`).
- Bucle cada 20 s: `wa_tomar_idioma(20)` → envía la plantilla (`language.code` = la columna `idioma`: `es`, `en` o `fr`; otro valor → `es`;
  parámetros con nombre) → `wa_resultado`. Con la base vieja (no existe `wa_tomar_idioma`, SQLSTATE 42883) usa `wa_tomar` y `es`,
  lo anota una vez y vuelve a probar la nueva en cada llamada: no hace falta reiniciar.
  Sigue tomando lotes hasta vaciar la cola. Reintentos y tope diario los decide la base. Si `wa_resultado` falla (1 s, 5 s, 20 s) el envío queda «sin anotar» en memoria: no se reenvía mientras el proceso viva y se vuelve a anotar en cada vuelta.
  Errores: `meta_<código>` (código de Meta), `http_<estado>`, `red`, `sin_id`, `destino_invalido`, `error_interno`.

- **Estado por idioma.** La consulta a Meta (`fields=name,status,language`, `limit=100`; hoy son 15 plantillas) y el webhook usan la
  misma regla. Si falta `wa_plantilla_idioma`, la consulta lo anota y sigue con las demás; en el webhook contesta 503 (Meta reintenta).

## Ajustes (variables de entorno)
| Variable | Notas |
|---|---|
| `WA_MODO` | `simulado` (por defecto) o `real`. En simulado **no sale ninguna petición hacia Meta**: marca `enviado` con id `simulado-<id>`. El webhook sí se atiende (QA lo firma con su secreto de prueba). |
| `WA_TOKEN`, `WA_PHONE_ID`, `WA_APP_SECRET`, `WA_VERIFY_TOKEN` | Obligatorias en modo real. Solo en el servidor. |
| `WA_WABA_ID` | Opcional, solo números. En modo real, con él el servicio consulta a Meta (`GET …/message_templates`) el estado de las plantillas al arrancar y cada 15 min (Meta solo manda el webhook cuando el estado cambia; sin él solo llega por webhook) y el consumo del mes cada 30 min. En simulado no se consulta. |
| `WA_API_VERSION` | Por defecto `v25.0`. |
| `AVISOS_DSN` | Conexión a Postgres con el rol `avisos_worker` (solo ejecuta `wa_*`). |
| `WA_API_BASE` | Solo para pruebas (Meta de mentira en 127.0.0.1); por defecto `https://graph.facebook.com`. |

## Registros
Solo ids, estados y códigos de error. Nunca teléfonos completos (`•••1234`), nunca un BSUID entero (`u:•••<hasta 4 últimos, nunca más de la cuarta parte>`), textos de mensajes, llaves ni la cadena de conexión.
Las líneas `entrante`, `respuesta`, `envio` y `usuario_cambio` usan esa máscara; `entrante` añade `via=<telefono|usuario|ambos>`.

Ningún `POST /wa/webhook` pasa sin dejar rastro (sin datos personales; todo lo que viene del cuerpo se sanea a `[a-z_]` y se acota):
- INFO por cada POST con firma y JSON válidos: `webhook recibido objeto=<object> cambios=<n> campos=<field ordenados, sin repetir> mensajes=<n> estados=<n> contactos=<n>` (`contactos` = elementos de `value.contacts`, sumados).
- INFO por cada mensaje entrante ignorado: `entrante_ignorado motivo=<otro_numero|tipo_<type>|forma_invalida|repetido|contacto_reenviado|contacto_sin_origen|contacto_sin_numero>`, con ` id=h:…` si
  trae id (nunca en `otro_numero`: ahí no sale ningún identificador, ni de número ni de cuenta).
- `forma_invalida` dice la parte y la forma, nunca valores: `entrante_ignorado motivo=forma_invalida parte=<from|id|cuerpo|tipo|mensaje> from=<ausente|telefono|bsuid|otro> largo_from=<n> from_user_id=<si|no> claves=<nombres de claves, saneados, máx. 15> id=h:…`.
  `parte` es la primera comprobación que falla (`from`, `id`, `cuerpo`; `tipo` si falta el `type`; `mensaje` si no es un objeto). Un mensaje con `from_user_id` válido (sin `from`) ya no cae aquí: se procesa por BSUID.
- Ids de mensajes de Meta (`wamid`, que lleva el teléfono dentro en base64): nunca en claro; se registran como `h:` + 10 primeros hex de
  SHA-256 (`corto()`). El mismo id da siempre el mismo resumen, así se casa un `envio … wamid=h:…` con su `estado id=h:…`. Los ids de la cola
  (`envio id=<id de mensajes>`) no cambian.
- WARNING por rechazos: `webhook rechazado motivo=<sin_longitud|longitud_invalida|cuerpo_grande|ocupado|json_invalido>` (más `sin_firma` y
  `firma_invalida`). Todos salen como mucho 1 por segundo; las demás se cuentan y la siguiente
  lleva ` omitidas=<n>`, así no se puede llenar el disco.

## Pruebas
`python3 -I servicios/avisos/pruebas/test_avisos.py` (y `test_consumo_contacto.py`, `test_sincronizar_plantillas.py`, `test_alta_plantillas.py`, `test_plantillas.py`, `test_idiomas.py`) — biblioteca estándar, un Meta de mentira local y un doble de la base; no tocan internet.

## En el servidor
Lo construye y enciende `infra/crear_entorno.sh` (perfil `avisos` del compose); ver `infra/LEEME.md`. Imagen: `python:3.13-slim` + `psycopg[binary]`.

## Plantillas de WhatsApp
`plantillas.json` es la fuente única de las 5 plantillas (recordatorio_pago, te_toca_cobrar, pago_confirmado, pago_avisado,
pago_avisado_org), cada una en `es`, `en` y `fr` (15 entradas, mismo nombre y mismos parámetros): texto, idioma, categoría UTILITY, parámetros con nombre y ejemplos inventados. Las pruebas comprueban que
los parámetros de cada cuerpo coinciden con las claves que la base pone en `datos` y con lo que el servicio manda a Meta.

`alta_plantillas.py` las da de alta en la cuenta de Meta (solo biblioteca estándar; no borra ni edita las existentes).
Dar de alta las de `en` y `fr` en Meta es un paso aparte, con el sí de Alexis:

    WA_TOKEN=… WA_WABA_ID=… python3 servicios/avisos/alta_plantillas.py           # ver (no crea nada)
    WA_TOKEN=… WA_WABA_ID=… python3 servicios/avisos/alta_plantillas.py --crear   # crea las que faltan

Trabaja por (nombre, idioma) e imprime nombre, idioma y estado; si Meta rechaza algo, su código y mensaje (nunca el token). Sale con 1 si algo falla.
