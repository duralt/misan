# Back office de MiSan (primera versión) — diseño

Decidido con Alexis el 14 dic 2026: «vamos con el back office ahora»; debe llevar «los logs, los cambios que se
han hecho, las versiones», y roles: «uno que vea, uno que no vea… solo vista o full control».

## Para qué
Hoy administrar MiSan exige pasar por el desarrollador (flujos de GitHub, SQL). Alexis necesita un sitio propio
para ver todo, atender a la gente, gobernar los avisos y, cuando el proyecto crezca, repartir el trabajo con
permisos distintos sin compartir cuentas.

## Qué entra en la primera versión
Seis secciones: **Resumen** (números, salud, versión en línea), **Personas y sanes** (buscar y ver; activar o
quitar Plus), **Avisos** (cola y fallos; los ajustes de WhatsApp llegan con ese proyecto), **Reportes** (lo que
reporta la gente: estado y nota interna), **Bitácora y versiones** (quién hizo qué; qué se publicó; migraciones)
y **Accesos** (quién entra y con qué permiso; solo el dueño).

## Qué no entra (ahora)
Cobros de Plus, contenido de la portada, anuncios dentro de la app, tablero profundo, bloquear cuentas,
«entrar como» otra persona, cambiar las cuentas de un san.

## Lo que haría de esto un fracaso
Que una cuenta normal alcance una función de administración; una llave maestra en el navegador; acciones sin
rastro; poder cambiar las cuentas de un san a escondidas; datos personales en registros públicos.

## Caminos considerados
- **A. A la medida y pequeño — ELEGIDO.** Página estática propia + funciones `admin_*` en la base. Sin servicio
  nuevo, en español, con la marca, y cada pantalla es una función con su permiso y su prueba.
- B. Constructor de herramientas internas autoalojado (Appsmith, Budibase). Pantallas rápidas, pero otro servicio
  pesado en un servidor pequeño, en inglés, y pensado para editar tablas: lo contrario de «no tocar las cuentas».
- C. Panel genérico para Supabase (Studio, Supamode). Sirve al desarrollador; no es una herramienta de negocio.

## Cómo funciona
- **Dónde vive:** `https://<API del entorno>/admin/` (QA y real). No pide DNS nuevo; queda en un origen distinto
  al de la app (su sesión no se mezcla) y en el mismo origen que la API (sin CORS). Política de contenido
  estricta: solo archivos propios, sin scripts ni estilos en línea.
- **Entrar:** correo + código que llega al correo (como en la app) y, siempre, segundo paso con aplicación de
  códigos (TOTP). La primera vez se enrola con un QR. Sin segundo paso ninguna función de administración responde.
- **Permisos:** por persona y por sección, tres niveles: 0 no la ve, 1 solo vista, 2 control. Roles ya armados
  (dueño, administrador, soporte, vista) y «a la medida». Solo el dueño maneja Accesos y no se puede quedar sin dueño.
- **Regla de oro:** la página solo llama funciones `admin_*`; cada una comprueba permiso y segundo paso, devuelve
  solo lo necesario y anota en `bitacora_admin` (que solo admite añadir) todo cambio y toda vista de datos de contacto.
- **Versiones y salud:** los guiones del servidor anotan cada publicación (`publicaciones`) y cada comprobación de
  salud (`salud_servidor`); el back office solo las lee. Volver a una versión anterior sigue siendo por GitHub.
- **Privacidad:** el correo sale enmascarado en las listas; completo solo en la ficha (y queda anotado).

## Pruebas
- Base: por cada función `admin_*`: anónimo, cuenta normal, admin sin segundo paso y nivel insuficiente reciben
  error; el nivel correcto recibe datos; los cambios dejan su línea en la bitácora; no se puede borrar la bitácora.
- Página: pruebas con la API simulada (entrada, enrolado, cada sección, errores de permiso).
- Recorrido de aceptación nuevo en QA con dos cuentas (dueño y solo vista).
- Revisión de seguridad independiente antes de publicarlo en el entorno real.

## Lo que queda a criterio de quien construye
Nombres internos, organización de archivos, detalle visual dentro de la línea de la marca (Fraunces + IBM Plex
Sans, marrón #241612, crema #F7F2EE, rojo #A8341F, dorado #F2B33D), pensado primero para teléfono.

## Cierres de la revisión de seguridad (14 dic 2026)

Una revisión independiente, antes de subir nada a ningún entorno, dejó estos cambios:

- La nota interna de un reporte no la puede leer quien lo envió: `reportes` da permiso de lectura por columnas, sin `nota_interna`. Una columna nueva en `reportes` necesita su propio permiso.
- Buscar personas: por pedazos solo en el nombre. Con «@» busca el correo exacto y queda anotado (`buscar_correo`).
- Solo el dueño escribe en Accesos; se comprueba otra vez ya con el candado. En «a la medida», Accesos admite 0 o 1.
- La bitácora no la escribe nadie fuera de `admin_anotar` (tampoco `service_role`).
- La página guarda la sesión en `sessionStorage` (cerrar la pestaña la termina), cierra a los 30 minutos sin uso aunque la pestaña haya estado dormida, y al salir borra los tokens aunque el servidor no responda.
