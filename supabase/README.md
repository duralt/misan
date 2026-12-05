# MiSan · base de datos (Supabase)

Todo lo de la base vive en esta carpeta: migraciones (`migrations/`), datos de prueba (`seed.sql`),
pruebas (`tests/`) y la configuración local (`config.toml`). La app Flutter todavía no la usa (eso es la fase B).

## Qué guarda cada tabla

| Tabla | Qué guarda |
|---|---|
| `personas` | Nombre, apellido, foto y si se deja encontrar. Una por cuenta de acceso. |
| `personas_privado` | Teléfono y correo. Solo los ve su dueña. |
| `cuentas_cobro` | Banco, tipo, número, titular y documento de quien cobra. Solo la ve su dueña; los demás la piden por función y llega tapada. |
| `sanes` | Los datos del san: modalidad, frecuencia, días, cuota, cupo, tope, clave de invitación y estado. |
| `miembros` | Quién está en cada san, con cuántos números, qué turno pidió (cualquiera, primeros, últimos) y en qué estado (invitado, activo, rechazó, salió). |
| `miembros_contacto` | Teléfono de cada miembro (opcional), para que la organizadora lo vea y para enganchar invitaciones. |
| `fechas`, `cobros` | Las fechas de entrega y quién cobra en cada una, con cuántos números y si cobra directo o por la organizadora. |
| `pagos` | Pagos de cuota y traspasos: quién, a quién, cuánto, estado y captura. |
| `sorteos` | Registro de cada sorteo o rifa, con la clave y el resultado, para poder comprobarlo. |
| `cambios_turno` | Pedidos de cambio de fecha entre dos miembros y su resolución. |
| `planes_plus` | Qué sanes tienen MiSan Plus (el Plus es por san). |
| `ajustes_avisos`, `ajustes_recordatorios` | Canales y tipos de aviso de cada persona, y recordatorios de cada san. |
| `notificaciones` | Avisos dentro de la app. |
| `mensajes` | Cola de WhatsApp, SMS y correo. Solo el servidor la toca. |
| `plantillas`, `plantilla_miembros` | Plantillas de san de cada organizadora. |
| `renovaciones`, `respuestas_renovacion` | La pregunta «¿seguimos?» al terminar un san y lo que contesta cada quien. |

Los montos son pesos enteros, las fechas son `date` y los momentos son `timestamptz`.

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
- Armar un san (formando): `invitar` (teléfono obligatorio, turno pedido opcional), `poner_telefono` (pone o cambia el teléfono de un miembro y lo enlaza si ya tiene cuenta),
  `pedir_turno` (anota si pide los primeros o los últimos turnos), `cambiar_fecha` (mueve una fecha sin salirse de sus vecinas y avisa si el san está activo),
  `armar_san` (guarda de una vez fechas, gente, números, turnos y cobros; solo si nadie más ha entrado; no activa el san).
- Vista `estado_cuotas`: cuánto debe, envió y tiene confirmado cada miembro en cada fecha.

El sorteo es verificable: se genera una semilla al azar (que se guarda en `sorteos.semilla`) y el orden sale de ordenar `sha256(semilla || ':' || miembro_id)`. Un san se sortea una sola vez y cada entrega de una rifa también.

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
