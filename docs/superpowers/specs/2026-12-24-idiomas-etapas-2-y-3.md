# Idiomas, etapas 2 y 3: avisos, correos y páginas en español, inglés y francés (0.45.1)

Pedido de Alexis (24 dic 2026, 00:04 RD): «Dale ahora… Vamos a terminar eso».
Etapa 1 (0.45.0) ya está en la app real: `personas.idioma` ('es'|'en'|'fr'), `mi_idioma()`, `poner_idioma()`.
Glosario obligatorio: `tools/idiomas/GLOSARIO.md`. No se traducen: MiSan, MiSan Plus, «san», «¡Chin a chin, todos llegan!», nombres, montos.
Francés con «vous», U+00A0 antes de `? ! : ;` y dentro de « ». El español no cambia en ningún sitio.

## Etapa 2 · Lo que el servidor manda
Regla: cada persona recibe en SU idioma; si algo falta en ese idioma, sale en español. Nunca deja de salir.

### Base (migración 81, `20261224020000_idioma_avisos.sql`)
- Estado de plantilla por idioma. `wa_plantilla(text,text)` sigue igual (español). Nueva `wa_plantilla_idioma(p_nombre text, p_idioma text, p_estado text)`.
- `wa_tomar(integer)` sigue igual (español; la usa el servicio viejo). Nueva `wa_tomar_idioma(p_max integer default 20)`: las mismas
  columnas que `wa_tomar` MÁS `idioma text`. Una sola lógica de reparto compartida, no dos copias.
  `idioma` = el de la persona si esa plantilla está `approved` en ese idioma; si no, 'es'. `datos` va con la fecha escrita en ese idioma
  (es «mar 16 dic», en «Tue Dec 16», fr «mar. 16 déc.»); los demás datos (montos, nombres) iguales.
- Respuestas del chat (`wa_recibir`, `wa_numero_compartido`) en el idioma de la persona dueña del código o ya conectada; si no se sabe quién es, español.
  Se aceptan además, en cualquier idioma: YES/OUI = SÍ · STOP/ARRET/ARRÊT = BAJA · VALIDATE/VALIDER = VALIDAR. El español sigue valiendo.
  En inglés la respuesta dice YES y STOP; en francés OUI y STOP.
- Idioma para el correo: `auth.users.raw_user_meta_data->>'idioma'` copia a `personas.idioma` (disparador al cambiar `personas.idioma`, y puesta al día de
  lo existente). Al crear la cuenta, `personas.idioma` nace del metadato `idioma` si es es/en/fr; si no, 'es'.
- Arreglo: un aviso de cambios del san manda el código crudo `a_medida`; debe decir «con fechas a tu gusto» o lo que ya diga la app.

### Servicio (`servicios/avisos/`)
- Usa `wa_tomar_idioma` y manda `language.code` = idioma. Consulta de estado: `es` → `wa_plantilla`; `en`/`fr` → `wa_plantilla_idioma`. Igual con el webhook de estado.
- `plantillas.json`: las 5 plantillas también en `en` y `fr` (mismo nombre, mismos parámetros). `alta_plantillas.py` ya crea solo las que faltan.
- Darlas de alta en Meta es un paso aparte, con el sí de Alexis.

### Correos (`infra/stack/plantillas/`) y asunto
- Un solo archivo por correo con ramas Go: `{{ $i := printf "%v" .Data.idioma }}{{ if eq $i "en" }}…{{ else if eq $i "fr" }}…{{ else }}…{{ end }}`. Sin metadato → español.
- Asunto (`ASUNTO_CODIGO`) con las mismas ramas; el entorno que ya existe debe actualizarse solo si tiene el valor viejo exacto.
- `infra/ensayo.sh` prueba con un GoTrue de verdad los tres idiomas y el caso sin metadato.

### App (`lib/`, 0.45.1+159)
- `signInWithOtp(..., data: {'idioma': <en uso>})`: una cuenta NUEVA recibe ya su primer código en su idioma.
- Los enlaces a misan.do (términos, privacidad, Android, inicio) van a `/en/…` o `/fr/…` según el idioma.

## Etapa 3 · Las páginas
- `misan.do/` español (igual que hoy), `misan.do/en/`, `misan.do/fr/`, y lo mismo con `encuesta/`, `terminos/`, `privacidad/`.
- La fuente es el HTML en español. `portada/idiomas/{en,fr}.json` (español → traducción) + `portada/traducir.py` generan `portada/{en,fr}/…`; los generados se
  guardan en el repositorio y `comprobar.py` falla si están viejos, si falta una traducción o si queda español suelto.
- Selector de idioma visible (enlaces normales, sin JS obligatorio), `hreflang`, `canonical`, `og:locale`. Sin redirección automática: si el navegador está en
  inglés o francés, una línea discreta ofrece «Read this page in English». No pone cookies.
- Términos y privacidad en en/fr llevan arriba: la versión en español es la que vale.
- Los vídeos siguen en español; en en/fr se dice («Video in Spanish»).
- La encuesta guarda los mismos códigos de respuesta sea cual sea el idioma, y manda `data: {"idioma": …}` al pedir el código de correo.
- Página de Android: `/android/`, `/android/en/`, `/android/fr/`, con las novedades traducidas (ya están en los catálogos de la app).
- El panel (`admin/`) sigue en español.

## Orden de publicación
base 81 → servidor-instalar (servicio, correos, frente) → app → portada → APK → salud. Cada paso funciona con el anterior ya puesto y el siguiente sin poner.
