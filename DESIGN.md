---
name: MiSan
world: libreta-de-quincena
palette: flamboyan
mode: operate
platform: adaptive
version: 0.41.0
replaces: "Cristal nativo" (DISENO_v2.md, retirado el 3 dic 2026); verde libreta de la v0.2
---

# MiSan · «Libreta de quincena» en Flamboyán

Sobrio tipo banca. MiSan organiza sanes, el ahorro rotativo dominicano: un grupo aporta una cuota cada quincena (o cada semana) y en cada fecha uno de los miembros recibe todo, siempre por transferencia a su cuenta. El mundo visual sale de dos cosas que el público conoce de memoria: **la libreta de ahorros** (papel, tinta, fechas en columna, cifras que cuadran) y **el ritmo del 15 y el 30**. El color de la marca es el **Flamboyán**, el árbol de flores rojas de la isla (desde la 0.7; antes, el larimar hondo). Cada persona puede elegir otro color y el modo oscuro en Perfil → Apariencia. La app es primero una app de trabajo (modo Operar): el mundo aporta letra, paleta, densidad, íconos propios y una firma. La navegación y los controles son los estándar de Material 3.

## Prohibido

Verde como color de marca (lo usa la competencia), azul ultramar con naranja de acción (es la marca del Banco Popular; MiSan no debe parecer del banco), cristal o desenfoque, degradados, brillos, avatares de colores pastel, una pastilla de estado en cada fila, tarjetas iguales apiladas como estructura, tarjetas dentro de tarjetas, barras de color en un solo lado de una caja, sombras difusas grandes, emoji, controles con forma de iPhone, texto de menos de 12 sp, gris claro ilegible, etiquetas encima de los títulos, anillos de progreso como adorno, papel rayado o sellos como disfraz, íconos de librerías genéricas en las filas de menú (usa los íconos propios).

## Color: tokens, 7 paletas y modo oscuro (0.7)

Ningún widget escribe un color a mano. Todo sale de `ColoresMiSan`, una `ThemeExtension` con 28 tokens (`context.col`), y el `ColorScheme` de Material se deriva de ellos en `construirTema(paleta, brillo)` (`lib/tema.dart`). Cada paleta tiene versión clara y oscura; el modo (Claro, Oscuro o Como el teléfono) vale para todas. Un grep en `test/contraste_test.dart` falla si aparece `Color(0xFF` fuera de `tema.dart`.

| Token | Uso |
|---|---|
| bandaDe / bandaA | Degradado de la banda (arriba-izquierda a abajo-derecha) |
| sobreBanda / sobreBandaSuave | Título y subtítulo sobre la banda |
| primario / sobrePrimario | La acción: botones, interruptores, foco |
| primarioClaro / sobrePrimarioClaro | «Te toca» y la fecha del próximo turno |
| secundario | Íconos propios, pestaña elegida, enlaces |
| secundarioClaro / sobreSecundarioClaro | Indicador de la barra, chips neutros |
| acento | Solo decoración (el asiento de acento, el punto de avisos); nunca texto |
| superficie / tarjeta | Fondo de pantallas / de grupos y hojas |
| borde / contorno | Rayas finas / contorno de campos y botones (≥3:1) |
| tinta / tintaSuave | Texto principal / secundario (≥4.5:1) |
| error / errorFondo | Atrasado, siempre con ícono |
| pendiente / pendienteFondo | Cuota a tiempo o enviada sin confirmar |
| marcaCuadro, marcaLleno, marcaVacio, marcaAcento | La marca de la ronda |
| gorroCuerpo / gorroBorde | El gorrito de Navidad |

**Flamboyán (la marca y el color por defecto), claro:** banda `#8E2A1B` a `#B83A22`; primario `#A8341F` con blanco; primarioClaro `#FBE3D6` con `#7A2416`; secundario `#7A2416`; secundarioClaro `#FCEBC2` con `#6B4A00`; acento `#F2B33D`; superficie `#F7F2EE`, tarjeta `#FFFCFA`, borde `#EAD9CF`, contorno `#8E7A70`; tinta `#241612`, tintaSuave `#6E5148`; error `#8C1D18` sobre `#F9DEDC`; pendiente `#7A5300` sobre `#F2E6C9`. Marca: cuadro `#7A2416`, lleno blanco, vacío `#F3B9A6`, acento `#F2B33D`.

**Las 7 paletas:** Flamboyán, Larimar y barro (la de antes, `#17506B`), Barro, Cacao y ámbar, Cayena, Tinta y ámbar, y **Ámbar de noche**, que es solo oscuro y fuerza el modo oscuro (el selector de modo queda apagado). Los valores completos están en `lib/tema.dart`. En las oscuras, la banda se despega del fondo al menos 0,06 de claridad OKLCH (Ámbar de noche subió a `#2E2319` → `#3B2C1E`; Tinta y ámbar a `#17191C` → `#2A2E33`); `contraste_test` lo comprueba.

**Modo oscuro:** superficie `#141110`, tarjeta `#1E1A18`, borde `#3A322E`, tinta `#F1E9E4`; la banda y la marca usan los tokens oscuros; los estados se ven con texto claro sobre fondo oscuro del mismo color, siempre con ícono; el snackbar usa la tinta como fondo.

**Siempre en la marca (Flamboyán claro):** el cargador HTML, el splash, la bienvenida, el registro, `/entrar` y la invitación `/u` mientras no se ha entrado (`TemaMarca`). El bloqueo con PIN y todo lo de adentro usan el color elegido.

**Siempre papel:** la hoja A4 del estado de cuenta sigue blanca (`papelA4`, `tintaA4`) también en oscuro. Las capturas de comprobantes llevan borde.

**Contraste (WCAG, probado para las 7 paletas en todos sus modos):** ≥4.5 para tinta y tintaSuave sobre superficie y tarjeta, cada par «sobre» con su fondo, sobreBanda y sobreBandaSuave sobre los dos extremos de la banda, error, pendiente y primario como texto; ≥3 para secundario (íconos) sobre superficie.

**Íconos de la web:** cuadro `#7A2416`, fondo a sangre con el degradado de la banda, gorrito con borde blanco (`tools/generar_iconos.py`); `meta theme-color` y `manifest` en `#8E2A1B`.

El color de estado solo aparece donde hay algo que hacer. «Atrasado» lleva siempre un ícono además del color.

## Letra

Dos familias, ambas OFL e incluidas en `assets/fonts/`. **Fraunces** (500 y 600; estática derivada de la variable de Google Fonts con opsz 36 y 24, SOFT 0, WONK 0) solo en títulos: título de pestaña en la banda, título de pantalla interna, títulos de hojas y diálogos, nombre «MiSan» y estado de cuenta. **IBM Plex Sans** (400, 500, 600 y 700) en todo lo demás y siempre en las cifras (montos, fechas, códigos), con cifras tabulares. Escala (sp): título de pestaña 27/600 Fraunces (sobre el papel, desde la 0.37) · título de pantalla interna 20/600 Fraunces · título de sección 16/600 · cuerpo 16/400 · secundario 14/400 · botón 15/600 · leyenda 12/500. **Mínimo: 12 sp en todo**, también las etiquetas de sección en mayúsculas, las píldoras y los sellos de la ronda («Tú», «Próxima»); nada de 10, 11 ni 11.5. Montos: «RD$» en 500 al 60 % del tamaño de la cifra (nunca menos de 12), alineado a la base.

## Íconos propios de MiSan

MiSan tiene su propio juego de íconos, dibujado para este proyecto y que no se usa en ningún otro lugar. Inspiración de forma (no de dibujo ni de color): el ícono de línea dentro de un cuadrito redondeado de color suave.

- **Trazo:** línea de 1.75 sobre una rejilla de 24, extremos y uniones redondeados, sin rellenos (salvo un punto de acento cuando el ícono lo pide).
- **Cuadrito:** 40 dp, radio 10, fondo `secundarioClaro` e ícono de 22 dp en `sobreSecundarioClaro`: los tokens de la paleta elegida (en Flamboyán, ámbar claro `#FCEBC2` con `#6B4A00`; el larimar `#D7E6EE`/`#17506B` era de antes de la 0.7). Sobre fondo oscuro, el ícono va en claro sin cuadrito.
- **Juego inicial:** ronda (seis puestos en círculo), cuota (billete con RD), libreta (libro con dos rayas), cambio de turno (dos flechas que se cruzan en vertical), recordatorio (campana con punto), campana sola, huella, invitación (sobre con enlace), documento (hoja con esquina doblada), teléfono, cuenta de cobro (libreta con la esquina de una tarjeta), comprobante (recibo con cotejo), sorteo (bolsa atada con papelitos), candado, persona, ayuda (círculo con signo de interrogación), escudo de verificación, y desde la 0.9.1 paleta (Apariencia), contrato (Términos y privacidad) y programado (campana con un reloj pequeño: recordatorios automáticos y las opciones «MiSan lo manda solo»).
- Los íconos del sistema (atrás, flecha de fila, más, menú de tres puntos y los de la barra de navegación) siguen siendo los de Material, en su variante *rounded*.

## Forma y espacio

- Rejilla de 8. Margen de pantalla 16.
- Sin tarjetas como estructura: las secciones son **grupos de filas** sobre papel alto, con radio 12, sin sombra y separados por raya de 1 px con sangría de 16 (o de 72 cuando la fila lleva cuadrito de ícono).
- Filas de 56 a 72 dp. Objetivos táctiles de 48 dp como mínimo.
- Botones con radio 12. Chips con radio 8. Hoja inferior con radio 20 arriba.
- **Cabecera de pestaña (desde la 0.37):** las pestañas raíz del teléfono (Inicio, Sanes, Pagos, Perfil) ya no llevan banda: el título va sobre el papel en Fraunces 27 con una línea de apoyo en `tintaSuave` (`CabeceraPestana`); Inicio dice «Hola,» y el nombre, con la marca a la izquierda y la campana a la derecha. La banda con degradado queda para la carga, la bienvenida, el registro y Entrar. En la computadora manda el riel oscuro de la izquierda. Las pantallas internas usan la barra superior estándar sobre papel; el san, su nombre en Fraunces 23 junto a la flecha.
- Elevación tonal; sin sombras decorativas.

## La ronda (0.41.0)

La firma de MiSan: los turnos del san dibujados como **puestos numerados** unidos por una raya, en el orden en que se cobra. Hay **un solo estado** por puesto y **un solo dibujo**, iguales en las cuatro vistas; el tamaño cambia, los colores y las palabras no (`lib/widgets/ronda.dart`: `EstadoPuesto`, `puestosDeFechas`, `AsientoRonda`, `LeyendaRonda`).

**Los estados** (`EstadoPuesto`):

| Estado | Cuándo | Dibujo |
|---|---|---|
| Entregada («Ya cobró») | La fecha pasó o el servidor la marca entregada | Relleno de `tinta`, número en `tarjeta`; candado en un circulito de papel si el puesto mide 30 dp o más |
| Entregada con deuda | Ya cobró, pero alguien no ha mandado su cuota de esa fecha | Igual que entregada (se lee entregada) y una **marca chica de deuda**: círculo de `error` con borde de papel y un reloj en `errorFondo` (desde 16 dp; más chico, solo el punto) |
| Próxima | La primera fecha que no se ha entregado y no ha pasado (en un san pasado a MiSan, una fecha ya entregada no cuenta aunque sea hoy) | Relleno `secundarioClaro`, borde `avance` (2 dp; 1.5 en chico), número en `sobreSecundarioClaro`: el ámbar de «para ahora», nunca el rojo de los botones |
| Futura | Todavía no llega | Relleno `elevado`, borde fino en `borde`, número en `tintaSuave` |
| Tú | Una fecha que viene y en la que cobras tú | Como futura con borde de 2 dp en `secundario`, **nunca el rojo de error**; además la palabra «Tú» |

«Tú» es también una marca sobre los otros estados: si ya cobraste o si eres la próxima, gana su dibujo y se escribe «Tú» (o «Tú · 24 dic» bajo la próxima). Quién debe sale de `estado_cuotas` (quien organiza ve a todos; quien participa, lo suyo; lo enviado que falta confirmar no es deuda). En la maqueta no hay deudas.

**Las cuatro vistas:**

- **Inicio, teléfono (`TarjetaSan`):** una raya de tramos de 8 dp de alto, uno por fecha, sin números; debajo «Fecha 4 de 6 · jueves 24 dic» y «Tú cobras en la 6». La raya no se lee: lo dicen las dos líneas.
- **Inicio, computadora (`Ronda.deFechas` en `ResumenSanNumeros`):** puestos de 22 a 28 dp (se adaptan al ancho; si no caben, la fila se desplaza), raya fina detrás; debajo de la próxima su fecha y debajo de cada puesto propio «Tú».
- **El san, teléfono (tira «Fechas»):** puestos de 34 dp en una o más filas, todos a la vista, con «Tú» debajo de los propios; a la derecha del título «Próxima: la 4, jueves 24 dic» (o «La 4 es hoy, …»).
- **El san, computadora (línea de Cobros, `LineaDeCobros`):** puestos de 46 dp (la próxima, 60), raya llena hasta la próxima y punteada después; si no caben, filas parejas. Encima de los propios, el sello «Tú» (12 sp, `secundario` con letra de papel); debajo, quién cobra, la fecha y, según el estado, «Ana M. debe» en `error` o el sello «Próxima» en ámbar. Sin sombras.

**La leyenda** (`LeyendaRonda`) es la misma en el teléfono y en la computadora, con sus muestras: **«Ya cobró · Debe · Próxima · Tú»**, y solo lleva lo que hay en ese san.

**En palabras:** la tarjeta de cada fecha en Cobros dice «Próxima», «Ya cobró» o «Ya cobró · Ana M. debe» (con candado; con reloj y en rojo si alguien debe). Nunca «Faltan 1»: «Ana M. debe», «Ana M. y Luis P. deben», «3 deben», «Tú debes».

**Lector de pantalla:** la tira y la ronda se oyen en una frase: «Ronda: 3 fechas ya cobradas (1 con deuda), próxima fecha 4 el 24 dic, cobras en la fecha 6».

La lista de turnos (Cobros) se lee como una libreta: la **fecha en la primera columna**, luego quién cobra y el estado.

## La libreta no se borra

Un pago confirmado queda **bloqueado**: muestra un candado pequeño y la hora de confirmación, y ya no se puede editar. Si hay que corregir, se agrega un registro nuevo. «Deshacer» existe solo durante los 8 segundos del aviso.

## Movimiento

Un solo momento con intención: al abrir una pantalla, los puestos de la ronda se llenan de izquierda a derecha (300 ms, salida exponencial, 25 ms entre puestos). Todo lo demás usa las transiciones estándar de Material. Si el sistema pide quitar animaciones, la ronda aparece llena sin animar.

## Voz

Español dominicano sobrio, de tú. Los botones dicen su acción con su objeto («Recordar a los 3», no «Recordar»). Nada de signos de exclamación de más ni de notas internas en pantalla. Los errores dicen qué pasó y qué hacer. Los datos de cuenta se muestran enmascarados («•••• 4417») salvo a quien tiene que pagarle a esa persona en su turno.

## Piezas de la 0.4

- **Bienvenida:** el único momento de marca a pantalla completa. Fondo larimar hondo, la ronda en asientos claros (1 y 2 llenos, 3 coral, el resto con borde) que se llenan de izquierda a derecha, «MiSan» en 44/700 y botón principal blanco.
- **Registro y creación de san:** barra fina de tramos (6 en el registro, del 1 al 6: teléfono, código, datos, cuenta, términos y PIN con «Último paso»; 3 al crear un san) con «Paso n de N» arriba (el lector lo dice una sola vez), título de 20, y el botón principal de ancho completo abajo, apagado hasta que el paso esté bien. Si la persona viene de una invitación, una franja larimar claro dice «Entrando a {san}».
- **Cajas del código:** seis cajas de 48×56, radio 10, sobre un solo campo oculto (`oneTimeCode`). La caja activa lleva borde de 2 en larimar; con error, borde de 2 en rojo y el mensaje con ícono debajo.
- **Teclado del PIN:** 3×4, teclas de 72 dp sin círculos, cifras de 28 sp tabulares. Abajo a la izquierda la huella (si aplica) y a la derecha borrar. Seis puntos de 14 dp arriba. Lo comparten la pantalla de bloqueo y el cierre del registro. Si el PIN es incorrecto, el teclado tiembla 300 ms y el mensaje lleva ícono.
- **Hoja del estado de cuenta:** una hoja A4 dibujada a 595×842 puntos, papel blanco con raya fina, dentro de un `FittedBox` y un `InteractiveViewer` (se acerca pellizcando). Tabla de fecha, cuota, monto, estado y quién confirmó; totales; código de verificación y pie. Sin sombra.
- **Bandeja de avisos:** grupos Hoy, Esta semana y Antes. Cada aviso lleva su cuadrito de ícono, texto de una o dos líneas, la hora debajo y un punto coral si no se ha leído. La campana de Inicio lleva un punto coral mientras haya avisos sin leer.
- **Invitar:** los asientos de la ronda se llenan con iniciales; los vacíos llevan borde punteado. El código va grande, en cifras tabulares. La tarjeta de invitación es una libreta de datos seguida del compromiso y de «¿Estás de acuerdo?» con «Sí, entro» (principal) y «No, gracias» (texto).
- **Entrada:** `/` es la pantalla de carga: degradado de la banda, la marca de 120 dp llenando sus asientos en 1.4 s, «MiSan» en Fraunces 600 de 44 y el lema (`lemaMiSan` en `tema.dart`). La bienvenida dibuja lo mismo en el mismo lugar, así el fundido solo hace aparecer los botones. Fundido de 250 ms a la bienvenida (con animaciones apagadas, espera 800 ms). No se guarda sesión. «Ya tengo cuenta» lleva a `/entrar` (número, código, PIN; sin contraseñas).
- **Avatares y foto:** `AvatarPersona` muestra foto, si no avatar, si no iniciales. Ocho avatares de trazo fino sobre círculo suave (larimar claro `#D7E6EE` con trazo `#0E3447`, barro claro `#F8DED2` con trazo `#8A3A1E`), sin caras. Los asientos de la ronda siguen con iniciales.
- **Gorrito navideño:** la marca lleva gorrito de Santa (carmín `#A4243B`, borde y pompón blancos, sombra `#7E1B2E`) del 1 de diciembre al 6 de enero.
- **Calendario de cobros (san por números):** cada fecha es una tarjeta de papel alto con la fecha en Plex tabular, una línea por quien cobra («Yokasta R. · 4 números · RD$40,000») y el total al pie. La fecha ya cobrada lleva el candado y «Cobrada y confirmada»; la próxima, borde coral. La fila de Yokasta va en barro claro (`#F8DED2`, texto `#8A3A1E`). Quien cobra en partes lleva «cobra en N fechas».
- **Quién le paga a quién:** lista agrupada por quien recibe («Para Pedro A. (RD$40,000)»), con avatar, nombre y monto en Plex tabular. Arriba, «N transferencias · RD$total». Un interruptor de vista previa cambia a «todos pagan a la organizadora».

## Lo tuyo primero (0.7.2)

- **Una sola fuente:** `estado.pagosDeYokasta()` (en `datos.dart`) lista lo que Yokasta paga en cada san, con fecha, monto, a quién y estado. Inicio («Te toca») y Pagos («Tus pagos») salen de ella, así que nunca se contradicen.
- **Inicio:** «Te toca» solo lleva lo de la persona, por fecha: pagar la cuota familiar, «Recibes RD$20,000 el mar 15 dic» (confirma pagos si hay, si no muestra lo confirmado) y pagar la cuota de Contabilidad. «Para organizar (N)» va debajo, por fecha y lo que no tiene fecha al final: rifar la entrega, cobrar cuotas, aprobar un cambio. Se ven 3; «Ver N más» abre el resto. «Tus sanes» muestra los 4 en el orden de la pestaña Sanes; Contabilidad y barrio usan el mismo resumen (`ResumenSanNumeros`, `ResumenSanBarrio`).
- **Pagos:** tres grupos. «Te van a pagar» (entrega del barrio, cuota de la oficina, cobro de Contabilidad, por fecha), «Tus pagos» (lo que viene, de los 4 sanes; si está pendiente se toca y lleva a pagar) y «Ya pagaste» (los 4 pagos confirmados más recientes, sin las cuotas propias).
- **Esqueleto de un san:** los cuatro detalles (oficina, familiar, Contabilidad, barrio) van en este orden: AppBar, resumen, `SelectorSecciones` a lo ancho y contenido. Oficina y familiar: Turnos · Cuotas · Miembros; Contabilidad: Cobros · Ahora · Miembros (0.41.0: «Este mes» pasó a «Ahora», porque muestra la fecha que sigue); barrio: Entregas · Miembros. La fila de miembro es la misma (`FilaMiembro`).
- **Barra de cuotas:** confirmados, por confirmar (acento), atrasados (relleno `errorFondo` y borde de 1.5 en `error`) y pendientes. La leyenda dice «faltan 3 (1 atrasada)» y el lector la lee entera. En Turnos, «Al día · 9 de 10»; con atrasados lleva el ícono del chip y «Darío S. está atrasado», que abre Cuotas con «Deben».
- **Recordar a los N:** abre una hoja (radio 20 arriba) con quiénes deben, la burbuja del mensaje y «Enviar a N por WhatsApp»; quien no tiene WhatsApp lleva «Invitar a {nombre} por WhatsApp». No se envía nada hasta tocar el botón.
- **Pagar tu cuota:** «Cómo se paga» (3 pasos en cuadritos de 24×24), copiar el monto, y «Enviar» apagado hasta que haya captura, con «Sube la captura para enviar.» encima.
- **Contabilidad › Ahora:** «Lo tuyo» (recibes, le pasas, le pagas), calculado con `planDePagos`, y la línea «RD$54,000 pasan por ti para Junior M., que cobra a través de la organizadora.»
- **Recordatorios automáticos:** el nombre de la fila de Perfil y de la pantalla; «MiSan Plus · RD$199 al mes por san»; recordar a mano es gratis.

## Asignar números (0.8)

Todo esto es gratis: no va en MiSan Plus. No hay tope de números por san.

- **Quién decide (en `/nuevo`, con «Por números»):** debajo del cupo, «¿Quién decide cuántos números lleva cada quien?» con dos opciones de selección única, como «¿Cómo es este san?»: «La organizadora» (por defecto) y «Cada quien al entrar». Con la primera, «Crear san» abre `/asignar`; con la segunda, `/invitar`, como antes. En el modelo es `AsignaNumeros` (`San.asignaNumeros`; los sanes por números que ya existían son de la organizadora).
- **Asignar números (`/asignar`):** AppBar «Asignar números» y una línea de resumen («San de la cooperativa · RD$1,000 el número · cupo 100 · tope 5 por persona»). Sin argumentos abre el «San de la cooperativa» (en formación, no sale en Inicio, Sanes ni Pagos); con un `San` abre ese.
- **Cuadre:** «Quedan 13 de 100», el número en Plex tabular grande, y debajo «Van 87 · 18 personas». La cuadrícula son `fechas` filas × `porFecha` cuadritos de radio 4 (lado hasta 22): lleno con relleno `primario`, vacío solo con borde `contorno`; se llena en orden de lectura. Toda la cuadrícula es un solo nodo de accesibilidad («87 de 100 números asignados»). Debajo, en `tintaSuave`: «Cada fila es una fecha de RD$100,000.» y `resumenFilas` («8 llenas · a la 9.ª le faltan 3 · 1 vacía»).
- **Ayuda para cuadrar:** «Para completar los 13:» y hasta tres líneas con «·» (`sugerenciasCupo`: «2 de 5 y 1 de 3», «1 de 5 y 2 de 4», «1 de 4 y 3 de 3»). Es texto, no botones. Con el cupo lleno: el ícono de listo y «Cupo lleno: 100 de 100.»
- **Gente:** una fila por persona, con avatar, nombre (y «Tú»), «{n} números · paga RD$ por fecha» («Sin números todavía» en 0; «· tope» al llegar al tope) y − n + con toque de 48. El «−» se apaga en 0; el «+» se apaga en el tope y cuando no quedan. Nadie puede pasarse del cupo. «Agregar persona» (borde) abre la hoja «Mis contactos» con quienes todavía no están; entran con 0 números.
- **Barra inferior:** con números por asignar, «Faltan 13 números para llenar el cupo.» y «Repartir fechas» apagado. Con el cupo lleno el botón se enciende: quien tiene 0 no entra, las fechas se reparten con `repartirCobros` (misma clave, mismo reparto) y se abre el calendario del san con «Listo: MiSan repartió las 10 fechas.» y la acción «Invitar».
- **Invitación con números apartados (`/u/coop`):** donde iría «¿Cuántos números vas a llevar?» va «Yokasta R. te apartó 5 números» y «Pagas RD$5,000 cada fecha · cobras RD$50,000 una vez». Lo demás igual, y bajo «No, gracias» un botón de texto, «Pedir otra cantidad».
- **Calendario reutilizable:** `PantallaSanNumeros` recibe un `San` (por defecto, Contabilidad). En Miembros, si los asignó la organizadora, la nota «Los números los asignó la organizadora.»

## Plantillas, «¿Vas en el próximo?» y Excel (0.9)

- **Qué es gratis y qué es Plus:** la regla es que lo que a MiSan le cuesta por mensaje va en Plus. Gratis, sin etiqueta: «Guardar como plantilla», «Desde una plantilla», «Preparar el próximo san», la notificación en la app, el correo y lo que la persona manda a mano con el enlace de WhatsApp. Plus, con la etiqueta «Plus» (texto `onSecondaryContainer` sobre `secondaryContainer`, radio 6): «Exportar a Excel», «Desde Excel» y que MiSan mande solo por WhatsApp o SMS. Sin Plus, tocar una entrada Plus abre una hoja: «Esto es de MiSan Plus», «Excel y los mensajes que MiSan manda solo por WhatsApp o SMS. RD$199 al mes por san.», «Activar Plus» (sigue a la función que se tocó) y «Ahora no». Con Plus se abren directo y la etiqueta se queda. Ver `requierePlus` y `EtiquetaPlus` (`widgets/plus.dart`).
- **Menú ⋮ «Más opciones»:** los cuatro detalles (oficina, familiar, Contabilidad, barrio) usan el mismo `MenuSan`. Quien administra ve «Estado de cuenta (PDF)», «Guardar como plantilla» (hoja con el resumen y «Guardar plantilla»), «Exportar a Excel» (descarga «{san}.csv») y «Preparar el próximo san»; quien participa, solo el estado de cuenta.
- **Preparar el próximo san (`/proximo`):** cabecera con cuándo termina y cuántas personas y números; «Cómo preguntar» («Ahora, lo mando yo», gratis y por defecto, con «Enviar por WhatsApp» que abre wa.me con el mensaje y «Copiar mensaje»; y dos automáticas gratis, «MiSan lo manda solo 15 días antes» y «… un mes antes», con «Programar para el {fecha}» y el grupo «Por dónde» —notificación en la app (marcada), correo, WhatsApp y SMS con la etiqueta Plus; marcar WhatsApp o SMS sin Plus abre la hoja de Plus—; una fecha que ya pasó dice «ya pasó» y no se elige); «El mensaje» en la burbuja de WhatsApp. Después, la cuenta («Sí 20 · Otra cantidad 2 · No 3 · Sin responder 2», sin contar a la organizadora), el botón de demostración «Demo: simular respuestas» (borde punteado, `BotonDemo`) y una fila por persona. Quien pide más que el tope queda con el tope: «Quiere 8; el tope es 6». La barra inferior «Crear el próximo san con N personas» abre `/asignar` con «{san} · 2.ª ronda» desde la plantilla, con la primera fecha que sigue a la última. En Inicio, «Para organizar» lleva «Preparar el próximo {san}» cuando el san entra en su ventana de aviso.
- **/recordatorios:** misma regla: el grupo «Por dónde» va arriba de los interruptores, que se usan gratis con notificación y correo; el bloque «MiSan Plus · Activar Plus» solo sale al marcar WhatsApp o SMS sin Plus.
- **Nuevo san → Empezar:** «En blanco» (por defecto), «Desde una plantilla» (lista las guardadas y abre `/asignar`) y «Desde Excel» (abre `/importar`).
- **Traer desde Excel (`/importar`):** pestañas «Pegar» y «Subir CSV». Se lee el separador que más aparece en la primera línea (tabulador, punto y coma o coma) y los títulos por contenido; sin títulos, el orden es Nombre, Teléfono, Números, Total, Fecha. La vista previa marca cada fila con problema (ícono y color `error`) y toca para corregir; cada fecha debe sumar lo mismo. «Crear el san» se apaga mientras haya problemas.
- **CSV exportado:** BOM UTF-8, coma, columnas «Nombre, Teléfono, Números, Paga por fecha, Cobra en total, Fecha de cobro», montos sin «RD$» ni comas de miles y fechas dd/mm/aaaa. Exportar y volver a importar da las mismas personas, números y fechas.
- **Archivos en la web:** `lib/archivos/` usa una importación condicional: en la web, `dart:js_interop`; en la VM de las pruebas, no hace nada.

## Pasada de pulido (0.9.1)

- **PIN (`bloqueo.dart`, `entrar.dart`):** 5 intentos. Cada error dice «Ese PIN no es. Te quedan {n} intentos.» («Te queda 1 intento.» con uno). Desde el segundo error, «¿Olvidaste tu PIN?» pasa de botón de texto a botón tonal. Con 0 intentos el teclado se apaga (`TecladoPin.activo`, sin foco ni lectura) y sale «Por seguridad, entra con un código por SMS.» con el botón primario «Recibir un código», que lleva al mismo flujo que «¿Olvidaste tu PIN?».
- **Cargador web:** los 20 s cuentan solo con la pestaña visible; el aviso es «No se pudo cargar. Toca para reintentar» y las líneas técnicas quedan tras el enlace «Ver detalles».
- **/importar sin Plus** abre primero la hoja de Plus: «Ahora no» vuelve atrás y «Activar Plus» se queda.
- **Volver:** una sola flecha, `BotonVolver` (`widgets/boton_volver.dart`), con tooltip y semántica «Volver» una vez; ninguna pantalla usa el «Atrás» automático del AppBar.
- **Avisos:** la campana lleva a «Avisos» (`/avisos`; semántica «Avisos, {n} sin leer»). La fila de Perfil que decía «Avisos» ahora es «Cómo te avisamos» (`/como-te-avisamos`).
- **Inicio:** «Cobrar N cuotas…» usa el mismo conjunto y frase que «Al día» de Turnos (atrasados y «No llegó»). **Ahora:** «Para ti, que se lo pasas a Junior M. (RD$54,000)».
- **/proximo:** las fechas llevan el año; la organizadora no está en la lista de respuestas («Tú sigues con tus {n} números.»), no cuenta en las cifras y entra con sus números al crear el próximo san.
- **Confirmar pagos:** el texto va en dos líneas. **Estado de cuenta:** «Período» arranca en la primera cuota del san; sobre la hoja, «Pellizca o toca dos veces para acercar.» y el doble toque acerca a 2× y vuelve.
- **Invitar:** bajo el código, un botón primario «Enviar por WhatsApp» y uno con borde «Más formas de invitar» (hoja con «Elegir de mis contactos», «Invitar por número» y «Copiar enlace»).
- **Controles de demostración:** todos son `BotonDemo` (borde punteado) con el prefijo «Demo: ».
- **Apariencia:** las tarjetas de color ya no llevan el punto; la elegida se marca con el borde y la palomita.
- **Preferencias guardadas:** color y modo se guardan en el teléfono (`localStorage` en la web; `lib/almacen/`, con la misma importación condicional que los archivos; en la VM no hacen nada) y se leen antes del primer cuadro.

## Perfil, avisos e iPhone (0.9.2)

- **Plus por san:** `EstadoApp` guarda el conjunto de sanes con Plus (`plusEn(id)`, `plus` = en alguno; `'nuevo'` es el san que se está creando). `requierePlus(..., sanId:)` abre la hoja de Plus y «Activar Plus» activa ese san. `ofrecerPlusParaTi` es la hoja de los avisos a ti por WhatsApp o SMS («Ver MiSan Plus» abre `/plus`).
- **Avisos a ti (`/como-te-avisamos`)** usa `GrupoPorDonde(paraTi: true)`; **Avisos a tu gente (`/recordatorios`)** lista los sanes que administras y `/recordatorios/<id>` guarda canales, interruptores y vista previa por san.
- **Perfil:** Tu cuenta de cobro · Tu plan · Avisos · Seguridad y privacidad · La app · Cerrar sesión.
- **Fondo de la página web:** `lib/navegador/` pinta el fondo de `html` en dos mitades (arriba: banda o AppBar; abajo: barra de pestañas o fondo) con importación condicional; la VM no hace nada.

## Armar el san (0.10)

- **Tira de casillas:** cada fecha lleva una fila de tantas casillas como números caben (`porFecha`). Las tomadas van rellenas con `secundarioClaro`; las libres solo con borde `primario`: **lo libre resalta**, porque es lo que hay que llenar. La tira es un solo nodo de accesibilidad («7 de 10 números tomados»).
- **Media casilla (0.12):** con medio número, una casilla puede estar a medias: se rellena solo la mitad. El nodo de accesibilidad dice «9½ de 10 números tomados». Los contadores suben de ½ en ½ (se muestran «½», «1», «1½») y «Va a medias con otra persona» agrega a las dos personas con ½ en la misma fecha. Nunca hay trozos menores que ½.
- **Se guarda solo (0.12):** los pasos de crear y armar llevan debajo del título «Se guarda solo»; lo sin terminar está en Inicio y en Sanes y caduca a los 30 días (aviso a los 23 y a los 29).
- **Casilla apartada (0.13):** lo que alguien pidió y falta aceptar se dibuja con borde punteado y sin relleno; el texto de la tira dice «{t} tomados y {a} apartados de {total}». Al aceptar el pedido pasa a casilla llena.
- **Tres marcas en la fila de una persona (0.13):** «Turno pedido» (pidió y falta aceptar o es un pedido sin fecha), «Eligió este turno» (eligió esa fecha por el enlace) y «Con excepción» (lleva más del máximo por persona porque quien organiza lo permitió). Son texto, nunca solo color.
- **Entrar (0.14):** tres botones de contorno del mismo tamaño, solo texto, sin logos de marcas (se usarán los oficiales cuando se conecte de verdad). Los de Google y Apple abren una hoja marcada «Demostración». El celular se pide una sola vez, en el paso 3, con WhatsApp elegido por defecto.
- **Confirmar pagos (0.15):** cada renglón termina en uno de cuatro estados, siempre con texto y nunca solo color: «Por revisar», «Llegó» (ícono de verificado), «No llegó» (color de error, con ícono) y «Confirmado» (candado, ya guardado). El visor «uno por uno» es de pantalla completa: arriba «3 de 11» y una X, el comprobante en grande (o «no subió comprobante»), nombre, monto con «Copiar», y abajo «No me llegó» (contorno) y «Me llegó» (lleno) del mismo tamaño. Las marcas son provisionales hasta la hoja «¿Confirmar estos pagos?».
- **Una sola razón:** el botón «Listo» se apaga y la barra de abajo dice una sola cosa, en este orden: números sin dueño, personas sin fecha, fechas incompletas, teléfonos que faltan.
- **Fecha completa:** se pliega a un bloque de dos líneas (número, fecha y «Completa»; debajo los nombres cortos, sin tira ni lápiz); al abrirla aparecen la tira, el lápiz y las filas. Se abre sola si a alguien de esa fecha le falta el teléfono.
- **La razón de abajo es un botón** («…, ir»): desplaza la lista hasta la fecha, «Sin fecha» o la primera persona sin teléfono que falta.
- **La cifra** de «Quedan 5 de 100» usa la tipografía de títulos, más grande.
- **Deshacer:** `Armado` es inmutable; cada cambio es un `Armado` nuevo y «Deshacer» devuelve el anterior.
- **Turno pedido:** una sola pregunta, «¿Qué turno pidió?» (`_PreguntaTurno`): Ninguno · El primero · El último · Otro; la opción cuya fecha está completa sale apagada. `Puesto.pedido` marca a quien se puso a mano.
- **Acomodar:** búsqueda con vuelta atrás (tope de 200,000 pasos) en `Armado.acomodar`; quien no tiene fecha se sortea con una clave (`generarClave`, mismo xorshift32 del sorteo de turnos) que se muestra bajo el resumen. Si alguien no cabe entero, la hoja «Para que cuadre» propone partirlo.
- **«Desde una foto»:** pantalla de demostración; la «hoja» de papel es de widgets (letra cursiva de títulos), y lo leído se revisa en un `Grupo` como al importar.
- **Sin género:** los textos dicen «quien organiza»; los nombres del código no cambian.

## Pulido Impeccable (0.41.0)

- **Estados del san:** «En marcha» no lleva píldora, ni en el teléfono ni en la computadora (es lo normal y no pide nada); «Armándose» sí (ámbar, hay algo que hacer). La misma `PildoraEstado` en los dos tamaños.
- **Quién lo lleva:** «Lo administras · 6 personas» o «Participas · 7 personas · 10 números»; ya no «Por números · administras».
- **San clásico:** si cada quien lleva un número y se cobra uno por fecha, se habla de turnos: «RD$1,000 la cuota · 6 turnos · 6 personas»; sin «números» ni «Los números los asignó quien organiza» (tampoco en un san pasado a MiSan).
- **Fechas a la medida:** se dice su ritmo, «cada 2 semanas, los jueves» o «cada mes, el día 15»; si no lo tienen, solo cuántas son. Nunca «a la medida» en el san.
- **El san por dentro:** la sección del medio se llama «Ahora». Su título es la fecha («Cuotas del jueves 24 dic») y debajo, en su línea, «Cobra Esteban R.». Las filas de cuotas llevan iniciales también en el teléfono. Cada botón de pagar dice su fecha: «Pagar la del 24 dic». En Miembros, quien va sin la app solo muestra «Anotar que pagó» (si debe); «Avísale», «Pasarla a la app», «Ahora tiene la app» y «Corregir el nombre» van en su menú ⋮. Con algo debajo del nombre, el avatar va arriba.
- **Comisión:** nunca «RD$0» si el san tiene comisión. Si todo pasa por quien organiza: «Tu comisión: 5 % de cada entrega (RD$300). La descuentas al entregar.» Sin nada recibido: «Todavía no te han mandado nada»; «Todavía no vence ningún cobro» solo si no ha pasado ninguna fecha.
- **Deuda de antes de MiSan:** una deuda de una fecha hasta `migrado_hasta` dice «De antes de MiSan · la anotó Ana M. al pasar el san», sin contar días.
- **Avisos por WhatsApp del san:** «Nadie recibe avisos por WhatsApp todavía · 5 van sin la app (los llevas tú)» con «Conectar el mío»; nunca «0 de 1 persona».
- **Pagos:** una sola forma de fila: la fecha arriba («Jueves 24 dic»), el san y cómo va debajo, el monto a la derecha; la fecha de cobro con «Cobras RD$5,000». El año solo sale si la fecha queda a más de diez meses. Lo pagado antes de MiSan va en una sola fila por san («3 cuotas de antes de MiSan», «Ver las 3»). La cifra de arriba que da cero no ocupa lugar. «1 atrasada» no repite el san si ya se ve; con varias cuotas por pagar, «Pagar la del 10 dic». En la computadora, la ficha de lo que hay que pagar lleva el monto grande, como el teléfono.

## Plataformas

Android (APK) y web instalable en iPhone. Material 3 en ambas. En la web, la semántica de accesibilidad se activa al iniciar para que VoiceOver lea la app; por eso los avisos con acción se cierran solos explícitamente (`persist: false`).

## Se rifa en cada entrega (0.6)

Otra forma de ordenar el san: no hay orden fijo. En cada entrega se rifa entre los que faltan por cobrar (una bolsa con un boleto por número) y quien sale queda tachado. Pantalla `/san/barrio`:

- **Próxima entrega:** «N de M pagaron», avatares con los que faltan atenuados, botón principal «Rifar la entrega del …» (apagado con «Faltan N por pagar para rifar») y botón de texto «La rifamos con papelito».
- **Faltan por cobrar (N)** y **Ya cobraron**: las filas de quienes ya cobraron van con línea encima del nombre y, debajo, en pequeño, la clave de la rifa o quién anotó el papelito.
- **Rifa con la app:** hoja a pantalla completa; los nombres se resaltan en coral hasta parar en el ganador (2.2 s, frenando). La animación solo muestra el resultado de `rifarEntrega`. Con `disableAnimations` el resultado sale directo. Muestra la clave `CODIGO-AAAA-MM-DD-quedaban` y la nota «La rifa no se repite: queda en la libreta.»
- **Papelito:** hoja con la lista de los que faltan, confirmación «Esto queda en la libreta y no se puede cambiar.»
- Nada de esto se puede deshacer ni repetir. La semilla es la misma de siempre (FNV-1a + xorshift32) y el resultado es idéntico en Chrome y en la VM.

## Las cuentas al cobrar (0.15.0)

- Tres filas con los montos a la derecha: «Tu turno» · «Menos tu cuota de esa fecha» (− RD$) · «Te llegan» (resaltada). Con ganancia, una fila más antes del total («Menos la ganancia de quien organiza»). Con cobro parcial, «Tu turno (3 de tus 5 números)»; la cuota que se resta es la de todos sus números. Con pago por quien organiza, debajo: «Te lo pasa {quien organiza}.»
- El lector de pantalla oye una sola frase: «Tu turno es de 20,000 pesos; menos tu cuota de 2,000, te llegan 18,000».
- «Cada turno recibe RD$20,000» sigue como dato general; la cifra que cuenta para quien cobra es la de «Te llegan».
