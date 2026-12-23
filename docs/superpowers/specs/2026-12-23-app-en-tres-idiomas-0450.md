# La app en tres idiomas (0.45.0) — diseño

**Pedido de Alexis (23 dic 2026):** la app trilingüe: español, inglés y francés. El idioma se elige al entrar, al crear la
cuenta y en la configuración; por defecto, español. Aprobó las maquetas de `docs/maquetas/0450-idiomas/` y la etapa 1.

## Qué ve la gente
- **Al entrar** (correo, código y «Tus datos»): una pastilla arriba a la derecha, «Español ▾». Abre una hoja «Idioma ·
  Language · Langue» con Español, English y Français, cada uno escrito en su idioma; el actual lleva la marca.
- **Perfil › La app**: fila «Idioma» con el idioma actual; abre la misma hoja.
- Arranca siempre en español. Lo elegido se guarda en el aparato y, con sesión, en la cuenta: al entrar en otro
  teléfono la app sale en el idioma de la cuenta, salvo que en ese teléfono la persona ya haya elegido otro.
- Al cambiar de idioma la app se vuelve a dibujar entera en el idioma nuevo (vuelve a Inicio si había sesión).
- No se traducen: «MiSan», «MiSan Plus», el lema «¡Chin a chin, todos llegan!», la palabra «san», los nombres de
  personas y de sanes, ni el dinero (`RD$1,000`, `US$100`). Francés de «vous».

## Etapas
1. **0.45.0 — la app entera**: pantallas, botones, mensajes de error (también los que manda el servidor), fechas,
   el Excel que se exporta y los mensajes que la persona comparte por WhatsApp desde la app.
2. Avisos, WhatsApp y correos que manda el servidor, en el idioma de quien los recibe.
3. misan.do, la página de Android, la encuesta, términos y privacidad.

Cada etapa se publica completa. El panel de administración se queda en español.

## Cómo (decisiones técnicas)
- **El español es la clave.** El texto queda escrito en español en el código, envuelto: `tr('Guardar')`,
  `tr('Cobras {total} una vez', {'total': dinero(x)})`. En español `tr` devuelve lo mismo que antes, letra por letra:
  las pruebas y los 29 recorridos no cambian. En inglés y francés busca la traducción en
  `assets/idiomas/en.json` / `fr.json` (un objeto plano español → traducción); si falta, cae al español.
- **Mensajes del servidor**: siguen saliendo en español; la app los traduce con `trServidor`, por texto exacto o por
  plantilla (`Solo quedan {0} números`). La base no cambia sus mensajes en esta etapa.
- **Conversión**: un guion (`tools/idiomas/envolver.py`) envuelve los ~5,000 literales; es repetible (lo ya envuelto no
  se toca) y queda como herramienta para lo que se programe después. Lo que el guion no puede (enums con etiquetas,
  valores por defecto) se arregla a mano con captadores que traducen al mostrar.
- **Nada a medias**: `tools/idiomas/comprobar.py` falla si algún texto de la app o del servidor no tiene inglés y
  francés, o si a una traducción le faltan o le sobran valores (`{total}`).
- **Base**: `personas.idioma` (`es`|`en`|`fr`, por defecto `es`), `mi_idioma()` y `poner_idioma(text)`.
- **Pruebas**: unitarias de `tr`/`tn`/`trServidor`; de pantalla para la pastilla, la hoja y la fila de Perfil;
  desbordes también en inglés y francés; dos recorridos nuevos de aceptación (R29 en inglés, R30 en francés) con
  capturas. Los 29 actuales siguen en español.

## Lo que no entra en la etapa 1
Avisos y mensajes que arma el servidor para otras personas (etapa 2), páginas web y textos legales (etapa 3), creol
haitiano u otros idiomas (se agregan con un archivo más).

## Enfoques descartados
- **gen-l10n con ARB**: obliga a inventar ~5,000 nombres de clave y saca el español del código; más riesgo y peor
  para seguir programando. 
- **Traducir en el servidor**: tocaría 152 funciones; se deja para cuando haga falta (etapa 2 lo necesita solo para
  los avisos).
