# Auditoría de seguridad · 25 de diciembre de 2026

Base revisada: `main` en `3322a78`. Solo lectura del código. Para ver el estado **final** de la base se aplicaron las
82 migraciones en un Postgres 16 local y desechable (con `auth` y `storage` de mentira y datos inventados) y se
consultaron permisos, políticas y funciones ya resueltas. No se probó contra ningún servidor.

- **Confirmado**: se ve en el código o se reprodujo en esa base local.
- **Por verificar**: depende de algo que no está en el repositorio.

Los hallazgos altos no se detallan aquí porque el repositorio es público; el detalle se entregó aparte.

| Gravedad | Cantidad |
|---|---|
| Crítica | 0 |
| Alta | 4 (reservados) |
| Media | 5 |
| Baja | 9 |

## Altos

- Hallazgo reservado n.º 1
- Hallazgo reservado n.º 2
- Hallazgo reservado n.º 3
- Hallazgo reservado n.º 4

## Medios

### M1. Las funciones de administración viejas no piden segundo paso · confirmado (reproducido)
- **Dónde**: `supabase/migrations/20261207130000_administradores.sql:22` y `:46`; `20261207170000_admin_aparte.sql:36`, `:60`, `:78`, `:93`.
- **Cómo se explota**: con una sesión `aal1` de alguien de la tabla `administradores`, `reportes_para_revisar`,
  `opiniones_para_revisar` y `marcar_reporte` responden sin pedir el autenticador: se leen reportes y opiniones con nombre y se cierran reportes.
- **Arreglo**: retirar el permiso de `authenticated` a esas funciones si la app ya no las usa, o exigir `aal2` dentro de `soy_admin()`.

### M2. Un celular sin validar aparta el número e indica si ya está en uso · confirmado (reproducido)
- **Dónde**: `supabase/migrations/20261207092000_topes_diarios.sql:419` (`guardar_mi_telefono`).
- **Cómo se explota**: una cuenta guarda el celular de otra persona sin demostrar que es suyo, y la dueña recibe «Ese número ya está en
  otra cuenta» al ponerlo. El mismo mensaje dice si un número está registrado, aunque su dueña haya apagado `encontrable` (5 por día y cuenta).
- **Arreglo**: rechazar solo si el número está **validado** en otra cuenta, y usar un mensaje que no confirme que existe.

### M3. El correo que ve soporte lo puede escribir la propia persona · confirmado (reproducido)
- **Dónde**: permiso en `20261204120100_seguridad.sql:64`; lectura en `20261219010000_panel_pulido.sql:81` y `:111` (`coalesce(pp.correo, u.email)`).
- **Cómo se explota**: alguien cambia `personas_privado.correo` por el de otra persona; al buscar ese correo, el panel muestra la cuenta
  equivocada y soporte atiende a quien no es.
- **Arreglo**: quitar el `grant update (correo)` y que el panel lea siempre `auth.users.email`.

### M4. Acciones de terceros sin fijar por SHA junto a secretos o publicación · confirmado
- **Dónde**: `supabase/setup-cli@v1` en `subir-base.yml:49`, `subir-base-piloto.yml:47` y `servidor-subir-base.yml:49` (en los dos primeros la
  contraseña de la base está en el entorno de todo el trabajo); `subosito/flutter-action@v2` en `servidor-publicar-app.yml:91` y
  `android-apk.yml:106` (este con `contents: write`).
- **Cómo se explota**: si alguien mueve la etiqueta `v1` o `v2`, su código lee la contraseña o altera la app que se publica.
- **Arreglo**: fijar por SHA de 40 caracteres y pasar cada secreto solo al paso que lo usa.

### M5. Copias: una sola llave, en el mismo servidor, y nada fuera · confirmado (ya conocido)
- **Dónde**: `infra/crear_entorno.sh` (sección «Llaves de age»), `infra/copia.sh`.
- **Qué pasa**: si se pierde el servidor se pierden datos, copias y llave; quien entre al servidor puede abrir las copias. Además, el
  comentario inicial de `copia.sh` dice que la llave privada no vive en el servidor, y hoy no es cierto.
- **Arreglo**: añadir una llave pública cuya privada esté fuera, configurar el destino externo con una llave sin permiso de borrado y
  corregir el comentario.

## Bajos

- **B1. La sesión no caduca** · confirmado. `infra/stack/compose.yml` (servicio `auth`) no pone duración máxima ni por inactividad: un token
  de refresco robado sirve hasta cerrar sesión. Arreglo: caducidad por inactividad de 60 a 90 días.
- **B2. Se puede saber si un correo tiene cuenta** · por verificar. Pedir código sin crear cuenta (como hace `admin/admin.js:408`) debería
  contestar distinto si el correo no existe. Arreglo: aceptarlo por escrito o igualar la respuesta en el frente.
- **B3. App y portada con CSP mínima** · confirmado. `infra/frente/app.plantilla` y `portada.plantilla` solo llevan `frame-ancestors`; no hay
  `Permissions-Policy`. Arreglo: probar primero con `Content-Security-Policy-Report-Only` y negar cámara, micrófono y ubicación si no se usan.
- **B4. La API no pone `X-Content-Type-Options`** · confirmado. `infra/frente/api.plantilla` (bloque del sitio) solo pone HSTS; `/admin` sí la
  lleva. Arreglo: añadir `nosniff` al bloque del sitio.
- **B5. Topes generales que un grupo pequeño puede llenar** · confirmado. `encuesta_guardar` (`20261220030000_encuesta_precios.sql:11`) corta en
  3,000 filas al día para todos y 300 por visitante: con 10 direcciones la encuesta queda cerrada ese día. Arreglo: bajar el tope por visitante a unas 30.
- **B6. Nombres a partir de un identificador** · confirmado. `quien_corto`, `san_nombre` y `cuota_en`
  (`20261207150000_avisos_claros.sql:10`, `:22`, `:26`) contestan a cualquier sesión sin mirar si comparte san. Hace falta conocer un UUID, que no
  se adivina. Arreglo: retirar el permiso de `authenticated`; son ayudas internas.
- **B7. `capturas.yml` mete una entrada en `run:`** · confirmado. Línea 65, `${{ inputs.navegador }}`, con `contents: write`. Solo la lanza quien
  ya puede escribir en el repositorio. Arreglo: pasarla por `env:`.
- **B8. Registro público con textos de error de la base** · confirmado. `servidor-errores-base.yml` tapa correos, identificadores y números, pero no
  nombres; mensajes como «sigues en %» (`borrar_mi_cuenta`) traen nombres de sanes. Arreglo: en `piloto`, imprimir solo función, línea y cuenta.
- **B9. Respaldo automático de Android sin apagar** · confirmado. `android/app/src/main/AndroidManifest.xml` no define `allowBackup`, así que los
  datos locales de la app pueden entrar en el respaldo del teléfono. Arreglo: `android:allowBackup="false"`.

## Lo que está bien

- **RLS**: activa en todas las tablas de `public`; `anon` no tiene permiso sobre ninguna. La única vista usa `security_invoker`.
- **Funciones**: todas las `security definer` tienen `search_path` vacío. `anon` solo puede ejecutar seis, todas pensadas para eso.
- **Entre sanes**: en las RPC revisadas, las que cambian datos comprueban quién llama con `auth.uid()`; no se halló forma de leer o cambiar un san ajeno.
- **Invitaciones**: claves de unos 60 bits y códigos personales de 96 bits, al azar; no son adivinables. Aceptar exige tocar un botón.
- **Panel**: todas las `admin_*` llamables exigen permiso y `aal2`, salvo `admin_yo`, que solo dice el rol propio. `admin.js` no usa `innerHTML`.
- **Frente**: Studio, Kong, métricas y `/wa/salud` no salen a internet; el cuerpo está limitado y la dirección del visitante no se puede falsificar.
- **Avisos**: firma de Meta comprobada en tiempo constante antes de leer el JSON (sin secreto, rechaza todo); registros sin teléfonos ni textos.
- **Repositorio**: no se hallaron secretos, IP reales ni teléfonos reales en el árbol actual. No hay `pull_request_target`.

## Límites de esta revisión

- No se vieron los valores reales del `.env` del servidor ni la configuración del repositorio en GitHub (protección de ramas, quién puede lanzar flujos).
- La búsqueda de secretos fue por patrones y cubrió el árbol actual; en el historial solo se buscaron llaves de age y JWT.
- La lógica de dinero (cuadres, divisiones, salidas) se miró por permisos, no por exactitud de las cuentas.
