# Encargo: el san por números, como se hace de verdad

Relevo escrito el 22 de diciembre de 2026 para seguir en una conversación nueva. El dueño (Alexis) probó
crear en la app un san «donde no todos llevan lo mismo» y dijo qué no le cuadra. Aquí está lo acordado.

## Cómo es un san por números real (el suyo, sin nombres)

100 números de RD$1,000 · 27 personas · 10 fechas · en cada fecha se reúnen RD$100,000 y cobran 10 números ·
cada número cobra RD$10,000 · nadie lleva más de 5. **Cada persona cobra todos sus números el mismo día**, y
en cada fecha se juntan personas cuyos números suman justo 10: 2+3+5, 5+5, 5+3+1+1, 5+4+1, 3+3+4…
La cantidad de números es fija; la de personas sale sola según cuántos tome cada quien.

## Qué hay hoy (leído en el código, no probado en un teléfono con un san así)

- `lib/pantallas/nuevo.dart`, `_Q.porFecha`: «En cada fecha, ¿cuántos números cobran?» obliga a elegir entre
  «Uno solo» y una lista fija de divisores (2, 5, 10, 25…). **Esto es lo que hay que cambiar.**
- `_Q.maximo`, `_Q.reparte` («Yo los asigno» / «Cada quien elige al entrar»), `_Q.orden`, `_Q.cuandoRifa`.
- `lib/pantallas/real/llenar_san_real.dart`: «¿Cómo vas a llenar tu san?» → «Enlace general del san» o «Las llevo yo».
- `lib/pantallas/real/invitacion_real.dart`: «¿Cuántos números quieres llevar?» y «Quedan N».
- Sorteo en el servidor: `sortear_reparto` → `public.repartir` (migración `20261206001000_sorteo_cierres.sql`); si
  no puede, responde «A X no le caben sus números juntos.».
- `lib/pantallas/real/cambios_real.dart`: «Cambiar mi turno» (pedir → acepta la otra persona → aprueba quien
  organiza; no con fechas que ya tienen pagos).
- El cuadre «quién le paga a quién» ya existe y no cambia.

## Qué se pide (una sola versión de la app; maquetas ANTES de programar)

1. **La pregunta pasa a ser «¿Cuántas fechas dura el san?»**, con selector − / +. La app propone una duración
   (la que reparte parejo más cercana a 10) y muestra: cuánto se reúne por fecha, cuántos números cobran,
   cuánto cobra cada número y cuándo termina. El selector salta solo entre duraciones que dividen exacto el
   total de números, y lo dice. Maquetas aprobadas en idea: `docs/maquetas/0420-san-por-numeros/`.
2. **Al tomar números por el enlace:** si pide más de los que quedan, «Solo quedan 2, ¿los tomas?». Cuando
   queden pocos, ofrecer solo cantidades que todavía dejen cuadrar el san. Si sobran números, avisar a los
   que ya están: «Quedan 2 números libres, ¿los quieres?».
3. **La rifa arma los grupos** que suman lo de cada fecha con los números de cada persona juntos (como arriba).
   Si no cuadra, decirle a quien organiza qué falta mover, en vez de un error.
4. **Después de la rifa**, aviso a cada persona: «Te toca el 12 de enero. Puedes cambiar con … (28 de enero)
   o con … (12 de marzo), que llevan los mismos números que tú». Comprobar que «Cambiar mi turno» en un san
   por números solo ofrezca cambios que dejen cada fecha cuadrada.
5. **Fecha tentativa, opcional:** un interruptor al crear («Dejar que cada quien diga cuándo prefiere cobrar»).
   Al tomar números: «Dinos cuándo prefieres cobrar. Si varios piden la misma fecha, se sortea entre ellos»,
   con «Me da igual» ya marcado. El resultado explica qué pasó («Lo pidieron 6 y cabían 3: te tocó marzo»).
6. La cuadrícula mes por mes («Las llevo yo») se queda como camino aparte para quien lo tenga hablado.

Falta el «dale» final del dueño a la lista completa; pidió ver primero las maquetas de: tomar números con
fecha tentativa, y el aviso de cambio tras la rifa.

## Van en la misma tanda (ya decididos, sin programar)

- Signos de interrogación en todo título que pregunta, en la app y en el panel («¿Cómo funciona este san?»,
  «¿Qué es el cuadre?», «¿Quién cobra primero?»…). Las pruebas y los robots buscan esos textos: cambiarlos a la par.
- `soporte@misan.do` en Perfil junto a «Reportar un problema»; el correo en Términos y Privacidad (la portada
  y `lib/real/textos_legales.dart` deben decir lo mismo).
- San en pesos o en dólares (una moneda por san, sin conversión, también en el plan gratis).
- MiSan Plus: precio por decidir con la encuesta (`misan.do/encuesta`, resultados en el panel → Reportes →
  Encuesta). Regalo prometido a quien la llena con correo confirmado: 70 % de descuento los tres primeros
  meses, guardado en su cuenta (`encuesta_respuestas.persona_id`). Hace falta el cobro del Plus (transferencia,
  comprobante y aprobación en el panel) y que los avisos automáticos gratis terminen el 28 de febrero de 2027
  (hoy `avisos_config.wa_gratis_hasta` = 2027-06-14), avisando antes.
- Opiniones de la app publicadas en la portada, con permiso de la persona y aprobación en el panel.
- Panel: botón «Analizar con IA» en reportes (necesita una llave de API como secreto; solo diagnostica).
- Aviso de correo mal escrito («¿quisiste decir gmail.com?») en la app y en la encuesta.

## Reglas que no se negocian

- Responder en español, corto, primero la respuesta; maqueta antes de programar; toda pregunta con ¿ y ?.
- Nada se publica en la app real sin pasar TODAS las pruebas de aceptación en Safari sobre el entorno de pruebas.
- Nombres, correos y teléfonos reales jamás en el repo, las pruebas, las maquetas ni los registros: solo
  inventados. El Excel real del dueño no se copia al repo.
- Ningún secreto en el repo ni en el chat: van como secretos de GitHub y los pone él.
- Los robots usan cuentas inventadas `@misan.test`: **nunca deben hacer que el servidor mande un correo de
  verdad** (los rebotes dañan la cuenta de ZeptoMail). Pruebas manda por Gmail; la app real, por ZeptoMail
  (`servidor-instalar`, `correo=auto`).
- «Probar rama» siempre termina en verde: hay que leer sus anotaciones. Verificar uno mismo lo que diga un agente.
- Desde el panel no se toca dinero; el panel nunca se muestra dentro de otra página.

## Cómo se comprueba y se publica

Rama `trabajo/…` → pruebas locales → revisión → `main` → (`servidor-subir-base` si cambió la base) →
`servidor-publicar-app` en pruebas → `aceptacion` (webkit, servidor, grupos=true: las 26 pasan en una corrida
limpia) → lo mismo en piloto → `android-apk` → `servidor-salud`. Portada: `servidor-publicar-portada`. Panel:
`servidor-publicar-admin` y la prueba R21. Si una corrida se queda «en cola» sin arrancar, se lanza otra.
