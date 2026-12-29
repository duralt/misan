# infra/ · Supabase autoalojado de MiSan (VPS de OVHcloud)

Todo lo necesario para levantar el mismo Supabase de MiSan en un VPS Ubuntu 24.04 LTS
(4 vCores, 8 GB, 75 GB NVMe). No hay secretos, IP reales ni correos en esta carpeta:
los secretos se generan **en el servidor** y viven solo en `/opt/misan/<entorno>/.env`.

Marcadores usados aquí: `<IP>` (la del VPS), `<API_HOST>` (por ejemplo `<IP-con-guiones>.sslip.io`),
`<usuario>` (el usuario de despliegue, por defecto `misan`).

## Qué es cada archivo

| Archivo | Para qué |
|---|---|
| `instalar.sh` | Prepara el servidor: paquetes, Docker + compose, usuario de despliegue, `ufw`, fail2ban, actualizaciones de seguridad, swap 2 GB, UTC, SSH solo con llave. Idempotente. |
| `crear_entorno.sh <entorno> <API_HOST> [--de-prueba] [--smtp-stdin] [--wa-stdin]` | Crea `/opt/misan/<entorno>/`, genera secretos, escribe `.env` (600) y levanta el stack. Si el `.env` ya existe no regenera nada. Con `--de-prueba` (solo al crear) pone la marca `ES_DE_PRUEBA`. Guarda `AGE_PUBLICA` e instala la copia diaria en el crontab. |
| `salud.sh <entorno>` | Comprueba contenedores (y el servicio de avisos, si lo lleva), auth, rest, storage, HTTPS público, disco, memoria y copias (incluida la última subida fuera del servidor), y cuenta (sin datos personales) lo que respondió el servicio de entrada en 24 h (`lib/leer_entrada.py`; solo avisa, nunca falla). Dice si el vigilante corre y tiene destinatario. Sale con 1 si algo falla. |
| `copia.sh <entorno>` | Copia nocturna cifrada con `age` (base + almacén), 7 locales, gancho opcional a `rclone` (al subir bien deja `subida_fuera.txt`). |
| `copias_fuera.sh poner\|probar\|estado\|quitar <entorno>` | Manda las copias a un bucket S3 (llaves por la entrada estándar). Ver «Copias fuera del servidor». |
| `copias_recoger.sh permitir\|estado\|quitar <entorno>` | Autoriza la llave PÚBLICA de un servidor de casa para que venga a buscar las copias (solo leerlas). Ver «Segunda copia: en casa». |
| `lib/servir_copias.sh` | Lo único que esa llave puede ejecutar: `lista` y `dame <nombre>`. |
| `tron/recoger_copias.sh` | Se copia al servidor de casa («Tron»): baja, comprueba y guarda las copias. |
| `vigilante.sh correr\|poner-correo\|estado\|probar <entorno>` | Vigilante cada 5 min dentro del servidor, con aviso por correo. Ver «Vigilante». Prueba: `bash infra/pruebas/probar_vigilante.sh`. |
| `visitas.py <entorno> [--hoy] [--seco]` | Resume el registro de accesos (visitas sin cookies ni terceros) y lo manda a la base. Ver «Visitas». Prueba: `bash infra/pruebas/probar_visitas.sh`. |
| `restaurar.sh <entorno> <copia> --llave <archivo>` | Restaura una copia en una base de prueba aparte y compara tablas y filas. |
| `llaves_para_ci.sh <entorno> [--app\|--base\|--pruebas]` | Imprime `CLAVE=valor`. `--app` (defecto): URL y anon. `--base`: solo la URL de Postgres (migraciones; vale en entorno real). `--pruebas`: las cuatro, **solo si existe la marca `ES_DE_PRUEBA`**. Único script que imprime secretos. |
| `borrar_entorno.sh <entorno> --si-borra-todo` | Borra un entorno **de prueba** (stack, volúmenes, carpeta, copias locales y tarea diaria). Se niega sin la marca. |
| `probar_restauracion.sh <entorno>` | Prueba no destructiva (vale en el real): copia temporal cifrada + restauración en base aparte + comparación de tablas y filas. |
| `copia_nocturna.sh <entorno>` | Lo que corre el crontab: `copia.sh` con `copia.log` acotado (rota a `copia.log.1` al pasar 1 MB). |
| `ensayo.sh <fase>` | Ensayo completo en un runner con Docker (sin dominio ni VPS): `levantar`, `comprobar`, `copia`, `apagar`. No llama a `instalar.sh`. |
| `desplegar_app.sh <entorno> <archivo.tar.gz>` | Publica una versión de la app web (`--volver` regresa a la anterior, `--estado` dice cuál está en línea). |
| `firma_android.sh --asegurar\|--rutas\|--estado` | La firma fija de la app de Android (una para todos los entornos): la crea la primera vez y nunca la toca después. Ver «Android: firma y publicación». |
| `publicar_apk.sh <entorno> <archivo.apk> <version> <compilacion> [<novedades.json> [<traducciones.json>]]` | Publica la APK en `https://<PORTADA_HOST>/android/` con su `ultima.json` y, si hay novedades, la página de «lo nuevo y lo arreglado» (`--estado` dice cuál está). Prueba local: `CADDY_BIN=/ruta/caddy bash infra/pruebas/probar_android.sh`. |
| `assetlinks.sh <entorno>` | Escribe `https://<APP_HOST>/.well-known/assetlinks.json` (Android App Links) con la huella pública de la firma. Lo corren `crear_entorno.sh` y `publicar_apk.sh`. Ver «Android: firma y publicación». |
| `lib/comun.sh` | Funciones comunes (lee y escribe el `.env` sin ejecutarlo). |
| `stack/compose.yml` | El compose del entorno (servicios, límites de memoria, volúmenes con nombre). |
| `frente/` | El Caddy ÚNICO de la máquina (80/443, `network_mode: host`): `compose.yml`, `Caddyfile` (solo importa `sitios/*.caddy`) y las plantillas `api`, `app` y `portada` con las que `crear_entorno.sh` escribe `sitios/<entorno>.caddy`. |
| `lib/leer_entrada.py` | Lector del registro de `auth` para `salud.sh`: cuentas por camino y clase de respuesta y errores saneados (sin correos, IP, números ni tokens). Prueba: `bash infra/pruebas/probar_lector_entrada.sh`. |
| `comprobar_puerta.sh <entorno>` | Lo corre `crear_entorno.sh` al final (y se puede correr a mano): comprueba que la clave del límite sea la dirección real del visitante (3 peticiones por Caddy con marca única, leídas en el registro de Kong) y que el límite por minuto de Kong funcione (límite+15 peticiones directas a `127.0.0.1` con `X-Misan-Ip: 198.51.100.77`; otra dirección sigue pasando). Dice FALLA claro si algo no está bien. |
| `lib/leer_puerta.py`, `lib/probar_limite.py` | Lectores/pruebas de la puerta: el primero lee el registro de Kong (solo cuentas, nunca direcciones) para `salud.sh` y para la prueba de clave; el segundo hace la prueba del límite. Pruebas locales: `bash infra/pruebas/probar_lector_puerta.sh`, `bash infra/pruebas/probar_limite_simulado.sh` y (con un binario de Caddy) `CADDY_BIN=/ruta/caddy bash infra/pruebas/probar_frente_caddy.sh`. |
| `lib/frente.sh` | Validar y recargar el frente sin corte, migrar el Caddy del diseño viejo, quitar los sitios de un entorno. |
| `desplegar_portada.sh` | Igual que `desplegar_app.sh`, para la portada. |
| `desplegar_admin.sh` | Igual, para el back office (admin). |
| `stack/kong/kong.yml`, `kong-entrypoint.sh` | Puerta de la API (recorte del oficial). |
| `stack/db/*.sql` | Arranque de Postgres (copias literales del oficial). |
| `stack/plantillas/*.html` | Correos del código de acceso (llevan `{{ .Token }}`), en el idioma del metadato `idioma` de la cuenta (es/en/fr; sin él, español). El asunto (`ASUNTO_CODIGO` del `.env`) lleva las mismas ramas; si tiene el valor viejo exacto, `crear_entorno.sh` lo cambia. Prueba: `ensayo.sh comprobar`. |
| `stack/ORIGEN.md` | Commit del Supabase oficial leído, imágenes fijadas y sumas de comprobación. |

## Orden de uso

1. **Llevar `infra/` al servidor** (por ejemplo `git clone` de la rama `infra/ovh`, o `scp -r infra`).
2. **Instalar** (una vez, como root o con sudo):
   `sudo LLAVE_SSH_PUBLICA='ssh-ed25519 AAAA… comentario' bash infra/instalar.sh`
   Si no se pasa `LLAVE_SSH_PUBLICA`, copia las llaves autorizadas de quien lo corre. Sin ninguna llave,
   **no cierra la contraseña de SSH** y sale con código 3. Después de correrlo, **abrir otra sesión SSH
   con la llave antes de cerrar la actual**.
3. **Crear el entorno** (como el usuario de despliegue):
   `bash infra/crear_entorno.sh piloto <IP-con-guiones>.sslip.io`
   La primera vez descarga las imágenes (varios minutos) y espera a que todo quede sano.
4. **Comprobar**: `bash infra/salud.sh piloto`
5. **Migraciones** (desde un flujo, por túnel SSH): `supabase db push --db-url "$SUPABASE_DB_URL"`
   con la URL que da `llaves_para_ci.sh <entorno> --base`.
6. **Copias**: la tarea diaria y la llave del servidor ya quedan puestas por `crear_entorno.sh` (`AGE_PUBLICA` añade la llave de afuera) o correr `bash infra/copia.sh piloto --para age1…` a mano. **Probar la restauración** con `restaurar.sh` antes de dar el piloto por bueno.

### Variables que espera `crear_entorno.sh`

Argumentos: `<entorno>` (minúsculas, números, guiones) y `<API_HOST>` (nombre de dominio; no acepta IP).
Opcionales (variables de entorno; si no vienen se usan los valores por defecto):

| Variable | Por defecto | Notas |
|---|---|---|
| `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS` | vacías (puerto 587) | Pueden venir vacías al principio. Con `--smtp-stdin` se leen de la entrada estándar como `CLAVE=valor` (no quedan en la lista de procesos). |
| `SMTP_SENDER` | vacía | Dirección «De:» (va a `GOTRUE_SMTP_ADMIN_EMAIL`). |
| `SMTP_SENDER_NAME` | `MiSan` | Nombre que ve quien recibe el código. |
| `WA_MODO` | `simulado` | `simulado` (no sale nada hacia Meta) o `real`. `real` exige `WA_TOKEN`, `WA_PHONE_ID`, `WA_APP_SECRET` y `WA_VERIFY_TOKEN`, y se rechaza en un entorno con marca `ES_DE_PRUEBA`. |
| `WA_PHONE_ID`, `WA_API_VERSION` | vacío, `v25.0` | Id del número de WhatsApp Business en Meta (solo números) y versión de la Graph API. |
| `WA_WABA_ID` | vacío | Id de la cuenta de WhatsApp Business en Meta (solo números, no es secreto, opcional). Con él el servicio le pregunta a Meta el estado de las plantillas al arrancar y cada 15 min; sin él solo llega por webhook. |
| `WA_TOKEN`, `WA_APP_SECRET`, `WA_VERIFY_TOKEN` | vacíos (el de verificación se genera) | Secretos de Meta. **Solo** con `--wa-stdin` (líneas `CLAVE=valor`, igual que `--smtp-stdin`). |
| `PUERTO_AVISOS` | `8090` | Puerto local (127.0.0.1) del servicio de avisos; el frente lo usa para `/wa/webhook`. |
| `SITE_URL` | `https://duralt.github.io/misan/` | Equivale a `site_url` de `config.toml`. |
| `ADDITIONAL_REDIRECT_URLS` | `https://duralt.github.io/misan/**` | Lista de redirecciones permitidas. |
| `CORS_ORIGINS` | `https://duralt.github.io` | Orígenes permitidos por Caddy, separados por comas, sin barra final. |
| `DISABLE_SIGNUP` | `false` | `config.toml` tiene `enable_signup = true`. |
| `LIMITE_IP_MINUTO` | `3000` (`12000` en el entorno `pruebas`) | Peticiones por minuto que Kong deja pasar a cada visitante en toda la API (mínimo 60). Ver «Qué protege cada capa». |
| `PUERTO_PG`, `PUERTO_KONG` | `5432`, `8000` | Puertos locales (127.0.0.1). |

Segunda corrida con el `.env` ya hecho: **no cambia ningún secreto**; solo aplica las variables que vengan
puestas (por ejemplo SMTP cuando llegue, o un `API_HOST` nuevo cuando se compre el dominio; al cambiar de
nombre las sesiones abiertas dejan de valer porque cambia el emisor del token).

Otras variables de los scripts: `USUARIO_DESPLIEGUE`, `LLAVE_SSH_PUBLICA`, `SWAP_GB`, `FORZAR` (`instalar.sh`);
`APP_HOST`, `APP_ALIAS`, `AGE_PUBLICA`, `RATE_LIMIT_VERIFY`, `RATE_LIMIT_OTP`, `RATE_LIMIT_TOKEN_REFRESH`, `LIMITE_CODIGO_HORA`, `LIMITE_SUBIDAS_5MIN`, `RATE_LIMIT_EMAIL_SENT`, `MAILER_OTP_EXP`, `OTP_LONGITUD` (`crear_entorno.sh`, ver «Límites de entrada»), `AGE_PUBLICA` (`copia.sh`), `COPIA_RCLONE_DESTINO`, `COPIA_SIN_RCLONE`, `PG_USUARIO_COPIA` (`copia.sh`); `SALUD_SIN_PUBLICO=1` (`salud.sh`).
`MISAN_RAIZ`, `MISAN_COPIAS` y `MISAN_SIN_DOCKER=1` (tampoco toca el crontab) son ganchos para pruebas en seco.

## La app y el dominio

La app web se sirve desde el mismo servidor con Caddy, en un nombre propio (p. ej. `misan.do`); la API queda en `api.misan.do`. GitHub Pages queda solo para maqueta/beta.

1. **DNS** (en el panel donde se compró el dominio): tres registros **A**, los tres a la IP del servidor: `misan.do`, `www.misan.do` y `api.misan.do`. **Nunca registros AAAA** (el servidor no está preparado para IPv6). Esperar a que resuelvan antes del paso 2 (Caddy pide el certificado al primer acceso y falla si el nombre aún no apunta al servidor).
2. **Instalar** con los dos nombres: `APP_HOST=misan.do APP_ALIAS=www.misan.do bash crear_entorno.sh <entorno> api.misan.do`. Esto también deja `SITE_URL=https://misan.do/`, `ADDITIONAL_REDIRECT_URLS=https://misan.do/**` y `CORS_ORIGINS=https://misan.do` (la API deja de aceptar el origen de la maqueta; para sumar orígenes, `CORS_ORIGINS=…` explícito se SUMA al de la app). Se puede repetir después para añadir o cambiar los nombres. En pruebas: `app.<ip-con-guiones>.sslip.io`.
3. **Publicar la app**: `bash desplegar_app.sh <entorno> build-web.tar.gz` (la app queda en `web/<entorno>/app`) (el contenido de `build/web` comprimido; trae `index.html`, `flutter_bootstrap.js` y `ahora.json` en la raíz). Valida el paquete (sin rutas absolutas, `..` ni enlaces; con tope de peso), lo deja en `app/versiones/<sha>-<fecha>/`, cambia el enlace `app/actual` de golpe y guarda las últimas 5. No reinicia nada. `--volver` regresa a la anterior (repetido, vuelve a la nueva). Hasta que haya una versión, `https://misan.do` responde 503 «MiSan se está preparando».

`www.misan.do` redirige con 308 a `misan.do` conservando la ruta. Caché: `no-cache` para `/`, `index.html`, `flutter_bootstrap.js`, `flutter_service_worker.js`, `ahora.json`, `manifest.json` y `version*.json`; un año e `immutable` para `main.*.dart.js`; una hora para lo demás. Cabeceras: `nosniff`, `Referrer-Policy`, HSTS de un año con `includeSubDomains` (app, API y portada) y `frame-ancestors 'none'` (sin una política de contenido más estricta: rompería CanvasKit de Flutter). `llaves_para_ci.sh --app` añade `MISAN_APP_URL`; `salud.sh` revisa `https://<APP_HOST>/ahora.json`.

Por comprobar (lo valida el ensayo): el `import sitios/*.caddy` con `caddy validate`.

## Dos entornos y la portada

Nombres finales: **real** (entorno piloto): app `app.misan.do`, API `api.misan.do`, portada `misan.do` con alias `www.misan.do`. **pruebas**: app `qa.misan.do`, API `api-qa.misan.do`.

- **DNS**: registros **A** a la IP del servidor para `misan.do`, `www`, `app`, `api`, `qa` y `api-qa` (`.misan.do`). **Nunca AAAA.**
- **Un solo frente** (`/opt/misan/frente`): un Caddy en 80/443 fuera de los entornos. Cada entorno escribe `frente/sitios/<entorno>.caddy` (API, app y portada) y usa sus propios puertos locales (`PUERTO_KONG` y `PUERTO_PG` salen solos: el primer libre desde 8000 y 5432). Crear, cambiar o borrar un entorno **valida todo y recarga** el frente sin corte (si Caddy rechaza algo, se deja como estaba); los demás no se enteran. Los nombres no pueden repetirse entre entornos. Como el frente usa la red del servidor ve la IP real de cada persona (también IPv6), así que los límites por persona dejan de compartir cubo.
- **Archivos publicados**: `/opt/misan/web/<entorno>/{app,portada}/` (versiones y enlace `actual`), fuera de la carpeta del entorno; es lo único que ve el frente (no ve ningún `.env`). Borrar un entorno de prueba solo quita sus sitios y su carpeta.
- **Crear**: `APP_HOST=app.misan.do PORTADA_HOST=misan.do PORTADA_ALIAS=www.misan.do bash crear_entorno.sh real api.misan.do`, y `APP_HOST=qa.misan.do bash crear_entorno.sh pruebas api-qa.misan.do --de-prueba`.
- **Portada** (opcional, `PORTADA_HOST`/`PORTADA_ALIAS`): `bash desplegar_portada.sh <entorno> portada.tar.gz` (solo hacen falta `index.html` y `ahora.json`; mismas validaciones, versiones y `--volver` que la app). HTML (también las carpetas, como `/en/` o `/encuesta/`) y `ahora.json` sin caché, nombres con huella (`algo.3fa9c2b1.css`) un año, lo demás una hora. **Mientras no haya portada publicada**, `misan.do` redirige con 302 a la app conservando ruta y parámetros. La portada no habla con la API (sin CORS), salvo el proxy de la encuesta (siguiente punto).
- **Pasar «pruebas» del diseño viejo al nuevo** (datos intactos): `APP_HOST=qa.misan.do bash crear_entorno.sh pruebas api-qa.misan.do` (después de `git pull`). Mueve `pruebas/app` a `web/pruebas/app`, cambia el servicio `caddy` por `plantillas`, retira el Caddy propio (copiando sus certificados al frente) y arranca el frente; corte de unos segundos, una sola vez. Cambiar `API_HOST`/`APP_HOST` es lo mismo: repetir con los nombres nuevos (las sesiones abiertas se pierden, se entra con código). Las URL viejas `*.sslip.io` dejan de servirse.
- **Estado**: `salud.sh <entorno>` mira solo ese entorno y el frente. Copias nocturnas, `ES_DE_PRUEBA`, `llaves_para_ci.sh` y las negativas del entorno real siguen siendo por entorno.

## Portada: 404 propio y archivos sueltos

- Todo 404 de la portada sirve la `404.html` publicada (en la raíz del paquete) con estado 404 y `Cache-Control: no-cache`; sin ese archivo, el 404 vacío de siempre. Los demás errores (413, 502) no cambian.
- `robots.txt`, `sitemap.xml`, `site.webmanifest`, `favicon.ico` y `apple-touch-icon.png` salen con su tipo si vienen en el paquete.

## Copias fuera del servidor

Las copias (ya cifradas con `age`) se suben a un bucket S3 de AWS. Lo pone `copias_fuera.sh`, **en el servidor y como el usuario de las copias** (`misan`):

| Orden | Qué hace |
|---|---|
| `copias_fuera.sh poner <entorno>` | Lee de la entrada estándar tres líneas (id de llave, llave secreta, `bucket región`), instala `rclone` con apt si falta, escribe el remoto `misan-s3` en `~/.config/rclone/rclone.conf` (600) y `<entorno>/rclone_destino.txt` (`misan-s3:<bucket>/copias`). Las llaves no van en argumentos ni se imprimen. |
| `copias_fuera.sh probar <entorno>` | Sube la copia local más nueva (si no hay ninguna, hace una completa), lista el destino y compara nombres y tamaños. Sale con 1 si no quedó fuera. |
| `copias_fuera.sh estado <entorno>` | Si hay destino, la última subida y cuántas copias hay fuera (sin llaves ni nombre del bucket). |
| `copias_fuera.sh quitar <entorno>` | Quita el destino; si ningún otro entorno lo usa, borra también la llave de rclone. No borra nada del bucket. |

Ejemplo, desde fuera y sin que las llaves pasen por argumentos (con los scripts ya instalados por «Servidor · instalar»):
`printf '%s\n%s\n%s %s\n' "$ID" "$SECRETA" "$BUCKET" "$REGION" | ssh servidor 'bash /opt/misan/infra/copias_fuera.sh poner piloto'`

- **Cada noche** `copia.sh` sube su copia con `rclone copy --checksum` (nunca borra) a `<bucket>/copias/<entorno>/<fecha>/`. `copia.sh <entorno> --solo-subir` sube la más nueva sin hacer otra. Al subir bien deja `subida_fuera.txt` y `salud.sh` dice `OK copias fuera del servidor: la última hace N h`; con más de 36 h, FALLA. Recién puesto el destino y sin ninguna subida, AVISO durante 36 h. Sin destino: AVISO, no falla. Si la subida falla, `copia.log` dice la causa en una línea `CAUSA:`.
- **La llave es una por servidor** (remoto `misan-s3`): los entornos la comparten; el último `poner` manda.
- **Llave de `age` de fuera (imprescindible).** Si el servidor se pierde, `age_servidor.key` se pierde con él: las copias de fuera solo se abren con la privada de `AGE_PUBLICA`, guardada fuera del servidor. `poner` y `probar` avisan si no la hay. Vale para las copias hechas **después** de añadirla.

### El bucket y la llave de AWS

El bucket se crea a mano (la llave no puede): «Block all public access» activado, ACL desactivadas (*Bucket owner enforced*, lo que trae por defecto), **versionado activado** (una llave que puede escribir puede sobrescribir; con versiones lo anterior se conserva) y una regla de ciclo de vida que caduque los objetos y las versiones anteriores a los días que se quieran guardar. Política del usuario IAM (sin borrar ni leer):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    { "Effect": "Allow", "Action": "s3:ListBucket", "Resource": "arn:aws:s3:::<BUCKET>" },
    { "Effect": "Allow", "Action": ["s3:PutObject", "s3:PutObjectAcl"], "Resource": "arn:aws:s3:::<BUCKET>/copias/*" }
  ]
}
```

`s3:PutObjectAcl` está porque el `rclone` de Ubuntu 24.04 (1.60) siempre manda una ACL al subir (`bucket-owner-full-control`, que no es pública). Para que la llave baste, el remoto lleva `no_check_bucket`, `no_head`, `no_head_object` y `upload_cutoff = 5Gi` (subida de una pieza: por partes, comparar lo ya subido pide leer). Un archivo de más de 5 GiB subiría por partes y volver a probar esa misma copia pediría `s3:GetObject`.

### Traer una copia de fuera para restaurar

**La llave del servidor NO puede leer objetos**, a propósito: quien entre al servidor no puede bajarse el historial de copias (que incluye datos ya borrados de la base). Para restaurar, el dueño de la cuenta usa **su propio acceso**:

1. En la consola de S3, `copias/<entorno>/<fecha>/`: bajar los cuatro archivos (`base.dump.age`, `almacen.tar.zst.age`, `manifiesto.txt`, `SHA256SUMS`) a una carpeta con el nombre de la fecha. Con la CLI de AWS: `aws s3 cp --recursive s3://<BUCKET>/copias/<entorno>/<fecha>/ ./<fecha>/`.
2. Llevar la carpeta al servidor (nuevo o el mismo): `scp -r <fecha> misan@<IP>:/tmp/`.
3. Poner la privada de `age` de fuera en `/dev/shm/llave.txt` (600), correr `bash infra/restaurar.sh <entorno> /tmp/<fecha> --llave /dev/shm/llave.txt` y borrarla.

Si se prefiere que el propio servidor las traiga, se añade `s3:GetObject` sobre `arn:aws:s3:::<BUCKET>/copias/*` (escribir + listar + leer, **sin borrar**), mejor solo mientras dura la restauración, y entonces:
`rclone copy "$(cat /opt/misan/<entorno>/rclone_destino.txt)/<entorno>/<fecha>/" /tmp/<fecha>/`

Pruebas con datos inventados (piden `rclone` y `age`): `bash infra/pruebas/probar_copias_fuera.sh` (remoto local y `pruebas/s3_de_mentira.py`, un S3 que solo deja escribir y listar); también corre en `ensayo.sh copia`.

## Segunda copia: en casa («Tron»)

El servidor de casa **viene a buscar** las copias una vez al día por SSH. El VPS nunca entra a la casa y no guarda ninguna llave de allí. Las copias ya van cifradas con `age`: casa solo las almacena.

### En el VPS (usuario `misan`, los scripts en `~/infra`)

```bash
printf '%s\n' "$LLAVE_PUBLICA_DE_CASA" | ssh servidor 'bash ~/infra/copias_recoger.sh permitir piloto'
ssh servidor 'bash ~/infra/copias_recoger.sh estado piloto'   # huella de la llave y última recogida
ssh servidor 'bash ~/infra/copias_recoger.sh quitar piloto'
```

- La llave entra en `authorized_keys` de `misan` con `restrict` (sin terminal ni reenvíos) y `command=` forzado a `/opt/misan/infra/lib/servir_copias.sh`: solo `lista` y `dame <nombre>`, y solo de ese entorno. No hay scp, rsync ni sftp. Las demás llaves no se tocan.
- Una sola línea `ssh-ed25519`, una llave por entorno (permitir otra reemplaza la anterior). Se rechaza una llave que ya esté autorizada para otra cosa: tiene que ser nueva, solo para esto.
- **Salud.** Cada `lista` o `dame` terminado deja la fecha en `<entorno>/recogida_fuera.txt`. `salud.sh` dice `OK copias en casa: última recogida hace N h`; AVISO si nunca se configuró o la llave es reciente y aún no ha venido; **FALLA** si hay llave y pasan más de 50 h sin recogida. Ojo: la marca también la deja una `lista` sola; si las bajadas fallan, se ve en casa (`estado` y `recoger.log`).
- **Qué puede hacer quien robe la llave de casa:** bajar las copias cifradas (sin la privada de `age` no se abren). No puede escribir, borrar ni abrir sesión.

### En casa, en orden

1. En el VPS, anotar la huella del servidor: `ssh servidor 'ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub'` (el `SHA256:…`).
2. Llevar `infra/tron/recoger_copias.sh` a la máquina de casa (tal cual).
3. `bash recoger_copias.sh preparar` → imprime la llave **pública** (la privada no sale de ahí).
4. Autorizarla en el VPS con `permitir` (arriba).
5. En `~/misan-copias/config` poner `SERVIDOR=misan@<IP-o-nombre>` (y `PUERTO` si no es 22). Esa dirección no va al repositorio.
6. `bash recoger_copias.sh preparar 'SHA256:…'` → comprueba y fija la huella; si no coincide, falla y no fija nada.
7. `bash recoger_copias.sh recoger` y luego `bash recoger_copias.sh estado`.
8. `bash recoger_copias.sh instalar-tarea` (si pide `sudo loginctl enable-linger …`, correrlo).

- **Retención** (`config`): borra las copias con más de `RETENER_DIAS=90` días, pero nunca ninguna de las `RETENER_MINIMO=14` más nuevas.
- **Nada se pisa:** un archivo que llega con otro tamaño o sha256 se descarta; si el servidor ofrece distinto algo que ya estaba, lo anterior queda como `<archivo>.anterior-<fecha>`.
- Registro: `~/misan-copias/recoger.log` (rota a `.1` al pasar 256 KB), sin la dirección del servidor.

### Cómo restaurar desde la copia de casa

Hace falta la **llave privada de `age` de fuera** (la de `AGE_PUBLICA`). La del servidor se pierde con él; sin la de fuera, estas copias no se abren. No se guarda en la máquina de casa.

1. En casa, elegir la copia (`bash recoger_copias.sh estado` dice la más nueva) y comprobarla: `cd ~/misan-copias/copias/<fecha> && sha256sum -c SHA256SUMS`.
2. Llevarla al servidor (nuevo o el mismo), desde casa y con tu acceso normal (la llave de recogida no sirve para subir): `scp -r ~/misan-copias/copias/<fecha> misan@<IP>:/tmp/`. Si la máquina de casa no tiene ese acceso, pasar primero la carpeta a un equipo que sí.
3. Si el servidor es nuevo: `instalar.sh` y `crear_entorno.sh` (ver «Orden de uso»).
4. Poner la privada de `age` en `/dev/shm/llave.txt` (600), correr `bash infra/restaurar.sh <entorno> /tmp/<fecha> --llave /dev/shm/llave.txt` y borrarla. Restaura en una base de prueba aparte y compara tablas y filas; no toca la base real.

Prueba con datos inventados: `bash infra/pruebas/probar_recoger.sh` (con `sshd` local si lo hay); también corre en `ensayo.sh copia`.

## Visitas (sin cookies ni terceros)

- **Registro.** El frente anota solo las cargas de página (GET de `/`, rutas en `/` o `.html` en la portada; `/` en la app) en `/opt/misan/registros/<entorno>/accesos.log` (JSON): hora, estado, sitio, ruta sin parámetros, `utm_source`, sitio que refiere (sin ruta), agente e IP. La API no se anota. Gira cada día (04:00 UTC) y nada dura más de 7 días (`roll_keep_for` y la poda de `visitas.py`). La carpeta es 750 (solo el usuario de despliegue).
- **Resumen.** Crontab `# misan-visitas:<entorno>`, 04:17 UTC (00:17 en Santo Domingo): `visitas.py <entorno>` cuenta AYER (con `--hoy`, también hoy; `--seco` solo imprime), solo respuestas 200, sin robots ni herramientas ni agentes con `misan`, y llama `anotar_visitas(p_filas)` con la llave de servicio por Kong en 127.0.0.1. `personas` sale de una huella con sal que no se guarda; la IP no sale del servidor. Si la función aún no existe, avisa y termina bien. Registro: `<entorno>/visitas.log` (una o dos líneas al día).
- **Pruebas propias:** un robot que imite un teléfono real se cuenta como persona en su entorno; para excluirlo, su agente debe llevar `misan`.
- **A un entorno que ya existe:** «Servidor · instalar». Recrea una vez el contenedor del frente (unos segundos de corte) para montar la carpeta de registros.

## Límites de entrada

Cuentan por la dirección real del visitante (`X-Misan-Ip`). Los de la tabla los aplica Kong (`pre-function` en `kong.yml`), en ventanas que empiezan con la primera petición; al pasarse responde 429 con la forma de GoTrue. Las llamadas locales sin esa cabecera (robots por túnel, salud) no cuentan.

| Variable del `.env` | Qué limita | Real | `pruebas` |
|---|---|---|---|
| `RATE_LIMIT_VERIFY` | verificar código, cada 5 min | 30 | 150 |
| `RATE_LIMIT_OTP` | pedir código o cualquier ruta que mande correo (también desde la encuesta), cada 5 min | 15 | 150 |
| `LIMITE_CODIGO_HORA` | lo mismo, por hora | 45 | 1000 |
| `LIMITE_SUBIDAS_5MIN` | subidas a `/storage/v1`, cada 5 min | 60 | 600 |
| `RATE_LIMIT_EMAIL_SENT` | correos por hora, **entre todos** | 300 | 120 |
| `MAILER_OTP_EXP` | vida del código (s) | 600 | 600 |

- **300 correos por hora**: una sola dirección llega como mucho a 45 (15 %). Cada correo gasta saldo del proveedor: si su plan es más corto, bajar `RATE_LIMIT_EMAIL_SENT`.
- Varias personas detrás de una misma dirección comparten el cupo: 15 códigos cada 5 min.
- **Entorno real** (sin `ES_DE_PRUEBA`): el frente solo deja pasar de `/auth/v1` lo que usan la app, el panel y la encuesta (`otp`, `verify`, `token` solo para refrescar, `logout`, `GET user`, `factors`, `health`, `settings`, llaves públicas); lo demás, 404 (`frente/auth_estricta.plantilla`). Si la app empieza a usar otra ruta, añadirla ahí. En un entorno de prueba pasa todo (los robots lo necesitan).
- **Entorno ya instalado**: «Servidor · instalar» cambia una sola vez los valores que venían por defecto (los puestos a mano se quedan), recrea `auth` y Kong (unos segundos sin API) y recarga el frente.
- **Cifras del código** (`OTP_LONGITUD=6`): para subirlas hay que cambiar antes la app (`lib/pantallas/real/entrar_real.dart`, `lib/pantallas/registro.dart`), el panel (`admin/admin.js`, `admin/admin.css`), la encuesta y los textos de la portada en los tres idiomas, y las pruebas; después, la variable.

## Vigilante (avisos en minutos)

La comprobación que lanza GitHub «cada 30 min» corre en la práctica cada varias horas. `vigilante.sh` corre **en el servidor cada 5 minutos**.

- **Se instala solo** con `crear_entorno.sh` («Servidor · instalar») en el entorno `piloto`; en otro, con `VIGILANTE=1 bash infra/crear_entorno.sh …`. Crontab `# misan-vigilante:<entorno>`, corre la copia fija de `/opt/misan/infra/`.
- **Qué mira** (menos de 20 s): la app (`/ahora.json`, si hay versión publicada) y la API (`/auth/v1/health`) responden 200 por su nombre público pasando por Caddy (`--resolve` a 127.0.0.1, sin depender del DNS); `db`, `auth`, `rest`, `storage`, `kong` y `plantillas` en marcha y sanos; `select 1` en la base; disco por debajo del 90 %; al menos 300 MB de memoria disponible; copia nocturna de 30 h como mucho. No sustituye a `salud.sh`.
- **Cuándo escribe**: al segundo fallo seguido (unos 10 min; un parpadeo no avisa), un recordatorio cada 6 h mientras siga mal y un «ya volvió» al recuperarse. El asunto dice qué falló. Si el correo no sale, lo reintenta en la pasada siguiente.
- **Correo**: el SMTP del `.env` del entorno (el de los códigos), con `lib/vigilante_correo.py` (biblioteca estándar). Destinatario en `<entorno>/alerta_correo.txt` (600); sin él solo guarda el estado. `salud.sh` lo avisa.
- **Archivos**: `<entorno>/vigilante_estado` (último resultado) y `<entorno>/vigilante.log` (solo cambios, envíos y causas de fallo al enviar).
- **Límite**: si se cae el servidor entero (o su salida de red o el proveedor de correo), no puede avisar. La comprobación desde GitHub sigue haciendo falta.

Órdenes (los scripts están en `~/infra` del usuario `misan`); la dirección entra por la entrada estándar, nunca como argumento:

```
printf '%s\n' "$ALERTA_CORREO" | ssh servidor 'bash ~/infra/vigilante.sh poner-correo piloto'
ssh servidor 'bash ~/infra/vigilante.sh estado piloto'
ssh servidor 'bash ~/infra/vigilante.sh probar piloto'
```

## Encuesta pública (proxy del mismo origen en la portada)

- **Qué es.** La encuesta estática vive en `https://<PORTADA_HOST>/encuesta/` (carpeta `encuesta/` de la portada; la sirve el `file_server` de siempre). No lleva llaves ni llama a la API por CORS: habla con `/encuesta/api/…`, un proxy del mismo origen en `frente/portada.plantilla` hacia el Kong del entorno (`PUERTO_KONG`).
- **Solo estas 4 rutas y solo `POST`**: `/encuesta/api/rest/v1/rpc/encuesta_guardar` y `…/encuesta_dejar_correo` → `/rest/v1/rpc/…`; `/encuesta/api/auth/v1/otp` y `…/verify` → `/auth/v1/…`. Cualquier otra ruta bajo `/encuesta/api` o cualquier otro método (también `OPTIONS`) da 404: no cae en el `file_server` ni llega a Kong (`/rest/v1/<tabla>`, `/auth/v1/token`, `/auth/v1/admin`… quedan fuera).
- **Qué pone Caddy**: `apikey` = la llave pública del entorno (siempre); `Authorization: Bearer <anon>` solo si la persona no mandó la suya (`encuesta_dejar_correo` llega con su token y se respeta); `X-Misan-Ip {remote_host}` (reemplaza cualquier valor del cliente, igual que `api.plantilla`). Quita `Cookie` de ida y `Set-Cookie` de vuelta, cuerpo máximo 8KB (8000 B; 413 si se pasa), `Cache-Control: no-store`, sin cabeceras CORS. La CSP de la portada (`frame-ancestors 'none'`) sigue.
- **La llave**: `lib/frente.sh` la lee de `ANON_KEY` del `.env` del entorno (la misma que `llaves_para_ci.sh --app` da a la app; es pública por diseño) y sustituye el marcador de la plantilla al generar `sitios/<entorno>.caddy` en el servidor. No se escribe en el repo ni se imprime. Un entorno **sin `PORTADA_HOST`** no genera este bloque y no cambia.
- **Aplicarlo a un entorno que ya existe**: «Servidor · instalar o poner al día» (`servidor-instalar.yml`) → `servidor_instalar.sh` → `crear_entorno.sh <entorno> <API_HOST>`. Regenera el sitio, valida todo el frente y lo **recarga sin corte** (`caddy reload`; no reinicia Caddy ni recrea contenedores ni toca secretos). Repetirlo con la rama que trae `infra/` en el campo `rama`.
- **Prueba local**: `CADDY_BIN=/ruta/caddy bash infra/pruebas/probar_frente_caddy.sh` (sección 4, con un Kong de mentira y una llave inventada).

## Android: firma y publicación

- **Qué es.** La app de Android (APK del piloto) se firma siempre con la **misma firma**, que se crea y vive **solo en el servidor** (nadie la ve; los flujos la copian con `scp` solo para firmar). Un almacén PKCS12 hecho con `openssl` (llave RSA 2048, certificado de 30 años, `CN=MiSan`, alias `misan`) y su contraseña aleatoria en un archivo aparte. Una sola para todos los entornos: el identificador de la app es el mismo.
- **Dónde vive.** `/opt/misan/firma/android/` → `misan.p12` y `misan.clave` (carpetas 700, archivos 600, solo el usuario de despliegue; fuera de `web/`, que es lo único que ve Caddy). `bash infra/firma_android.sh --asegurar` la crea si falta (y sale con `FIRMA lista sha256=<huella> creada=si|no`; la huella es pública), `--estado` la describe y `--rutas` imprime `ALMACEN=` y `CLAVE=`. Nunca regenera ni borra: si falta uno de los dos archivos o no abren juntos, da error y no toca nada.
- **Perderla obliga a los del piloto a desinstalar la app una vez.** Android no deja instalar encima una app firmada con otra firma, así que una firma nueva solo se instala tras desinstalar la vieja (se pierde lo que la app guarde en el teléfono). Por eso `firma_android.sh` jamás la recrea solo.
- **Cómo se copia.** **No entra en `copia.sh` ni en `restaurar.sh`**: esas copias pueden salir del servidor (`rclone`) y están cifradas para llaves de `age` pensadas para la base, no para esto. Una copia de la firma es una decisión aparte (guardar `misan.p12` y `misan.clave` fuera del servidor, cada uno en un sitio privado, o las dos juntas cifradas con `age`). Hoy la única copia es el propio servidor; si el servidor se pierde, la firma se pierde con él.
- **Publicar.** `bash infra/publicar_apk.sh <entorno> <archivo.apk> <version N.N.N> <compilacion> [<novedades.json>]`: valida (ZIP con `AndroidManifest.xml`, 1 byte a 150 MB, compilación no menor que la publicada), copia de forma atómica a `/opt/misan/web/<entorno>/android/MiSan-<version>-<compilacion>.apk` (644), escribe `ultima.json` y conserva las 2 APK más recientes. Exige `PORTADA_HOST` en el entorno. **Idiomas**: con novedades escribe tres páginas, `/android/` (español), `/android/en/` y `/android/fr/` (textos fijos en `lib/android_textos.json`). El 6.º argumento opcional, `{"en":{"<línea en español>":"…"},"fr":{…}}`, traduce las novedades; sin él, o sin esa línea, sale en español. `--pagina <novedades.json> [<traducciones.json>]` rehace las tres. Sin novedades: `ultima.json` = `{"version","compilacion","url","apk","peso_mb"}` con `url` = `apk` = el .apk, y no toca el `index.html` que haya.
- **Novedades (opcional).** El 5.º argumento es `{"version":"0.39.1","fecha":"2026-12-19","nuevo":["…"],"arreglado":["…"]}`: exactamente esas 4 claves, `version` igual a la que se publica, fecha real `AAAA-MM-DD`, cada lista de 0 a 6 textos de 1 a 120 caracteres (sin saltos de línea) y al menos 1 texto en total; si algo no cuadra falla y no publica nada. Con novedades escribe además `android/index.html` (la página «MiSan para Android», de `lib/android_pagina.html`: texto escapado, CSS propio, el diseño y las 2 letras de la portada (copias de `portada/fuentes/` en `infra/fuentes/`, con su licencia; si la portada cambia de letra hay que copiarlas, y cambiar sus nombres en la plantilla, `publicar_apk.sh`, `portada.plantilla` y las pruebas), sin JavaScript. La página NO se rehace sola al instalar infra nueva: corre «Android · rehacer la página» o publica la APK) y `ultima.json` = `{"version","compilacion","url","apk","peso_mb","fecha","notas","novedades":{"nuevo":[…],"arreglado":[…]}}` donde `url` = `notas` = `https://<PORTADA_HOST>/android/` (la página; las APK viejas abren `url` al tocar «Descargar») y `apk` = el .apk directo.
- **Cómo se sirve.** El Caddy del frente atiende `/android/*` en el nombre de la portada, **haya o no portada publicada**: solo `ultima.json` (`Cache-Control: no-store`, `application/json`), las páginas `/android/`, `/android/en/` y `/android/fr/` (`index.html` de cada carpeta, `Cache-Control: no-cache`, CSP sin scripts; 404 si aún no hay; `/android/en` y `/android/fr` redirigen con 308 a la barra) y `MiSan-N.N.N-N.apk` (`application/vnd.android.package-archive`, `Content-Disposition: attachment`, un año `immutable`); todo lo demás —también `/android` sin barra y `/android/index.html`— da 404 (sin listado, sin portada, sin 302). No toca `/auth`, `/rest`, `/storage`, `/admin` ni la app. Dentro del contenedor la carpeta es `/srv/web/<entorno>/android`.
- **Aplicarlo a un entorno que ya existe** (pruebas, piloto): correr «Servidor · instalar» (o `bash infra/crear_entorno.sh <entorno> <API_HOST>` en el servidor). Crea la carpeta `android`, regenera `sitios/<entorno>.caddy`, valida todo y recarga el frente sin corte; no recrea contenedores ni toca secretos. `salud.sh` informa `firma android: lista|no creada` y `apk: <version>+<compilacion>|sin publicar` (líneas INFO, no cuentan como aviso).

## Back office (admin)

- **Dónde queda**: `https://<API_HOST>/admin/` (el mismo nombre de la API; `/admin` sin barra redirige a `/admin/`). Archivos en `/opt/misan/web/<entorno>/admin/{versiones,actual}`, igual que app y portada. Sin versión publicada responde 404. El frente le pone una política de contenido estricta (solo `'self'`), `nosniff`, `Referrer-Policy: no-referrer` y HSTS; `index.html`, `config.json` y `ahora.json` van con `no-store`. No cambia `/auth/v1`, `/rest/v1`, `/storage/v1` ni el CORS.
- **Publicar**: `bash infra/desplegar_admin.sh <entorno> admin.tar.gz` (en la raíz del paquete: `index.html`, `admin.js`, `config.json`, `ahora.json`; mismas validaciones, 5 versiones y enlace atómico que la app). `--estado` dice cuál está en línea.
- **Volver atrás**: `bash infra/desplegar_admin.sh <entorno> --volver` (repetido, regresa a la nueva).
- **Registro en la base**: cada publicación (app, portada o admin) y cada `salud.sh` se anotan con `public.anotar_publicacion(pieza, version, sha)` y `public.anotar_salud(estado, detalle)`. Si la base no responde o esas funciones aún no existen (migración sin subir), solo sale un aviso: nunca falla el despliegue ni cambia la salida o el código de `salud.sh`.
- **Segundo paso (TOTP)**: el servicio `auth` lleva `GOTRUE_MFA_TOTP_ENROLL_ENABLED` y `GOTRUE_MFA_TOTP_VERIFY_ENABLED` en `true` (`stack/compose.yml`).
- **Aplicarlo a un entorno que ya existe** (regenera el frente con la ruta `/admin`, crea las carpetas y recrea `auth` con el MFA; no cambia secretos ni ajustes):
  `cd <repo> && git pull && bash infra/crear_entorno.sh <entorno> <API_HOST>`
  (por ejemplo `bash infra/crear_entorno.sh pruebas api-qa.misan.do`). Valida todo el frente y lo recarga sin corte (si Caddy rechaza algo, queda como estaba). Compose recrea solo los servicios cuya configuración cambió: `auth` se reinicia unos segundos (pueden fallar peticiones de código justo en ese momento). Para forzar solo `auth` después: `docker compose -p misan-<entorno> --project-directory /opt/misan/<entorno> up -d --force-recreate auth`.

## Marca de entorno de prueba y copias en el propio servidor

- **`ES_DE_PRUEBA`**: archivo en `/opt/misan/<entorno>/` (con la fecha). Solo lo crea `crear_entorno.sh ... --de-prueba` **al crear** el entorno; en corridas siguientes la bandera no la crea (un entorno real nunca se vuelve de prueba). Sin la marca: `llaves_para_ci.sh --pruebas` y `borrar_entorno.sh` se niegan, así que la llave service y el borrado no alcanzan a un entorno con gente real.
- **Copia diaria 07:30 UTC**: `crear_entorno.sh` deja en el crontab del usuario que lo corre una línea marcada `# misan-copia:<entorno>` (idempotente, sin root) que ejecuta `copia_nocturna.sh`. Los scripts se copian a `/opt/misan/infra/` para que la tarea no dependa de dónde se descargó el repo. Registro en `/opt/misan/<entorno>/copia.log` (máx. ≈ 2 MB). `instalar.sh` instala y activa `cron`.
- **Llave de las copias (la del servidor)**: `crear_entorno.sh` crea `/opt/misan/<entorno>/age_servidor.key` (600, del usuario de despliegue) y mete su pública en `age_publica.txt` (una llave pública por línea; cada copia se cifra para todas). Así las copias locales funcionan sin depender de la llave de ninguna persona. `AGE_PUBLICA=age1… bash infra/crear_entorno.sh <entorno> <API_HOST>` **añade** otra pública (sin duplicar): es la llave de afuera, para cuando haya copia fuera del servidor. `restaurar.sh` y `probar_restauracion.sh` usan la llave del servidor si no se pasa `--llave`.
  - **Por qué una llave en el propio servidor**: quien entra al servidor ya puede leer la base entera, así que cifrar las copias locales con una llave que está ahí no quita protección real; sirve para que la copia nocturna y su restauración funcionen siempre. La llave de afuera (la que NO vive en el servidor) es la que protege la copia que sale.
  - **Límite**: la llave del servidor **no sirve si se pierde el servidor** (se pierde con él). La única copia que sobrevive es la de fuera, cifrada también para la llave de afuera; sin copia fuera del servidor, perder el VPS es perder los datos (queda la copia diaria de OVH).
  - `salud.sh`: AVISO «copias sin configurar» solo en entornos viejos sin ninguna llave; FALLA si el archivo de llaves tiene más de 26 h y la copia local más nueva tiene más de 26 h (o no hay ninguna). `borrar_entorno.sh` borra también la llave del servidor.

## Qué protege cada capa (envíos en masa)

Una sola persona (o un programa) que mande muchas peticiones no debe poder tumbar la app. Cada capa frena lo suyo, de afuera hacia adentro:

| Capa | Qué frena | Dónde se configura |
|---|---|---|
| **Red** (el proveedor del VPS) | Los ataques de red grandes (DDoS por volumen). Ni Caddy ni Kong pueden con eso: se lo come la red del proveedor antes de llegar al servidor. | Fuera de este repositorio (panel del proveedor). `ufw` y `fail2ban` (instalar.sh) solo cierran puertos y SSH. |
| **Puerta: Caddy** | **Tamaño del cuerpo** (`request_body max_size`, `frente/api.plantilla`): `/rest/v1` y `/auth/v1` 256KB, `/storage/v1` 512KB, `/wa/webhook` 256KB; si se pasa, 413 sin llegar a Kong. | `frente/api.plantilla`. «KB» de Caddy son 1000 bytes. |
| **Kong** | **Ritmo por visitante**: `LIMITE_IP_MINUTO` peticiones por minuto a cada dirección real, en toda la API (`/auth`, `/rest`, `/storage`); si se pasa, 429 (sin cabeceras que digan el límite). | `stack/kong/kong.yml` (complemento global `rate-limiting`) y `LIMITE_IP_MINUTO` del `.env`. |
| **GoTrue** (auth) | **Códigos**: pedir y verificar el código de acceso por IP (`RATE_LIMIT_OTP`, `RATE_LIMIT_VERIFY`, `RATE_LIMIT_TOKEN_REFRESH`), correos por hora y espera entre códigos (ver «Límites de entrada»). | `.env`, `stack/kong/kong.yml` y `stack/compose.yml` |
| **Base de datos** | **Topes diarios por persona**: 20 reportes, 10 sanes, 60 personas nuevas y 5 cambios de celular al día, y reportes de 1000 letras como máximo (`supabase/migrations/20261207092000_topes_diarios.sql`, `…096000_reportes_terminos.sql`). Frena a quien SÍ tiene una cuenta válida. | Migraciones |

Lo que NO cubre: `/wa/webhook` (WhatsApp) va directo a `avisos` sin pasar por Kong, así que solo lo frena el tamaño; lo protege la firma de Meta (`X-Hub-Signature-256`). Y el DDoS de red grande es del proveedor.

### Los números y de dónde salen

- **256KB para `/rest/v1` y `/auth/v1`.** La llamada legítima más grande es `guardar_borrador`, que la base ya limita a 204800 bytes de datos (`supabase/migrations/20261205150000_medios_borradores.sql:879`). `armar_san` (el san con su lista de gente) pesa unos 25KB con 100 personas y unos 235KB en una estimación exagerada de 1000 personas con 3 cobros cada una. Los cuerpos de `/auth/v1` (correo y código) son de unos pocos cientos de bytes.
- **512KB para `/storage/v1`.** Los comprobantes son JPEG de hasta 300 KB (307200 bytes: `file_size_limit` del almacén en `supabase/migrations/20261204120300_almacen.sql:8` y `_maximoComprobante` en `lib/archivos/archivos_web.dart:179`, donde la app comprime hasta caber). 512KB deja ~65% de margen para el envoltorio de la subida. El tope de Storage de 50 MB (`FILE_SIZE_LIMIT`) queda como segunda barrera.
- **`LIMITE_IP_MINUTO` = 3000 por minuto** (50 por segundo de media) por dirección: una oficina de 27 personas detrás de la misma red abre la app a la vez y no se acerca. En `pruebas` es **12000** porque los robots de aceptación llegan todos desde una sola dirección de GitHub.

### Cómo funciona el límite de Kong (y qué puede sorprender)

- Es el complemento `rate-limiting` de Kong **3.9.5**, **global** (un solo cupo por visitante en toda la API; si estuviera en cada servicio, cada uno daría su propio cupo: el contador de Kong incluye el id del servicio/ruta). Campos usados, todos leídos en `kong/plugins/rate-limiting/schema.lua` del tag 3.9.5 (<https://github.com/Kong/kong/blob/3.9.5/kong/plugins/rate-limiting/schema.lua>; referencia: <https://developer.konghq.com/plugins/rate-limiting/reference/>): `minute`, `policy: local` (sin base de datos solo hay `local` o `redis`), `limit_by: header` + `header_name: X-Misan-Ip`, `fault_tolerant: true` y `hide_client_headers: true`. No hay límite por segundo a propósito.
- **La clave es `X-Misan-Ip`**, que Caddy pone con la dirección real del visitante (`header_up` la reemplaza: un cliente no puede falsificarla ni repartirse en mil «visitantes» para esquivar el límite). Si una petición llega a Kong **sin** la cabecera, Kong cuenta por la dirección de quien le habla (`kong.client.get_forwarded_ip()`, `handler.lua` del 3.9.5). Eso pasa con los servicios internos: **Studio** (`SUPABASE_URL: http://kong:8000`) cuenta por la dirección de su contenedor, el **panel por túnel SSH** por la dirección con que Docker lo presenta a Kong (normalmente la del puente), y los chequeos de `salud.sh` (3 peticiones) igual; cada uno tiene su propio cupo de `LIMITE_IP_MINUTO` y no comparte con los visitantes. El servicio `avisos` no pasa por Kong (habla directo con la base).
- El orden de Kong: `key-auth` y `acl` corren **antes** que `rate-limiting`. Un envío **sin** llave recibe 401 sin gastar cupo (Kong lo rechaza barato, sin tocar la base); el cupo se gasta con lo que trae una llave válida (la de la app es pública, así que cuenta) o no la pide (`/storage`, `/auth/v1/verify`).
- El contador `local` vive en la memoria de Kong y se reinicia si Kong se recrea; es por minuto natural del reloj.

### Cómo cambiar el límite

`LIMITE_IP_MINUTO=2000 bash infra/crear_entorno.sh <entorno> <API_HOST>` (mínimo 60). Escribe el valor en el `.env`, recrea Kong con el nuevo número (sin tocar secretos ni datos) y vuelve a correr la prueba de la puerta con ese límite. Para ver cómo va: `salud.sh` imprime «puerta: N peticiones frenadas por ritmo (429) en 24 h» y «puerta: pico de un mismo visitante en un minuto (24 h): N de LÍMITE» (solo números; AVISO si el pico llega al 80% del límite, señal de ataque o de límite corto). El tamaño de Caddy se cambia en `frente/api.plantilla` y se aplica con `crear_entorno.sh` (valida y recarga sin corte).

### La prueba de la puerta (`comprobar_puerta.sh`, al final de `crear_entorno.sh`)

1. **La clave es el visitante real.** Kong escribe en su registro de acceso (formato `misan`, `stack/compose.yml`) la cabecera `X-Misan-Ip` de cada petición; ese registro queda **solo dentro del servidor** (`docker compose logs kong`) y `salud.sh` solo saca cuentas de él. La prueba hace 3 peticiones por Caddy con una marca única: (a) por el nombre público, (b) forzando que Caddy vea llegar la petición desde `127.0.0.1`, (c) mandando una `X-Misan-Ip` falsa. Exige que la cabecera llegue con una dirección válida, que **no** sea la de Caddy/Docker (la que ve Kong como origen), que Caddy haya reemplazado la falsa y que (a) y (b) lleguen con direcciones distintas.
2. **El límite funciona.** Manda límite+15 peticiones directas a Kong (`127.0.0.1`) con `X-Misan-Ip: 198.51.100.77` (dirección de documentación) a `/api/mcp` (la contesta Kong con `request-termination`, sin tocar la base): las primeras pasan (403), desde la n.º límite+1 todas dan 429, y `198.51.100.78` sigue pasando. Si cruza el cambio de minuto o hay cupo gastado de otra corrida, se repite (hasta 3 veces). Esas peticiones quedan en el registro con direcciones de documentación y `salud.sh` no las cuenta. En `pruebas` son ~12000 peticiones (unos segundos, ~2,5 MB de registro de Kong por instalación).
3. Si falla algo, `crear_entorno.sh` termina con error **al final** (el entorno queda en marcha) y dice cuál. `MISAN_SIN_PRUEBA_PUERTA=1` la omite; `PUERTA_SIN_PUBLICO=1` omite solo la parte por HTTPS (la primera vez, mientras Caddy aún no tiene el certificado, esa parte da un AVISO en vez de fallar).

## Límites de GoTrue por persona

Caddy pone `X-Misan-Ip: <IP real del cliente>` en cada petición a la API (`header_up` **reemplaza** lo que mande el cliente) y Kong la deja pasar; GoTrue cuenta por esa cabecera (`GOTRUE_RATE_LIMIT_HEADER`). Sin eso, todos llegan con la IP de Kong y comparten un solo cubo. Los números están en «Límites de entrada»; en GoTrue el ritmo es límite/300 por segundo con **ráfaga fija de 30**, así que el tope exacto lo pone Kong. Si una petición llega **sin** la cabecera (directo a Kong en 127.0.0.1) GoTrue no la limita; los flujos de prueba entran así. Por comprobar en el servidor: que los clientes **IPv6** lleguen con su IP real (Docker puede mostrar la IP de su puente al publicar puertos por IPv6, y entonces todos esos clientes compartirían un cubo).
- **Ensayo de restauración en el servidor real**: `bash infra/probar_restauracion.sh piloto` (no toca las copias reales ni sube nada).

## Cómo se entra al panel (Studio)

El panel **no sale a internet** (Caddy solo reenvía `/auth/v1`, `/rest/v1` y `/storage/v1`; todo lo demás da 404).
Se entra por túnel SSH a Kong, que lo protege con usuario y contraseña:

```
ssh -L 8000:127.0.0.1:8000 <usuario>@<IP>        # y luego abrir http://localhost:8000
```

Usuario `admin`; la contraseña está en `/opt/misan/<entorno>/.env` (clave `DASHBOARD_PASSWORD`; léela en el
servidor, los scripts no la imprimen). Postgres, igual, por túnel: `ssh -L 5432:127.0.0.1:5432 <usuario>@<IP>`.

## Avisos de WhatsApp (servicio `avisos`)

Un contenedor propio (`servicios/avisos/`, Python + psycopg) que recibe el webhook de la WhatsApp Cloud API oficial de Meta y
vacía la cola `mensajes`. Detalles del servicio: `servicios/avisos/LEEME.md`.

- **Código en el servidor.** `crear_entorno.sh` busca el código en `servicios/avisos/` (repo completo, como en el ensayo) o en
  `avisos/` junto a `infra/`, lo copia a `<entorno>/avisos/` y lo construye (`docker compose build avisos`) **antes** de tocar
  nada en marcha. Si no lo encuentra, el entorno queda exactamente como estaba y se avisa (el perfil `avisos` no se enciende).
  El flujo «Servidor · instalar» sube hoy solo `infra/`: hace falta que también suba `servicios/avisos/` (a `avisos/` junto a `infra/`).
- **Perfil de compose.** El servicio está en el perfil `avisos`; `crear_entorno.sh` pone `COMPOSE_PROFILES=avisos` en el `.env`
  cuando hay código. En entornos sin él, `docker compose config` no lo ve y nada cambia.
- **Frente.** Solo `GET`/`POST /wa/webhook` del nombre de la API llega al servicio (cuerpo máx. 256 KB); `/wa/salud` no sale
  por internet. `/auth`, `/rest`, `/storage`, `/admin` y el CORS no cambian.
- **Contraseña del rol.** La migración de la base crea `avisos_worker` sin contraseña (el repo es público). `crear_entorno.sh`
  genera `AVISOS_DB_PASSWORD` en el `.env` y, cuando el rol ya existe, le pone `login` y esa contraseña (por la entrada estándar
  de `psql`). Orden en un entorno nuevo: instalar → subir la base → **instalar otra vez** (pone la contraseña). Mientras tanto
  `salud.sh` da un AVISO («no llega a la base»), no una falla, y el servicio sigue vivo reintentando cada ciclo.
- **Pasar a real.** Solo en el entorno real: `WA_MODO=real` + `WA_PHONE_ID` + los tres secretos por `--wa-stdin`. En el
  panel de Meta, el webhook es `https://<API_HOST>/wa/webhook` con el `WA_VERIFY_TOKEN` del `.env` (se lee en el servidor; no se imprime).
- **Salud.** `salud.sh` revisa el contenedor, `/wa/salud` (modo y si llega a la base) y, por internet, que `/wa/webhook`
  llegue al servicio (403 sin token) y que `/wa/salud` dé 404.
  En modo real también imprime cuántas plantillas tienen estado guardado en la base (`N de 5`, aprobadas `M`); con `WA_WABA_ID` y N=0 da un AVISO. Nunca hace fallar la salud.
- **Memoria.** +128 MB de tope (uso real: unas decenas de MB).

## Qué servicios se quedan y cuáles se quitan (evidencia en `lib/`)

Envoy es el gateway por defecto del oficial; plan B si Kong da problemas.

**Se quedan:** `db`, `auth`, `rest`, `storage`, `kong`, `meta` + `studio`, y `plantillas` (un Caddy mínimo que solo sirve los correos dentro de la red del entorno). El HTTPS lo hace el frente, uno por máquina.

| Servicio | Decisión | Evidencia |
|---|---|---|
| auth (GoTrue) | Se queda | `lib/servidor/servidor_supabase.dart:46` (`signInWithOtp`) y `:51` (`verifyOTP`, `OtpType.email`); código de 6 dígitos en `lib/pantallas/registro.dart:405`, vigencia 10 min `:233`, reenvío a los 45 s `:231`. |
| rest (PostgREST) | Se queda | Todo va por `rpc` y `from(...)`: `servidor_supabase.dart:66` (rpc), `:76`, `:95`, `:107` (from). |
| storage | Se queda, **sin imgproxy** | Solo `uploadBinary` (`servidor_supabase.dart:120`) y `createSignedUrl` (`:130`) sobre el bucket de comprobantes; buckets en `supabase/migrations/20261204120300_almacen.sql:4`. Ninguna transformación de imágenes ni `getPublicUrl` en `lib/`. |
| pg_cron | Viene en la imagen de Postgres | `supabase/migrations/20261205150000_medios_borradores.sql:978-979` (guardado con `exception when others`: si falla, la migración sigue). |
| **realtime** | Fuera | 0 coincidencias de `realtime`, `.channel(`, `.stream(` en `lib/`. El único archivo que importa `supabase_flutter` es `servidor_supabase.dart:6`. Se deja el `99-realtime.sql` oficial por si se activa después. |
| **functions** (edge) | Fuera | 0 coincidencias de `functions.invoke` ni `.functions` en `lib/`. |
| **imgproxy** | Fuera | Sin transformaciones (ver storage). En storage: `ENABLE_IMAGE_TRANSFORMATION=false`. |
| **analytics / vector** | Fuera | Studio con `ENABLED_FEATURES_LOGS_ALL=false`; no se usan los SQL `_supabase.sql` ni `logs.sql`. |
| **supavisor** | Fuera | La app no abre conexiones directas; las migraciones y los flujos van directo a Postgres por túnel. |
| graphql | Ruta fuera de Kong | `lib/` no lo usa. Se deja `graphql_public` en `PGRST_DB_SCHEMAS` porque `supabase/config.toml:7` lo tiene. |

## Memoria estimada (8 GB)

Límites de contenedor: db 2 GB, studio 1 GB, kong 512 MB, storage 512 MB, auth 256 MB, rest 256 MB, meta 256 MB,
plantillas 48 MB + avisos 128 MB + frente 192 MB (uno por máquina) = **≈ 5.0 GB de tope**. Uso esperado en reposo: **≈ 1.5 a 2.5 GB** (estimación, sin medir).
Queda margen para el sistema, la caché de disco y las copias, más 2 GB de swap con `vm.swappiness=10`.

## Equivalencias con `supabase/config.toml`

| `config.toml` | Servidor |
|---|---|
| `[api] schemas` (línea 7) | `PGRST_DB_SCHEMAS=public,graphql_public` |
| `[api] extra_search_path` (8) | `PGRST_DB_EXTRA_SEARCH_PATH=public,extensions` |
| `[api] max_rows` (9) | `PGRST_DB_MAX_ROWS=1000` |
| `[storage] file_size_limit` (22) | `FILE_SIZE_LIMIT=52428800` (50 MiB; los buckets limitan a 300 KB) |
| `[auth] site_url` (26) | `SITE_URL=https://duralt.github.io/misan/` (el del toml es solo local) |
| `[auth] jwt_expiry` (27) | `JWT_EXPIRY=3600` |
| `[auth] enable_signup` (28) | `DISABLE_SIGNUP=false` |
| (no está en el toml; valores por defecto del CLI) | código de 6 dígitos (por defecto de GoTrue), `MAILER_OTP_EXP=600`, SMS apagado, anónimos apagados |

Dos decisiones que **no** copian el valor local, para revisar:
- `ENABLE_EMAIL_AUTOCONFIRM=false`: con `true`, cualquiera podría crear una cuenta confirmada con el correo de otra
  persona (registro con contraseña) y quedarse con esa identidad. Con `false`, solo entra quien demuestra su correo con el código.
- `RATE_LIMIT_EMAIL_SENT=300` por hora y `SMTP_MAX_FREQUENCY=30s`: el valor por defecto de GoTrue frenaría a un grupo entrando a la vez, y la app permite reenviar a los 45 s. Ver «Límites de entrada».

## Lo que NO se pudo comprobar en seco (por comprobar en el servidor)

En esta máquina **no hay daemon de Docker** (solo el cliente), no hay Caddy ni se puede conectar a ningún servidor.
Sí se hizo: `bash -n` y `shellcheck` limpios en todos los scripts, `docker compose config` con un `.env` real generado
por `crear_entorno.sh` (modo en seco), verificación de las firmas y caducidad de las llaves, repetición de
`crear_entorno.sh` (el `.env` queda idéntico), y `copia.sh`/`restaurar.sh`/`salud.sh` contra un Docker simulado
(cifrado con `age` real, sumas, rotación de 7, llave equivocada, datos de menos). Queda por comprobar:

1. **Arranque real**: que todas las imágenes bajan y quedan `healthy` (`salud.sh`). Las etiquetas son las del oficial en ese commit, pero no se descargaron aquí.
2. **Caddy**: la sintaxis del `Caddyfile` (matcher `header_regexp`, `handle` anidados, sitio `http://:8081`, `header +Vary`) no se validó con `caddy validate`. Probar con `docker run --rm -v …/Caddyfile:/etc/caddy/Caddyfile caddy:2 caddy validate --config /etc/caddy/Caddyfile` (necesita las variables `API_HOST` y `CORS_ORIGINS_RE`). También: que el certificado se emite para `*.sslip.io` y que un preflight desde `https://duralt.github.io` devuelve `Access-Control-Allow-Origin`. Caddy está fijado a `caddy:2.11.9` (el oficial trae `caddy:2` flotante); la etiqueta salió de la lista de versiones de GitHub y no se verificó en Docker Hub. `crear_entorno.sh` deja los identificadores exactos en `imagenes.txt`.
3. **Correos con código**: que GoTrue lea las plantillas por `http://plantillas:8081/*.html` y que `{{ .Token }}` y el asunto con `{{ .Token }}` se rendericen (los nombres `GOTRUE_MAILER_TEMPLATES_MAGIC_LINK`/`_CONFIRMATION` y `GOTRUE_MAILER_SUBJECTS_*` están en el README de GoTrue; **los asuntos con `.Token` y el uso de `.Token` en las plantillas no están documentados ahí**). Si la plantilla no se puede leer, GoTrue usa la suya (sin código) **sin avisar**: probar un envío real.
4. **SMTP vacío**: qué hace GoTrue con `SMTP_HOST` vacío (se espera error al pedir código). Hay que dar el SMTP real antes de la prueba de aceptación.
5. **`GOTRUE_SMTP_MAX_FREQUENCY=30s` y `GOTRUE_RATE_LIMIT_EMAIL_SENT`**: nombres tomados del README de GoTrue (donde aparecen como `SMTP_MAX_FREQUENCY` y `RATE_LIMIT_EMAIL_SENT`); confirmar que la versión v2.199.0 los acepta (los registros de `auth` avisan si no).
6. **Permisos del volumen `storage-data`** (`/var/lib/storage`): el oficial usa una carpeta del host; aquí es un volumen con nombre. Si las subidas dan error de permisos: `docker compose -p misan-<entorno> exec -u root storage chown -R <uid>: /var/lib/storage`.
7. **Postgres**: `shared_buffers=512MB` y `effective_cache_size=3GB` se pasan por `-c` (nombres estándar de Postgres; no están en el oficial). Que `pg_cron` quede precargado y `cron.job` tenga `limpiar-borradores` tras las migraciones (`salud.sh` lo avisa). Que `supabase_admin` entre con `PGPASSWORD` del contenedor (lo usan `copia.sh` y `restaurar.sh`; se puede cambiar con `PG_USUARIO_COPIA`).
8. **Studio detrás de Kong en `http://localhost:8000`** (túnel): el oficial lo sirve desde `SUPABASE_PUBLIC_URL`; algunas pantallas pueden mostrar la URL pública en vez de la local.
9. **Copias**: que el contenedor `storage` trae `tar` y `find` (imagen basada en Alpine), que `zstd`/`age` se instalan con `apt` en Ubuntu 24.04 (aquí `zstd` se simuló) y la restauración real de un volcado de Supabase (se esperan algunos errores de extensiones; el script los cuenta y compara tablas y filas).
10. **`instalar.sh`**: no se ejecutó (necesita Ubuntu 24.04 con root). Revisar con atención en la primera corrida: la huella de la llave de Docker, `ufw`, el archivo `sshd_config.d/00-misan.conf` y que `ssh` recargue sin cortar la sesión. En Ubuntu 24.04 `ssh` puede arrancar por socket (`ssh.socket`); se usa `systemctl reload ssh`.
11. **Docker y `ufw`**: Docker publica puertos saltándose `ufw`. Aquí solo Caddy publica hacia fuera (80/443); Postgres y Kong van a `127.0.0.1`.
12. **Dos entornos a la vez**: resuelto con el frente único (ver «Dos entornos y la portada»). Por comprobar en el ensayo `dos`: `network_mode: host`, `caddy reload` sin corte, y la migración del Caddy viejo.
13. **Límite por visitante de Kong** (sin Kong ni Docker aquí): que `KONG_NGINX_HTTP_LOG_FORMAT` + `KONG_PROXY_ACCESS_LOG: /dev/stdout misan` arrancan en Kong 3.9.5 (la lectura del código de `nginx_kong.lua` y `prefix_handler.lua` del tag 3.9.5 dice que sí; los `$` van dobles en el compose), que `kong.yml` con el complemento global `rate-limiting` carga (campos leídos en `schema.lua` del 3.9.5; el YAML se verificó sintácticamente con el mismo `awk` del entrypoint) y que `comprobar_puerta.sh` pasa. Lo prueba la propia instalación de `pruebas`; el ensayo (`ensayo.sh`) también lo corre con el Kong real (sin la parte HTTPS). Sí se probó aquí con un **Caddy 2.11.9 real**: el sitio válido, `X-Misan-Ip` reemplazada y los 413 por tamaño (`infra/pruebas/probar_frente_caddy.sh`).

## Cosas que conviene saber

- **Copia y llave privada**: la privada de `age` no se guarda en el servidor. Si se pierde, las copias no se abren. Guardarla en dos sitios.
- **Disco**: Docker rota los registros (10 MB x 3). `salud.sh` avisa al 80 % y falla al 90 %.
- **Reinicios**: todos los servicios tienen `restart: unless-stopped`. Las actualizaciones automáticas no reinician solas; si `/var/run/reboot-required` existe, reiniciar en un momento tranquilo.
- **Subir versiones del Supabase oficial**: cambiar las etiquetas de `stack/compose.yml` y `stack/ORIGEN.md` a mano mirando el `docker/versions.md` del oficial; no hay actualización automática.
- **Enlaces de la app (App Links).** `https://<APP_HOST>/.well-known/assetlinks.json` (en real `app.misan.do`, en QA `qa.misan.do`) declara el paquete `com.misanrd.misan` y la huella SHA-256 del certificado (`AA:BB:…`, mayúsculas con dos puntos). `assetlinks.sh <entorno>` lo genera EN EL SERVIDOR leyendo la huella de `firma_android.sh --estado` (solo certificado público: la llave y la contraseña no salen) y lo deja en `/opt/misan/web/<entorno>/well-known/`. El Caddy lo sirve con 200, `application/json`, `Cache-Control: max-age=300`, sin redirecciones, y esa ruta exacta va antes que la app de Flutter. **Si la firma todavía no existe, no hay archivo: 404** y el instalador lo dice en una línea sin fallar; se completa al correr de nuevo `crear_entorno.sh`/`assetlinks.sh`, o solo al publicar un APK (`publicar_apk.sh` lo refresca). Prueba local: `CADDY_BIN=/ruta/caddy bash infra/pruebas/probar_frente_caddy.sh`.
