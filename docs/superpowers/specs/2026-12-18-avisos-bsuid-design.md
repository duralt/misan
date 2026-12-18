# Avisos de WhatsApp: personas sin teléfono visible (BSUID)

## Qué pasa hoy (comprobado en real, 17 dic 2026)

Quien tiene **nombre de usuario** en WhatsApp le escribe a MiSan y Meta manda el mensaje **sin teléfono**: no viene
`messages[].from`, solo `messages[].from_user_id` (el «BSUID», p. ej. `US.13491208655302741918`). El servicio exige un
teléfono y lo descarta (`entrante_ignorado motivo=forma_invalida parte=from from=ausente from_user_id=si`). Esa persona
no puede conectar sus avisos. Quien no tiene nombre de usuario sigue llegando con teléfono y funciona.

## Para qué

Que cualquiera pueda conectar su WhatsApp y recibir los avisos de su san, venga el mensaje con teléfono o solo con
BSUID. Sin perder ninguna de las protecciones de hoy.

## Hechos de Meta (documentación, leída el 17 dic 2026)

- En los entrantes vienen SIEMPRE `contacts[].user_id` y `messages[].from_user_id`; `wa_id`/`from` solo si el
  teléfono está disponible.
- Para enviar a quien solo tiene BSUID: `POST /<PHONE_ID>/messages` con `"recipient": "<BSUID>"` y **sin** `"to"`
  (si van los dos, gana `to`). Vale para texto y plantillas de utilidad. Error `131062` = ese mensaje no admite BSUID.
- Forma: dos letras de país, punto y hasta 128 alfanuméricos. Se guarda tal cual, sin normalizar.
- El BSUID cambia si la persona cambia de número; Meta avisa con el campo de webhook `user_id_update`
  (anterior → actual).
- **Sin confirmar** (se comprueba con la prueba real, no se da por hecho): qué traen los webhooks de estado para un
  envío a BSUID, y que la ventana de 24 h funciona igual.

## Decisiones

1. **La identidad de WhatsApp de una persona es el teléfono o el BSUID.** Si el mensaje trae teléfono, todo sigue
   como hoy y además se guarda el BSUID que venga con él (para reconocerla si mañana deja de venir el teléfono). Si
   solo trae BSUID, se conecta por BSUID.
2. **Conectar por BSUID NO valida el celular de la cuenta.** Hoy conectar por WhatsApp deja el celular validado
   porque Meta dice de qué número viene. Sin teléfono no hay esa prueba: el celular del perfil se queda como estaba.
3. **Mismos dos pasos**: código (30 min) → MiSan pregunta → «SÍ». La comprobación «el número que escribe es el
   validado de la cuenta» no se puede hacer sin teléfono; se mantiene todo lo demás (un WhatsApp conectado a una sola
   cuenta, frenos por remitente, topes, baja).
4. **Un BSUID pertenece a una sola cuenta** (único). Conectarlo a otra cuenta sigue las mismas reglas que hoy un
   teléfono ya validado en otra cuenta.
5. **Los avisos salen al BSUID** cuando la persona está conectada por BSUID; si hay teléfono, al teléfono, como hoy.
6. **La app** dice «Conectado a tu WhatsApp.» cuando no hay últimas cifras que mostrar.
7. **Cambio de BSUID** (`user_id_update`): se actualiza el vínculo. La suscripción a ese campo en la app de Meta la
   hace el dueño después; el código queda listo.

## Contrato entre la base y el servicio (fijo; los dos equipos trabajan a la vez)

- `public.wa_recibir(p_wa text, p_texto text, p_mensaje_id text, p_usuario text default null)`: mismo resultado que
  hoy. `p_wa` puede ser `null` o vacío cuando no hay teléfono; `p_usuario` es el BSUID o `null`. Al menos uno de los
  dos. Las llamadas de tres argumentos siguen funcionando igual (el servicio viejo no se rompe).
- `public.wa_tomar(...)`: misma firma. `destino` es el teléfono en dígitos (como hoy) **o** el BSUID.
- `public.wa_usuario_cambio(p_anterior text, p_actual text) returns void`: mueve el vínculo; no hace nada si nadie
  tiene `p_anterior`. Ejecutable por `avisos_worker`.
- `public.wa_estado()`: `termina_en` es `null` cuando la persona está conectada por BSUID.
- Orden de salida: primero la base (compatible con el servicio de hoy), después el servicio.

## Fuera de alcance

Mostrar el nombre de usuario de WhatsApp, BSUID «padre», y validar el celular por otra vía para quien conecta por
BSUID.

## Hecho cuando

- pgTAP: conectar, confirmar, dar de baja, tope y freno por BSUID; teléfono + BSUID juntos; un BSUID no entra en dos
  cuentas; conectar por BSUID no toca el celular; `wa_usuario_cambio`; las llamadas de tres argumentos siguen igual.
- Servicio: entrante solo con BSUID llega a la base; envío con `recipient` y sin `to`; texto libre de respuesta a
  BSUID; `user_id_update`; el registro no imprime ningún BSUID entero.
- R20 en pruebas cubre a una persona sin teléfono visible.
- En real: el dueño conecta su WhatsApp (tiene nombre de usuario) y recibe la pregunta y la confirmación.
