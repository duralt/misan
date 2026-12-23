# MiSan · base de datos (Supabase)

Todo lo de la base vive en esta carpeta: migraciones (`migrations/`), datos de prueba (`seed.sql`),
pruebas (`tests/`) y la configuración local (`config.toml`). La app Flutter todavía no la usa (eso es la fase B).

## Qué guarda cada tabla

| Tabla | Qué guarda |
|---|---|
| `personas` | Nombre, apellido, foto y si se deja encontrar. Una por cuenta de acceso. |
| `personas_privado` | Teléfono y correo. Solo los ve su dueña. |
| `cuentas_cobro` | Banco, tipo, número, titular y documento de quien cobra. Solo la ve su dueña. En los listados sale tapada (`cuenta_enmascarada`); completa solo la recibe, por `cuenta_para_pagar`, quien de verdad tiene que pagarle a esa persona en esa fecha. |
| `sanes` | Los datos del san: modalidad, frecuencia, días, cuota, cupo, tope, clave de invitación y estado. |
| `miembros` | Quién está en cada san, con cuántos números (en múltiplos de 0.5) y en qué estado (invitado, activo, rechazó, salió). |
| `miembros_contacto` | Teléfono de cada miembro (opcional), para que la organizadora lo vea y para enganchar invitaciones. |
| `fechas`, `cobros` | Las fechas de entrega y quién cobra en cada una, con cuántos números, si cobra directo o por quien organiza, y si pidió ese turno (`pedido`). |
| `borradores` | Sanes sin terminar de cada persona (el armado a medias en JSON). Solo por función; se avisan y se borran a los 30 días sin tocar. |
| `divisiones` | Pedidos de dividir un número entre quien participa y otra persona, con su estado. La ven quien divide, la persona invitada y quien organiza. |
| `movimientos_sorteo` | Quién se movió de fecha a mano después de un sorteo. |
| `pagos` | Pagos de cuota, traspasos y ganancia: quién, a quién, cuánto, estado y captura. |
| `sorteos` | Registro de cada sorteo o rifa, con la clave y el resultado, para poder comprobarlo. |
| `cambios_turno` | Pedidos de cambio de fecha entre dos miembros y su resolución. |
| `planes_plus` | Qué sanes tienen MiSan Plus (el Plus es por san). |
| `ajustes_avisos`, `ajustes_recordatorios` | Canales y tipos de aviso de cada persona, y recordatorios de cada san. |
| `notificaciones` | Avisos dentro de la app. |
| `mensajes` | Cola de WhatsApp, SMS y correo. Solo el servidor la toca. |
| `avisos_config` | Ajustes del servidor para los avisos por WhatsApp (número público, tope diario, fecha del piloto gratis, estado de cada plantilla). Solo se cambia con la llave de servicio o desde la base. |
| `wa_codigos`, `wa_entrantes` | Código de 30 minutos para vincular el WhatsApp (solo su huella) y ids de los mensajes entrantes ya atendidos (para no repetir). Sin permisos para la app. |
| `plantillas`, `plantilla_miembros` | Plantillas de san de cada organizadora. |
| `renovaciones`, `respuestas_renovacion` | La pregunta «¿seguimos?» al terminar un san y lo que contesta cada quien. |

Los números de cada persona pueden ser medios (`numeric(6,1)`, múltiplos de 0.5) solo en sanes con `sanes.medios`; los montos siguen siendo pesos enteros (si una cuenta no da entero, es un error, no se redondea), las fechas son `date` y los momentos son `timestamptz`.

## Quién ve qué

Todas las tablas tienen seguridad por filas (RLS) y la app no escribe directo: todo cambio pasa por una función.

- Cada quien ve y cambia lo suyo: su persona, su teléfono, su cuenta de cobro, sus ajustes y sus avisos.
- Los miembros de un san ven sus miembros, fechas, cobros, pagos, sorteos y cambios de turno.
- La organizadora además ve los teléfonos del san, el plan Plus, los recordatorios y las renovaciones.
- Las capturas de pago (bucket `capturas`, rutas `{persona_id}/…`) las ven quien las sube, quien recibe el pago y la organizadora del san. `enviar_pago` solo acepta capturas propias que existan.
- `mensajes` y `consultas_telefono` (contador de búsquedas de teléfonos, tope de 1,000 al día) no tienen permisos para la app.
- Sin sesión solo se puede llamar `ver_invitacion` (la página de invitación).

## Funciones (RPC)

Las llama la app con `supabase.rpc(...)`. Todas son `security definer` con `search_path` vacío y avisan los errores en español.

- Sanes: `crear_san`, `invitar`, `ver_invitacion`, `unirse_con_clave`, `responder_invitacion`, `asignar_numeros`,
  `guardar_reparto`, `sortear`, `rifar_entrega`, `activar_san`.
- Pagos: `cuenta_para_pagar`, `cuenta_enmascarada`, `enviar_pago`, `revisar_pago`, `registrar_traspaso`,
  `pedir_cambio`, `resolver_cambio`.
- Ajustes: `guardar_avisos`, `guardar_recordatorios` (WhatsApp y SMS piden Plus), `marcar_leidas`.
- Gente: `buscar_por_telefono` (máximo 500 números por vez).
- Renovación: `preparar_renovacion`, `responder_renovacion`.
- Armar un san (formando): `invitar(san, nombre, teléfono, números)` (teléfono obligatorio), `poner_telefono` (pone o cambia el teléfono de un miembro y lo enlaza si ya tiene cuenta),
  `cambiar_fecha` (mueve una fecha sin salirse de sus vecinas y avisa si el san está activo),
  `armar_san(san, fechas, gente)` (guarda de una vez fechas, gente, números y cobros con su `pedido`; no sortea ni toca `sorteos`; en un san por sorteo solo coloca a mano los turnos pedidos; rechaza los sanes que se rifan; solo si nadie más ha entrado; no activa el san).
- Medio número (cambiaron a `numeric`): `invitar`, `unirse_con_clave`, `asignar_numeros`, `responder_renovacion`, `armar_san`; `crear_san` acepta `medios` y `mis_numeros` en medios. `ver_invitacion` devuelve también `medios`.
- Sanes sin terminar: `guardar_borrador`, `mis_borradores`, `leer_borrador`, `borrar_borrador` (hasta 20 por persona, 200 KB cada uno). `limpiar_borradores` es del servidor: avisa a los 23 y 29 días sin tocar y borra a los 30; se programa con `pg_cron` a las 13:00 UTC si la extensión está disponible.
- Vista `estado_cuotas`: cuánto debe, envió y tiene confirmado cada miembro en cada fecha.

El sorteo lo hace el servidor entero (`sortear_reparto(san)`): genera la semilla con `gen_random_bytes` y reparte a quienes no tienen turno fijo (personas por `sha256(semilla:miembro)`, fechas candidatas por `sha256(semilla:miembro:fecha)`, vuelta atrás con tope de 200,000 pasos). Si no hay reparto no guarda nada y dice a quién no le caben los números. Se puede repetir antes de empezar; `sorteos` es de solo añadir.

## Probar sin Docker

No hace falta tener nada instalado: cada cambio en `supabase/` corre el workflow **Base de datos**, que levanta
Supabase local y ejecuta las pruebas de `tests/` con `supabase test db`.

Con Docker y la CLI de Supabase instalados también se puede en la computadora: `supabase start` y `supabase test db`.
El seed (`seed.sql`) crea seis personas (teléfonos `+18095550001` a `+18095550006`, clave `misan1234`) y dos sanes.

## Subirla al proyecto de Supabase

1. En el repositorio, Settings → Secrets and variables → Actions, crear `SUPABASE_ACCESS_TOKEN` y
   `SUPABASE_DB_PASSWORD`. El código del proyecto (`zvmtwchkghmzlstgussj`) va en el workflow: no es secreto.
2. Actions → **Subir base** → Run workflow. Por defecto solo muestra lo que se aplicaría; para aplicarlo,
   desmarcar «Solo mostrar».

Los secretos nunca van en el repositorio. El seed no se sube.

## Reglas del 5 de diciembre (migración `20261205180000_reglas_dic5.sql`)

- Una persona lleva ½ o números enteros (½, 1, 2, 3…), nunca 1½; el ½ solo en sanes con `medios`. Nadie lleva más números de los que se cobran en una fecha.
- Cada persona cobra en una sola fecha (índice único en `cobros.miembro_id`). `resolver_cambio` mueve de fecha el cobro de cada quien y solo cambia turnos entre quienes llevan los mismos números.
- Ganancia de quien organiza: `sanes.ganancia_pct` (0 a 10, apagada por defecto), `crear_san` la acepta (`ganancia_pct`), `cambiar_ganancia` solo antes de que entre alguien, `enviar_ganancia(fecha)` crea un pago tipo `ganancia` que confirma quien organiza con `revisar_pago` (quien cobra a través de quien organiza no lo crea). `estado_cuotas` suma `bruto`, `cuota_propia`, `ganancia` y `neto`; `ver_invitacion` devuelve `ganancia_pct` y `ganancia_por_numero`.
- Dividir mi número: `pedir_division`, `responder_division_persona`, `responder_division` (quien organiza), `cancelar_division`. Con el san sin empezar, al aceptar las dos partes entra la persona nueva con su parte y su cobro en la misma fecha; con el san andando queda `pendiente_cuadre` y no se toca nada.
- Sorteo comprobable: `sorteos` guarda clave, semilla, fecha, `entrada` (quiénes y con cuántos números) y `fuera` (quienes pidieron turno); no se edita ni se borra con el san andando. `ver_sorteo(san)` lo lee cualquier miembro, con los `movimientos` hechos a mano después.

## Arreglos de la revisión (migración `20261205200000_reglas_dic5_arreglos.sql`)

- **Teléfono validado:** `personas_privado.telefono_validado_en` (nulo = sin validar). Solo un teléfono validado enlaza invitaciones y divisiones, sale en `buscar_por_telefono` y cuenta en `ver_invitacion`/RLS. Queda validado si la cuenta lo confirmó (`auth.users.phone_confirmed_at`) o si el servidor llama `validar_telefono(persona, teléfono)` (solo `service_role`). Un teléfono validado no puede estar en dos personas; uno sin validar no estorba.
- **Sorteo del servidor (DB6):** `sortear_reparto(san)` (solo quien organiza), `repetir_sorteo(san)` (cualquier miembro: vuelve a calcular con la clave y la entrada guardadas, dice si salen los mismos cobros de ahora y a quién se movió a mano) y `ver_sorteo(san)` (clave del último sorteo, entrada, resultado, veces, rifas y movimientos). Ya no existen `pedir_semilla` ni `semillas_sorteo`. Rifa: cada miembro lleva exactamente los números de una entrega. Si cambia `auth.users.phone` se suelta `telefono_validado_en`; solo vuelve al confirmar ese número.
- **Sorteo sellado (DB7):** un sorteo por lista: `sortear_reparto` guarda una huella (sha256 de la entrada) y rechaza repetir con la misma lista («Este san ya se sorteó con esta lista.»); con la lista cambiada se vuelve a sortear y cada sorteo guarda qué cambió (`cambios`). `ver_sorteo` devuelve todos los sorteos (el más nuevo primero), el total y todos los `movimientos`. Desde el primer sorteo, y mientras el san no empiece, triggers anotan en `movimientos_sorteo` cada cambio de fecha, de números, de turno fijo, y quién entra o sale (`tipo`, quién y cuándo). `repetir_sorteo` da `estado`: `igual`, `movido` (misma lista, alguien cambió de fecha) o `lista_cambiada`. Tope de pasos agotado: «No se encontró un reparto a tiempo. Vuelve a intentarlo.», sin guardar nada ni crear fechas. `retirar_invitacion(san, miembro)` quita a quien no respondió (solo quien organiza, san sin empezar).
- **Cierres del sorteo (DB8):** un san por sorteo no se activa sin sorteo («Falta sortear el orden.») ni con la lista cambiada después del último sorteo; los movimientos a mano (`movido`) no lo impiden pero quedan a la vista. `guardar_reparto` en un san por sorteo solo coloca turnos fijos. El rastro de `movimientos_sorteo` sigue con el san andando (`cambio_aprobado` para `resolver_cambio`) y es de solo añadir también por trigger. `repetir_sorteo` da `sin_datos` para sorteos anteriores sin foto. `via` (cómo cobra cada quien) no forma parte del sorteo, a propósito.
- **Celulares del mundo (DB9):** todo teléfono se guarda como `+` y dígitos (E.164, 8 a 15), con restricción en las cuatro tablas que lo guardan. `normalizar_telefono` acepta E.164, `00…`, espacios/guiones/paréntesis, y por compatibilidad 10 dígitos 809/829/849 y 11 con 1 y área de Norteamérica; lo demás se rechaza con «Ese número necesita el código del país.» (no se adivina el país). `normalizar_telefono_cuenta` entiende lo que guarda Supabase en `auth.users.phone` (sin `+`). `enmascarar_telefono` deja el código del país y los dos últimos dígitos. Los turnos fijos guardan quién los puso en `cobros.pedido_por` (`persona` u `organiza`) y `entrada`/`ver_sorteo` lo devuelven.
- **Cierres de los celulares (DB10):** `pedido_por` solo lo pone el servidor: lo que entra por `armar_san` y `guardar_reparto` es siempre `organiza` (un `persona` idéntico se conserva; si cambia fecha o números pasa a `organiza`), y la etiqueta no entra en la huella del sorteo pero sí se anota si cambia. `+1` exige 10 cifras y el `+` va una vez y al principio. Riesgo conocido, por compatibilidad: un número extranjero escrito sin código que empiece por 809/829/849 con 10 cifras se tomaría como dominicano; por eso la app manda siempre el código del país. `sorteos.hecho_por` pasa a `on delete set null` y se guarda `hecho_por_nombre`.
- **Rifas:** un san que se rifa no admite medios ni dividir un número (la app debe ocultarlo).
- **Ganancia:** un solo pago de ganancia por fecha y persona; `lo_que_te_llega(fecha, miembro)` da bruto, cuota propia, ganancia y neto.
- **Dividir:** la parte de la persona nueva respeta el tope; una división `pendiente_cuadre` la puede cancelar quien la pidió o rechazar quien organiza.
- **Borradores:** se guardan sin validar las cantidades ni las fechas; la validación real es al armar. `leer_borrador` no las revisa.
- **Antes de subir a producción:** corre `verificar_antes_de_subir.sql` en la base real; si alguna fila no da 0, las migraciones de DB4 fallarían.

## Salidas, «La cubro yo», dividir andando y cuadre (migración `20261206130000_salidas_cuadre.sql`)

Todo pasa por funciones; la app no escribe estas tablas (RLS en `salidas` y `cubiertas`, solo lectura para quien es del san). Los montos son pesos enteros: si una cuenta no da entera, error «La cuenta no da pesos enteros.», nunca redondeo.

- **Salir antes de cobrar / sacar:** `pedir_salida(san, miembro = null)` (cada quien la suya; quien organiza saca a otra persona). Se niega con «Ya cobraste: no puedes salir. Sigues pagando tus cuotas.», «Págala antes de salir.» (cuota vencida sin pagar ni enviar), «Quien organiza no puede salir del san.» y, en un san que se rifa, «En un san que se rifa todavía no se puede salir a mitad.». `tomar_numero(salida, nombre, telefono)` (solo quien organiza): sin nombre ni teléfono es «Lo tomo yo»; con nombre y teléfono entra una persona nueva como invitada que responde con `responder_salida(salida, acepta)` (si rechaza, no queda rastro y se vuelve a buscar). Quien toma devuelve con `pagar_devolucion(salida, monto, captura)` (pago tipo `devolucion`; quien sale lo confirma con `revisar_pago`). `cuenta_de_salida(salida)` da `monto` (cuotas confirmadas de quien sale; lo cubierto, lo enviado y las devoluciones no cuentan), `devuelto` y `falta`. Se aplica sola, en la misma transacción de la confirmación, cuando no queda ninguna cuota suya por revisar y lo devuelto es igual a lo confirmado en ese momento: el cobro pasa entero a quien toma, quien salía queda `salio`, las cuotas ya pagadas pasan a quien toma (`pagos.heredado`, `heredado_de` guarda quién las pagó de verdad) y se anota en `movimientos_sorteo` como `salida`. `cancelar_salida` (quien la pidió u organiza) hasta que haya dinero devuelto confirmado.
- **«Lo tomo yo»:** única excepción a «una sola fecha»: quien organiza puede tomar el número de otra persona aunque ya cobre en otra fecha. `cobros.tomado_de` marca ese cobro (solo permitido para quien organiza, por trigger); el índice único por miembro es parcial (`tomado_de is null`). Sus números suben y debe una cuota por número en cada fecha. Si quien organiza ya cobra en esa misma fecha, los cobros se juntan.
- **«La cubro yo»:** `cubrir_cuota(fecha, miembro)` (solo quien organiza, fecha ya llegada, sin pagos enviados ni confirmados). Crea una `cubierta` y, si quien cobra no es quien organiza, un pago de cuota de quien organiza a quien cobra; si cobra quien organiza no hay pago y cuenta como recibida. Después quien debía no puede pagar directo («{Nombre} cubrió esa cuota: págale a {Nombre}.»); `devolver_cubierta(cubierta, captura)` y al confirmarse queda `saldada`. `estado_cuotas` suma `cubierto` y `debe_a_quien_cubrio` al final.
- **Dividir con el san andando:** `aplicar_division` deja la división `por_devolver`; la persona nueva debe (números repartidos ÷ números del cobro) × lo confirmado y paga con `pagar_devolucion_division(division, monto, captura)`, con `cuenta_de_division`. Con todo confirmado entra (hereda su parte de lo pagado). Sin nada pagado se aplica en el acto. Rechazar o cancelar antes de que haya dinero confirmado libera todo. El tope y las reglas de ½ siguen igual.
- **Cuadre:** `cuadre_san(san)` (quien organiza) y `mi_cuadre(san)` (cada quien, también si ya salió) dan por miembro `pagado`, `cobrado`, `debia_pagar`, `debia_cobrar` y `saldo = (cobrado − pagado) − (debia_cobrar − debia_pagar)` (positivo debe, negativo le deben). Solo fechas ya llegadas y pagos confirmados; cuenta cuotas, ganancia, devoluciones y pagos de quien cubre. La suma de los saldos del san siempre es 0. No trae teléfonos.
- **Cambios en pruebas anteriores:** una división con el san andando y nada pagado ahora se aplica en el acto (antes `pendiente_cuadre`); con cuotas pagadas queda `por_devolver`.
- **Cierres (DB10b):** quien toma un número sigue `invitado` hasta que la salida se aplica (cancelar no deja a nadie activo sin cobro; si no tiene pagos colgando su fila se borra, y si los tiene queda `rechazo`). No se sale con pagos enviados o confirmados a nombre de quien sale por su fecha («Ya te pagaron cuotas de tu fecha: no puedes salir.»), ni con una cubierta sin devolver; mientras la salida está abierta nadie le paga por su fecha, y al aplicar se comprueba otra vez. Pagar, revisar, devolver, aplicar y cancelar toman primero el bloqueo de las filas de `miembros` implicadas (en orden de id) y luego la salida o división. `cuadre_calculo` usa la cuenta de `estado_cuotas` (debe, y bruto menos cuota propia), sin repartos propios. `cubiertas` solo las ven quien debía, quien cubrió y quien cobra; `estado_cuotas.cubierto` lo cuenta para todos con una función definer. `enviar_pago` no pisa pagos de cubierta.

**Pendiente (borrar mi cuenta):** hoy no se puede borrar una cuenta con sanes o membresías (`sanes_organizadora_id_fkey`, `miembros_persona_id_fkey`) y no habrá borrado en cascada de dinero ajeno.
Será una función propia: se niega si la persona está en un san activo; si no, quita sus datos personales y deja el historial.

## Invitación personal (migración `20261206150000_invitacion_personal.sql`)

- **Código personal:** cada fila `miembros` en `invitado` tiene un código de 16 caracteres al azar en `miembros_invitacion` (tabla sin permisos para la app; la crea un trigger al invitar o armar, también para las filas ya existentes; se borra al dejar de ser `invitado` o al retirar la invitación; invitar de nuevo da uno nuevo). `invitaciones_del_san(san)` (solo quien organiza) lista nombre, números y código de las filas `invitado` para compartir el enlace `#/u/<código>`. `aceptar_invitacion(código)` engancha esa fila a quien llama y la deja `activo` (un solo uso; «Esa invitación no existe o ya se usó.», «Ya estás en este san.»); `rechazar_invitacion(código)` la deja `rechazo`. El enganche por teléfono validado sigue: el primero que ocurra gana.
- **`ver_invitacion(clave o código)`** (pública) devuelve además orden, días, primera fecha, números por fecha, tope, `entran_solos`, `para_nombre`, `numeros` y `personal`. `organizadora` ahora es nombre e inicial del apellido. Nunca teléfonos. No hay límite de intentos (el código tiene 96 bits).
- **`sanes.entran_solos`** (por defecto `false`, lo acepta `crear_san`): con `false`, `unirse_con_clave` no crea una fila nueva («Este san es por invitación: pídele tu enlace a quien organiza.»); quien ya tiene su fila invitada sigue pudiendo reclamarla con la clave.
- **Tope con medio:** `tope_por_persona` es `numeric(6,1)` (0.5 o entero ≥ 1) y 0.5 solo con `medios`.
- **Cierres de DB11:** las claves nuevas del san son de 12 caracteres (`XXXX-XXXX-XXXX`, 60 bits; las de 8 siguen valiendo); `aceptar_invitacion` y `rechazar_invitacion` bloquean primero el san y luego sus miembros (como `armar_san`), comprueban después de bloquear y devuelven «Ya estás en este san.» si salta la restricción única. Quien organiza ve el nombre de la cuenta que aceptó por `miembros.persona_id` y `personas`.

## Personas sin la app (migración `20261206170000_sin_la_app.sql`)

- **`miembros.sin_app`** (por defecto `false`): una persona que lleva quien organiza. No tiene `persona_id` ni código, nace `activo` y cuenta como aceptada para sortear y activar; el teléfono es opcional (E.164) y nunca la enlaza sola. Quien organiza no puede serlo (restricción `miembros_sin_app_check`). Nunca es actor: no llama a nada.
- **Alta:** `invitar(san, nombre, telefono, numeros = 1, p_sin_app = false)` (sin teléfono solo si `p_sin_app`) y `sin_app` por persona en el JSON de `armar_san`. `llevar_sin_app(miembro, si)` (solo quien organiza, san `formando`): de `invitado` a «sin app» borra el código; al volver queda `invitado` con código nuevo (se niega si ya tiene pagos).
- **Cobros:** el cobro de una persona sin la app es siempre `via = 'organizadora'` (un trigger lo fuerza). Dividir hacia una persona sin la app se niega: «Para dividir, esa persona necesita la app.»
- **`anotar_pago_por(fecha, miembro, captura = null) returns uuid`** (quien organiza, san `activo`): crea el pago de esa persona con `pagos.anotado_por = auth.uid()` (visible para los miembros). Queda `enviado` si quien cobra usa la app y cobra directo (lo confirma esa persona), y `confirmado` en el acto si el cobro es por quien organiza o quien cobra también va sin app. `revisar_pago`: si quien recibe va sin app, confirma o marca «no llegó» quien organiza (anota `revisado_por`).
- **Pasar a la app:** `invitar_a_la_app(miembro) returns text` (quien organiza; también con el san `activo`) da un código. `aceptar_invitacion` deja la fila de quien acepta con `sin_app = false` conservando turno y pagos. `rechazar_invitacion` solo borra el código.
- **`cambiar_entran_solos(san, si) returns void`** (solo quien organiza, san `formando`): cambia `sanes.entran_solos`.
- **Lectura:** `estado_cuotas`, `lo_que_te_llega`, `cuadre_san`, `ver_sorteo`, `ver_invitacion` e `invitaciones_del_san` las cuentan. `mis_borradores()` devuelve también `san_id` y `vincular_borrador(borrador, san)` lo fija. `sanes.entran_solos` ya lo leen los miembros.
- **Cierres de DB12:** nadie con la app pasa a «sin app» por la puerta de atrás. `llevar_sin_app(p, true)` se niega si la fila ya está enganchada a una cuenta («Esa persona ya tiene cuenta en MiSan: tiene que aceptar ella.») y nunca toca `persona_id`. `invitar(…, p_sin_app => true)` y `armar_san` con `sin_app` niegan un celular que ya es de una cuenta validada («Ese celular ya tiene cuenta en MiSan: invítala con la app.»); cada consulta cuenta en `consultas_telefono` (tope diario de 1000), aunque al negarse la transacción se deshace y esa consulta no queda guardada. Solo se detectan las cuentas encontrables (`persona_por_telefono`). Si alguien valida después un celular que tiene una fila `sin_app`, no se engancha sola: quien organiza recibe el aviso `sin_app_ya_tiene_app` («{Nombre} ya tiene la app: pásale su lugar.»).
- **Después del sorteo:** `llevar_sin_app` se permite y queda en `movimientos_sorteo` (tipo `sin_app`, `detalle.sin_app` true o false), visible en `ver_sorteo`; no cambia los turnos, así que `repetir_sorteo` sigue diciendo `igual`. `llevar_sin_app(p, false)` deja una `invitado` normal: el enganche por celular validado es el de siempre.
- **Al aceptar una fila `sin_app`:** con el san `formando`, sus cobros vuelven al `pago_via` del san; con el san `activo` siguen por quien organiza (no se cambia el camino del dinero a mitad).
- **`revisar_pago` por otra persona:** solo cuando quien recibe es `sin_app`, y solo entonces se pone `anotado_por`. Pasa también con una devolución de salida a una persona sin la app y con «Lo tomo yo» sobre ella (quien organiza paga y confirma, queda con `anotado_por`, visible para todo el san).

## Lecturas de pagos y salidas (migración `20261206190000_lecturas_pagos_salidas.sql`)

- **`mis_pagos_de_fecha(fecha) returns table(para_miembro_id, para_nombre, monto integer, estado text, via text, cubierta_por text)`** (quien es miembro activo): MI parte de la liquidación de la fecha, en pesos enteros y la misma para todos (se calcula con los datos fijos de la fecha, no con lo ya pagado). Es el algoritmo de la maqueta (`transferenciasDeEntrega` y `_transferencias` de `lib/libro.dart`): neto de cada persona activa = lo que cobra − su cuota (`estado_cuotas.bruto − cuota_propia`); pagan las de neto negativo y reciben las de neto positivo; las dos listas van ordenadas **por monto de mayor a menor, luego por nombre (por código de carácter) y, si aún empatan, por id del miembro** (la base no tiene el orden de la lista de la maqueta); en ese orden cada persona que paga cubre a la primera que recibe y aún no tiene completo, y pasa a la siguiente. Casi todo el mundo hace un solo pago y nadie paga centavos. Si quien recibe cobra por quien organiza, el pago va a quien organiza (varias partes juntas son una sola fila, `via = 'organizadora'`); si quien organiza fuera la que recibe y la que paga esa parte, esa parte no sale. La suma de `monto` es el `debe` de `estado_cuotas`. `enviar_pago` sigue aceptando cualquier monto que no pase de lo que falta: la liquidación es la guía. `estado` es `pendiente` si no hay pago, o el del pago (`enviado`, `confirmado`, `no_llego`, `rechazado`); `cubierta_por` es el nombre de quien cubrió esa cuota. Sin filas si no debe nada.
- **`ver_salidas(san) returns table(salida_id, estado, sale_miembro_id, sale_nombre, toma_miembro_id, toma_nombre, toma_es_organiza, monto, devuelto, falta, pedida_por_organiza, creada)`**: todos los miembros del san ven todas las salidas, con montos: dentro del san, los movimientos de dinero los ven sus miembros; fuera, nadie (así lo dicen ya las políticas de `salidas` y `pagos`). Quien tomaría un número y aún no es miembro ve solo las suyas. En una `aplicada` el monto es lo devuelto. `toma_nombre` sale aunque quien toma no tenga cuenta. Sin teléfonos. Quien no es del san: «No eres miembro de este san».
- **Proponer un número y la invitación normal:** la fila de quien tomaría un número sigue siendo `invitado` con su código, pero `aceptar_invitacion`, `responder_invitacion` y `rechazar_invitacion` equivalen a `responder_salida(…, true/false)` (aceptada: `por_devolver` y la fila sigue `invitado` hasta que se aplique; rechazada: la salida vuelve a `buscando` y la fila se descarta). Responder otra vez: «Ya respondiste esa invitación». `unirse_con_clave` no aplica: los sanes con salidas ya no están `formando`. `ver_invitacion` devuelve además `por_salida` y `sale_nombre` (pensado para «Te proponen tomar el número de {Nombre}»).
- **`lo_que_te_llega(fecha, miembro)`** conserva `bruto, cuota_propia, ganancia, neto` y suma al final `n smallint, fecha date, nombre text, via text, recibido integer, por_confirmar integer` (cuotas confirmadas y por confirmar que le llegaron a esa persona en esa fecha; nulos si el cobro es por quien organiza).
- **`revisar_pago(pago, estado, p_visto timestamptz default null)`** reemplaza a la de dos argumentos. Si `p_visto` no es nulo y no coincide con el `enviado` del pago (quien paga reenvió con otro comprobante), se niega: «Ese pago cambió: míralo otra vez.». `enviar_pago` marca el reenvío con la hora real (`clock_timestamp()`). Lo demás sigue igual, incluida la rama de personas sin la app.
- **`cuenta_para_pagar(fecha, miembro)`** (número completo de la cuenta, documento tapado) se estrechó: san `activo`, miembro de ese san, la otra persona cobra esa fecha y está `activa`, quien llama debe algo en la fecha y no lo ha pagado entero, nadie se lo cubrió, y ese pago no está confirmado. Antes bastaba con ser del san y que a la otra persona le tocara cobrar.
- **`cuenta_para_pagar`** además exige que esa persona esté en MI fila de `mis_pagos_de_fecha` («No te toca pagarle a esa persona en esa fecha»).
- **`cuenta_para_devolver(p_salida default null, p_cubierta default null, p_division default null)`** con la misma forma de salida que `cuenta_para_pagar`: exactamente uno de los tres; solo quien debe ESA devolución (quien toma el número, quien debía la cuota cubierta o quien entra por la división) y mientras falte algo; devuelve la cuenta de quien recibe, o nada (sin error) si no tiene cuenta guardada. Errores: «Pide una sola cosa…», «No te toca devolver eso», «Ya no falta devolver nada».
- **`revisar_pago` y `p_visto`:** se comparan truncados a milisegundos (`date_trunc('milliseconds', …)`), porque la app web solo guarda milisegundos.
- **`responder_invitacion`** exige que la fila ya sea de quien llama: una propuesta de tomar un número sin cuenta enlazada se acepta o rechaza solo con su código (`aceptar_invitacion` / `rechazar_invitacion`).

## Cambiar los lugares de un san (migración `20261206210000_cambiar_cupo.sql`)

- **`cambiar_cupo(p_san uuid, p_cupo numeric) returns void`**: solo quien organiza y solo con el san `formando`. Reglas: entero de 2 a 1000, múltiplo de los números por fecha (y, con medios, lo que paga cada número tiene que ser par), y no menos de los números ya ocupados (invitadas, activas y sin la app). Errores: «Solo quien organiza cambia cuántos lugares tiene el san.», «El san ya empezó: ya no se cambian los lugares.», «El san necesita al menos 2 lugares.», «Los lugares tienen que cuadrar con los números por fecha.», «Ya hay {n} números ocupados: no puede haber menos lugares.»
- **Qué deja de valer:** si había fechas, turnos o un sorteo, se quitan las fechas y sus cobros (con el san formando no hay pagos; también se pierden los turnos fijos pedidos), se anota un movimiento `cupo` en `movimientos_sorteo` y `sanes.cupo_cambiado`. El sorteo anterior queda guardado pero no vigente: `repetir_sorteo` dice `lista_cambiada` y `activar_san` pide sortear («Falta sortear: cambió el número de lugares después del último sorteo.»).
- **Cupo mínimo:** `crear_san` no admite cupo 1 (el esquema pide de 2 a 1000), así que no hay san de 1 lugar. `sortear_reparto` y `activar_san` ahora piden al menos 2 personas («El san necesita al menos 2 personas.»), porque una sola persona podía llevar todos los números.

## Aviso «se unió» y lectura de avisos (migración `20261206230000_aviso_se_unio.sql`)

- `unirse_con_clave` avisa a quien organiza (tipo `se_unio`, «{Nombre Apellido} se unió a {san}», datos `san_id` y `miembro_id`) cuando alguien queda activo, tanto con fila nueva como con la fila que ya tenía por teléfono (esa conserva su nombre). Quien organiza no se avisa a sí misma. Un intento fallido no deja aviso.
- **`mis_avisos(p_limite integer default 50) returns table(id, tipo, texto, datos, leida, creada)`**: los avisos propios, más nuevos primero, con límite de 1 a 200. `marcar_leidas()` sigue igual.

## Avisos por WhatsApp (migración `20261214190000_avisos_whatsapp.sql`)

La base decide qué se manda y lo deja en `mensajes` (canal `whatsapp`); el servicio «avisos» (rol `avisos_worker`) recibe el webhook de Meta y vacía la cola.
- App (authenticated): `wa_pedir_codigo`, `wa_estado`, `wa_quitar`.
- Servicio (`avisos_worker` y `service_role`): `wa_recibir`, `wa_tomar`, `wa_resultado`, `wa_entrega`, `wa_plantilla`. El rol nace sin acceso (`NOLOGIN`): la instalación del servidor le pone `LOGIN` y contraseña.
- Encolado: `encolar_avisos_vispera` (pg_cron `0 13 * * *` = 9:00 a. m. en RD) y el disparador `wa_pago_aviso` sobre `pagos`. Sin duplicados por la clave única `mensajes.clave`.
- Vincular es en dos pasos: el código deja una espera de 10 minutos y el mismo teléfono debe responder SÍ (NO la cancela). Bajas: BAJA, STOP, PARAR, ALTO, CANCELAR, SALIR, NO MAS.
- Tope diario `avisos_config.wa_tope_diario` (150) y por teléfono `wa_tope_destino` (6): lo que sobra queda `omitido` (`tope_diario` / `tope_destino`). Tres intentos por mensaje. Gratis hasta `wa_gratis_hasta`; después, solo sanes con Plus.
- Los teléfonos completos solo viven en `personas_privado` y `mensajes.destino`; en errores y registros salen como `•••1234`.

## Migrar un san que ya empezó (migración `20261218060000_migrar_san.sql`, 0.40.0)

- Columnas: `sanes.migracion` (nulo en un san normal · `pendiente` · `hecha`), `sanes.migrado_hasta` (solo en un san migrado) y `pagos.antes_de_misan` (por defecto `false`; si es `true`, el pago es una cuota o comisión `confirmado` y así se queda: no se puede rechazar).
- `crear_san` acepta `"migrar": true` → `migracion = 'pendiente'`. Exige `"orden": "a_mano"` («Un san que se migra lleva el orden a mano.»; sin `orden` también falla) y, a la medida, admite una primera fecha pasada. `armar_san` no exige primera fecha futura en un san `pendiente`; `cambiar_orden` no lo pasa a sorteo. Un san normal sigue igual.
- `activar_san` en un san `pendiente`: «Este san se empieza con «Migrar san».». Sus reglas viven en `activar_san_interno` (interna), que comparte con `migrar_san`.
- **`migrar_san(p_san uuid, p_hasta smallint, p_deben jsonb default '[]') returns jsonb`** (solo quien organiza; `p_deben = [{"miembro_id", "cuotas"}]`): en una transacción empieza el san (las reglas de «Empezar el san»), marca entregadas las fechas 1..`p_hasta` y escribe lo de antes confirmado, anotado y revisado por quien organiza y con `antes_de_misan`: las cuotas (cada quien su `debe` de cada fecha, repartido como `cuotas_por_pagar`, la misma liquidación de `enviar_pago`), menos las N fechas más recientes con `debe > 0` de quien se marcó con N (quedan como atrasos normales), y la comisión (`estado_cuotas.ganancia`) a quien organiza. Devuelve `{"hasta", "cuotas", "comisiones", "deben"}` (pagos de cuota y de comisión escritos y cuotas que quedaron debidas).
- Errores: «Solo quien organiza puede migrar el san», «Este san ya se migró.», «Este san no se creó para migrar.», «Esa entrega no es de este san.», «Tiene que quedar al menos una entrega por hacer.», «Esa fecha todavía no llega.», «Revisa quién quedó debiendo.», «Esa persona no está en este san», «{Nombre} no debía cuotas antes.», «{Nombre} solo puede deber 1 cuota.», «{Nombre} solo puede deber {n} cuotas.», más los de «Empezar el san».
- Lo de antes no avisa: el disparador `wa_pago_aviso` (`trg_wa_pago`) ignora las filas `antes_de_misan`, `migrar_san` no deja notificaciones ni filas en `mensajes`, y `heredar_cuotas` conserva la marca en la parte heredada.

## San por números (migración `20261222010000_san_por_numeros.sql`)

- **Columnas:** `sanes.pide_fecha` (`crear_san` la acepta; solo queda en `true` por números y con sorteo en la app) y `miembros.fecha_pref` (el `n` de la fecha preferida; nulo = le da igual).
- **¿Cuadra?:** `cabe` (vuelta atrás, tope 20000 pasos; si se pasa dice que sí) y `cabe_en_san`. `unirse_con_clave` rechaza una cantidad que deje el san sin cuadrar (salvo que ya no cuadrara sin quien entra).
- **Fecha preferida:** `fechas_para_pedir(clave o código)` (también sin sesión) y `decir_fecha(san, n)`. No es una promesa: `repartir_con_pedidos` acepta por sorteo a quienes caben y suelta pedidos si con ellos los demás no caben.
- **Sorteo en grupos:** en un san por números `sortear_reparto` usa `repartir_grupos` (grupos grandes primero, hasta 20 intentos de 10000 pasos) y marca `entrada.metodo = 2`; `repetir_sorteo` rehace cada sorteo con el método con que se hizo. `repartir` no cambió. La fecha preferida no entra en la huella: cambiarla no permite repetir el sorteo.
- **Después de la rifa:** un aviso `tu_fecha` por persona (su día y con quién puede cambiar) y `mi_sorteo(san)`.
- **Números que sobran:** `ofrecer_libres(san)` (quien organiza) y `tomar_mas(san, números)`.

## Editar el san y cambiar mis números (migración `20261223010000_editar_san.sql`, 0.43.0)

- **`cambiar_mis_numeros(p_san uuid, p_numeros numeric)`**: la cantidad FINAL de números de quien llama (también quien organiza), en un san por números que se está formando y sin ningún cobro (ni rifa hecha ni fecha puesta a mano). A quien organiza le llega `cambio_numeros` (`san_id`, `miembro_id`). La misma cantidad no hace nada.
- **`editar_san(p_san uuid, p jsonb) returns jsonb`** (solo quien organiza, en formación): `p` trae solo lo que cambia, con los nombres y formatos de `crear_san` (`nombre`, `cuota`, `frecuencia`, `dias`, `primer_pago`, `cupo`, `numeros_por_fecha`, `tope_por_persona`, `tope_personas`, `ganancia_pct`, `pago_via`, `pide_fecha`, y `moneda` desde la 0.44.0). Con algún cobro puesto solo admite `nombre`. Avisa con un solo `san_cambiado` (`san_id`) a cada otro miembro con cuenta y devuelve `{"avisados": N}`.
- Las reglas de los datos viven en `revisar_san` (interna), que comparten `crear_san` y `editar_san`.
- `solo_quedan` (interna) arma el mensaje de lo que queda en todas las funciones que lo dan: «Ya no quedan números», «Solo queda ½ número», «Solo queda 1 número», «Solo quedan 3 números» (migración `20261223020000_solo_queda.sql`). `n_numeros` (interna) da la cantidad con su sustantivo («½ número», «1 número», «3 números») para los avisos de `armar_san` y `validar_reparto`.
- `miembros.fecha_pref` sigue al día pedido: si ese día tiene otro `n` en el calendario nuevo, se actualiza; si ya no está, queda nulo.

## San en dólares (migración `20261223030000_moneda.sql`, 0.44.0)

- **`sanes.moneda`** (`DOP` | `USD`, por defecto `DOP`; igual en `plantillas`). Una moneda por san: nunca se convierte ni se suma una con otra. `crear_san` acepta la clave `moneda` (ausente = `DOP`) y `editar_san` también, con la misma regla que `cuota`; otra cosa: «Esa moneda no está disponible.».
- **`dinero(monto, moneda) returns text`** es el único sitio con el símbolo escrito (`RD$1,500`, `US$1,500`); sustituye a `rd`, que ya no existe. `san_moneda(san)` y `moneda_palabra(moneda)` («pesos», «dólares») son internas.
- Devuelven `moneda` (última columna o clave): `ver_invitacion`, `ver_division`, `mis_divisiones`, `divisiones_vista`, `admin_sanes` (cada fila) y `admin_san`. En `ver_invitacion` es nula cuando también lo es la cuota (un san que ya empezó).
- **Apps sin actualizar:** quien llama se identifica con la cabecera `x-misan-app` (`cliente_declarado()`). `antes_de_peticion()` corre antes de cada petición de la API (`pgrst.db_pre_request` del rol `authenticator`): sin esa cabecera, a quien participa en un san en dólares (lo organiza, está activo o invitado, o le ofrecen dividir un número) le responde «Actualiza MiSan: estás en un san en dólares y esta versión no los muestra bien.». Ante cualquier fallo deja pasar. `ver_invitacion`, `unirse_con_clave` y `ver_division` hacen lo suyo con quien todavía no es del san.
- Para apagarla de urgencia: `alter role authenticator reset pgrst.db_pre_request; notify pgrst, 'reload config';`.
