# Back office — plan de construcción

> **Para quien ejecuta:** cada tarea la hace un agente en su carpeta y en su rama; el cerebro revisa diff y
> pruebas antes de fusionar. Nadie sube la base ni publica en un entorno: eso lo hace el cerebro.

**Meta:** un panel de administración propio en `https://<API>/admin/` con seis secciones y permisos por persona.

**Arquitectura:** página estática (sin framework) que solo llama funciones `admin_*` de Postgres por PostgREST.
Cada función comprueba permiso y segundo paso, y anota en una bitácora que solo admite añadir.

**Diseño:** `docs/superpowers/specs/2026-12-14-back-office-design.md`

## Reglas para todas las tareas
- Nada de llave de servicio en la página. Nada de editar tablas desde la página: solo `rpc`.
- Secciones (texto exacto): `resumen`, `personas`, `avisos`, `reportes`, `bitacora`, `accesos`.
- Niveles: `0` no la ve, `1` solo vista, `2` control. Roles: `dueno`, `administrador`, `soporte`, `vista`, `a_medida`.
  - `dueno`: todo en 2. `administrador`: resumen 2, personas 2, avisos 2, reportes 2, bitacora 1, accesos 0.
  - `soporte`: resumen 1, personas 1, avisos 0, reportes 2, bitacora 0, accesos 0. `vista`: todo en 1 salvo accesos 0.
- Errores (mensaje exacto de la excepción): `sin_acceso`, `falta_segundo_paso`, `no_encontrado`, `ultimo_dueno`, `rol_invalido`.
- Segundo paso: `coalesce(auth.jwt()->>'aal','aal1') = 'aal2'`. Lo exigen todas las funciones salvo `admin_yo`.
- El repo es público: nombres de prueba inventados; nada de `/home/claude/excel_alexis/`; ni correos ni teléfonos reales.
- Todo en español. La app sigue usando `administradores`/`soy_admin()` sin cambios.

## Contrato: funciones para la página (esquema `public`, `security definer`, `set search_path = ''`, solo rol `authenticated`)
1. `admin_yo() returns jsonb` → `{"es":bool,"nombre":text,"rol":text,"permisos":{"resumen":n,"personas":n,"avisos":n,"reportes":n,"bitacora":n,"accesos":n},"segundo_paso":bool}`; si no tiene acceso: `{"es":false}`.
2. `admin_resumen() returns jsonb` (resumen ≥ 1) →
   `{"personas":{"total":n,"nuevas_7d":n},"sanes":{"<estado>":n,…},"pagos":{"confirmados_7d":n,"confirmados_30d":n,"esperando_revision":n},"reportes":{"abiertos":n},"avisos":{"pendientes":n,"enviados_24h":n,"fallidos_24h":n},"salud":{"estado":text|null,"cuando":timestamptz|null},"versiones":[{"pieza":text,"version":text,"sha":text,"cuando":timestamptz}]}`
   (una fila por pieza, la última). No cuenta cuentas de prueba.
3. `admin_personas(p_buscar text default '', p_limite int default 30, p_desde int default 0) returns jsonb` (personas ≥ 1) →
   `{"total":n,"filas":[{"id":uuid,"nombre":text,"correo":"a•••@dominio","sanes":n,"organiza":n,"desde":timestamptz,"de_prueba":bool}]}`.
4. `admin_persona(p_id uuid) returns jsonb` (personas ≥ 1; anota `ver_persona`) →
   `{"id","nombre","correo","telefono","desde","sanes":[{"id","nombre","estado","papel":"organiza"|"participa"}],"acceso":{"rol":text}|null}`.
5. `admin_sanes(p_buscar text default '', p_estado text default null, p_limite int default 30, p_desde int default 0) returns jsonb` (personas ≥ 1) →
   `{"total":n,"filas":[{"id","nombre","estado","organiza":text,"miembros":n,"cuota":numeric,"proxima_fecha":date|null,"plus":bool}]}`.
6. `admin_san(p_id uuid) returns jsonb` (personas ≥ 1; anota `ver_san`) →
   `{"id","nombre","estado","organiza":{"id","nombre"},"cuota","miembros":[{"nombre","numeros":n}],"fechas":[{"n","fecha","entregada":bool,"pagos":{"confirmados":n,"esperando":n,"pendientes":n}}],"plus":{"activo":bool,"hasta":date|null}}`.
7. `admin_san_plus(p_id uuid, p_activo boolean, p_hasta date default null) returns void` (personas = 2; anota `san_plus`).
8. `admin_reportes(p_estado text default 'abierto', p_limite int default 50, p_desde int default 0) returns jsonb` (reportes ≥ 1) →
   `{"total":n,"filas":[{"id","creado","texto","pantalla","version","estado","nota_interna","persona":{"id","nombre"},"de_prueba":bool}]}`.
9. `admin_reporte_marcar(p_id bigint, p_estado text, p_nota text default null) returns void` (reportes = 2; anota `reporte_marcar`). (Usa el tipo real de `reportes.id`.)
10. `admin_avisos() returns jsonb` (avisos ≥ 1) → `{"por_canal":[{"canal","pendientes":n,"enviados_24h":n,"fallidos_24h":n}],"ultimos_fallos":[{"id","canal","plantilla","error","creado"}],"ajustes":{}}`.
11. `admin_bitacora(p_limite int default 100, p_desde int default 0) returns jsonb` (bitacora ≥ 1) → `{"total":n,"filas":[{"id","cuando","quien_nombre","accion","seccion","objetivo","datos"}]}`.
12. `admin_versiones() returns jsonb` (bitacora ≥ 1) → `{"publicaciones":[{"pieza","version","sha","cuando"}],"migraciones":[{"version":text,"nombre":text}]}` (50 y 20 últimas).
13. `admin_accesos() returns jsonb` (accesos ≥ 1) → `{"filas":[{"persona_id","nombre","correo","rol","permisos":{…},"desde"}]}`.
14. `admin_acceso_poner(p_correo text, p_rol text, p_permisos jsonb default null) returns void` (accesos = 2; la persona debe tener cuenta; `a_medida` exige `p_permisos`; no puede dejar el sistema sin dueño; anota `acceso_poner`).
15. `admin_acceso_quitar(p_persona uuid) returns void` (accesos = 2; `ultimo_dueno` si es el último; anota `acceso_quitar`).

Solo para el servidor (`service_role` y `postgres`): `anotar_publicacion(p_pieza text, p_version text, p_sha text) returns void`
(piezas: `app`, `portada`, `admin`, `base`, `avisos`) y `anotar_salud(p_estado text, p_detalle jsonb) returns void` (estados: `bien`, `aviso`, `falla`).

## En qué fijarse al revisar
1. Cuenta normal, anónimo y admin sin segundo paso contra CADA función: siempre error, nunca datos.
2. Nivel 1 llamando una función de cambio: error y ninguna línea de «hecho» en la bitácora.
3. El último dueño no se puede quitar ni rebajar a sí mismo.
4. La bitácora no se puede modificar ni borrar ni siquiera por el dueño desde la página.
5. Textos largos o con HTML en un reporte no rompen ni inyectan nada en la página (se pintan como texto).

---

### Tarea 1 — Base (carpeta `supabase/`, rama `trabajo/admin-base`)
**Archivos:** `supabase/migrations/20261214180000_back_office.sql`, `supabase/tests/170_back_office.sql`.
- Tablas: `admin_accesos(persona_id pk, rol, desde, puesto_por)`, `admin_permisos(persona_id, seccion, nivel, pk(persona_id, seccion))`,
  `bitacora_admin(id identity, cuando, quien, quien_nombre, accion, seccion, objetivo, datos jsonb)` (sin UPDATE ni DELETE: disparador que lo impide),
  `publicaciones(id identity, pieza, version, sha, cuando)`, `salud_servidor(id identity, cuando, estado, detalle jsonb)`; columna `reportes.nota_interna text`.
  RLS activado y sin políticas en todas (solo se llega por funciones).
- Auxiliares: `admin_nivel(p_seccion text) returns smallint`, `admin_exigir(p_seccion text, p_nivel smallint) returns void`, `admin_anotar(...)`.
- Semilla: cada fila actual de `administradores` entra en `admin_accesos` como `dueno`.
- [ ] Paso 1: escribir `170_back_office.sql` (pgTAP, estilo de las pruebas existentes) cubriendo «En qué fijarse» 1–4 para las 15 funciones, las formas JSON de 1, 2, 3, 8, 11 y 13, y los errores exactos. Verla fallar.
- [ ] Paso 2: la migración. Paso 3: todas las pruebas de `supabase/tests` y `verificar_antes_de_subir.sql` en verde. Paso 4: commit y push de la rama.

### Tarea 2 — Página (carpeta `admin/`, rama `admin/v1`)
**Archivos:** `admin/index.html`, `admin/admin.css`, `admin/admin.js`, `admin/vendor/supabase.js` (versión fija de `@supabase/supabase-js`, UMD, copiada de npm; anotar versión),
`admin/fuentes/` (copias de `assets/fonts/*.ttf`), `admin/config.ejemplo.json`, `admin/comprobar.py`, `admin/pruebas/` y `admin/LEEME.md`.
- Configuración en `admin/config.json` (lo genera el despliegue): `{"entorno":"pruebas"|"piloto","anon":"<llave pública>"}`. La URL de la API es `location.origin`.
- Política de contenido estricta: NINGÚN script ni estilo en línea (ni atributos `style`); todo en archivos propios; nada externo.
- Entrar: correo → `signInWithOtp({email, options:{shouldCreateUser:false}})` → código → `verifyOtp({email, token, type:'email'})` → `rpc('admin_yo')`.
  Si `es` es falso: «Esta cuenta no tiene acceso» y cerrar sesión. Segundo paso: `auth.mfa.listFactors()`; sin factor verificado → `mfa.enroll({factorType:'totp'})`
  y mostrar el QR que devuelve (imagen `data:`) y la clave para escribirla a mano → código → `mfa.challengeAndVerify`; con factor → pedir código y verificar.
- Seis secciones según el contrato; solo se muestran las de nivel ≥ 1; los botones de cambio solo con nivel 2. Etiqueta visible del entorno (QA / REAL).
  Cierre de sesión a los 30 min sin uso. Todo dato se pinta como texto (`textContent`), nunca como HTML.
- Diseño: herramienta de trabajo, primero para teléfono; marca MiSan (Fraunces en títulos, IBM Plex Sans en todo lo demás; marrón #241612, crema #F7F2EE,
  rojo #A8341F, dorado #F2B33D); tablas densas pero tranquilas; estados con etiqueta de texto, no solo color; nada de plantilla genérica de «dashboard».
- [ ] Pruebas primero con Playwright (chromium) y la API simulada con `page.route`: entrada, enrolado, cada sección con datos de ejemplo inventados,
      error `sin_acceso`, nivel 1 sin botones de cambio, texto con `<script>` en un reporte que no se ejecuta. `comprobar.py`: sin `style=`, sin `<script>` en línea,
      sin `http://` ni dominios externos, sin llaves.
- [ ] Capturas a 390×844 y 1280×800 de cada sección para la revisión.

### Tarea 3 — Servidor (carpeta `infra/`, rama `trabajo/admin-infra`)
- `infra/frente/api.plantilla`: ruta `/admin` y `/admin/*` que sirve los archivos de `/opt/misan/<entorno>/admin/actual` (sin el prefijo), con cabeceras:
  `Content-Security-Policy: default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' data:; font-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'`,
  `X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer`, `Cache-Control: no-store` para `index.html` y `config.json`. Sin versión publicada: 404.
- `infra/desplegar_admin.sh` (mismo patrón que `desplegar_portada.sh`; obligatorios `index.html, admin.js, config.json, ahora.json`).
- `infra/stack/compose.yml`: `GOTRUE_MFA_TOTP_ENROLL_ENABLED` y `GOTRUE_MFA_TOTP_VERIFY_ENABLED` en `true`.
- `infra/desplegar_app.sh`: tras publicar bien, llamar `anotar_publicacion(pieza, version, sha)` por psql (si falla, solo avisa; nunca tumba el despliegue).
- `infra/salud.sh`: al final, `anotar_salud(estado, detalle)` igual de tolerante. `infra/crear_entorno.sh`: carpetas de `admin`.
- `infra/LEEME.md`: qué comando vuelve a generar el frente de un entorno ya creado.
- [ ] Probar la plantilla con `caddy validate` si está disponible; si no, decirlo.

### Tarea 4 — Robots (carpeta `robots/`): recorrido R21 en QA con dos cuentas (dueño y solo vista), TOTP incluido.

### Tarea 5 — Cerebro
- [ ] Fusionar `infra/ovh` en main. Flujo `servidor-publicar-admin.yml`. Reinstalar el frente en QA. Subir la base a QA con candado.
- [ ] Revisión de seguridad independiente. Enseñárselo a Alexis en QA. Después, entorno real.
