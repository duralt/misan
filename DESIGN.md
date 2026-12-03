---
name: MiSan
world: libreta-de-quincena
palette: larimar-hondo
mode: operate
platform: adaptive
version: 0.3
replaces: "Cristal nativo" (DISENO_v2.md, retirado el 3 dic 2026); verde libreta de la v0.2
---

# MiSan · «Libreta de quincena» en larimar hondo

Sobrio tipo banca. MiSan organiza sanes, el ahorro rotativo dominicano: un grupo aporta una cuota cada quincena (o cada semana) y en cada fecha uno de los miembros recibe todo, siempre por transferencia a su cuenta. El mundo visual sale de dos cosas que el público conoce de memoria: **la libreta de ahorros** (papel, tinta, fechas en columna, cifras que cuadran) y **el ritmo del 15 y el 30**. El color es el **larimar en su tono hondo**, la piedra que solo existe en RD. La app es primero una app de trabajo (modo Operar): el mundo aporta letra, paleta, densidad, íconos propios y una firma. La navegación y los controles son los estándar de Material 3.

## Prohibido

Verde como color de marca (lo usa la competencia), azul ultramar con naranja de acción (es la marca del Banco Popular; MiSan no debe parecer del banco), cristal o desenfoque, degradados, brillos, avatares de colores pastel, una pastilla de estado en cada fila, tarjetas iguales apiladas como estructura, tarjetas dentro de tarjetas, barras de color en un solo lado de una caja, sombras difusas grandes, emoji, controles con forma de iPhone, texto de menos de 12 sp, gris claro ilegible, etiquetas encima de los títulos, anillos de progreso como adorno, papel rayado o sellos como disfraz, íconos de librerías genéricas en las filas de menú (usa los íconos propios).

## Paleta «Larimar hondo» (roles de Material 3)

| Rol | Valor | Uso |
|---|---|---|
| Papel (surface) | `#F2F4F3` | Fondo de todas las pantallas |
| Papel alto (surfaceContainerLow) | `#FBFCFC` | Grupos de filas, hojas inferiores, barra inferior |
| surfaceContainer / High / Highest | `#EBEFEE` / `#E3E8E7` / `#DCE2E1` | Separador «Hoy», iniciales, campos |
| Tinta (onSurface) | `#142127` | Texto principal (14.9:1) |
| Tinta suave (onSurfaceVariant) | `#535F63` | Texto secundario (6.0:1). Nunca más claro para texto |
| Raya (outlineVariant) | `#D5DBDA` | Líneas finas de 1 px entre filas |
| Contorno (outline) | `#788185` | Bordes de controles y puestos futuros de la ronda (≥3:1) |
| Larimar hondo (primary) | `#17506B` | Marca, banda superior de las pestañas, botones primarios, interruptores, selección |
| Sobre larimar (onPrimary) | `#FFFFFF`; secundario `#CFE3EC` | Texto sobre la banda |
| Iniciales en la banda | fondo `#245E7A`, texto blanco | Círculo «YR» |
| Larimar claro (primaryContainer) | `#D7E6EE` / texto `#0E3447` | Cuadritos de íconos, chips y segmentado seleccionados |
| Coral (tertiary) | `#A8462A` sobre `#F7E1D8` | Solo «el próximo»: el turno que sigue en la ronda |
| Atrasado (error) | `#B3261E` sobre `#FADCD9`, siempre con ícono | Deuda vencida |
| Pendiente | `#7A5300` sobre `#F2E6C9` | Cuota aún a tiempo, o enviada sin confirmar |
| Confirmado | sin color: ícono de cotejo en tinta y texto en tinta suave | Lo que ya está bien no grita |

El color de estado solo aparece donde hay algo que hacer. «Atrasado» lleva siempre un ícono además del color, para no confundirse con el coral del próximo turno.

## Letra

Una sola familia: **IBM Plex Sans** (OFL), incluida en `assets/fonts/` en 400, 500, 600 y 700. Cifras tabulares de serie. Escala (sp): título de pestaña en la banda 28/600 (−0.3) · título de pantalla interna 20/600 · título de sección 16/600 · cuerpo 16/400 · secundario 14/400 · botón 15/600 · leyenda 12/500 (mínimo). Montos: «RD$» en 500 al 60 % del tamaño de la cifra (nunca menos de 12), alineado a la base.

## Íconos propios de MiSan

MiSan tiene su propio juego de íconos, dibujado para este proyecto y que no se usa en ningún otro lugar. Inspiración de forma (no de dibujo ni de color): el ícono de línea dentro de un cuadrito redondeado de color suave.

- **Trazo:** línea de 1.75 sobre una rejilla de 24, extremos y uniones redondeados, sin rellenos (salvo un punto de acento cuando el ícono lo pide).
- **Cuadrito:** 40 dp, radio 10, fondo larimar claro `#D7E6EE`, ícono de 22 dp en larimar hondo `#17506B`. En la banda o sobre fondo oscuro, el ícono va en blanco sin cuadrito.
- **Juego inicial:** ronda (seis puestos en círculo), cuota (billete con RD), libreta (libro con dos rayas), cambio de turno (dos flechas que se cruzan en vertical), recordatorio (campana con punto), cuenta de cobro (libreta con la esquina de una tarjeta), comprobante (recibo con cotejo), sorteo (bolsa atada con papelitos), candado, persona, ayuda (círculo con signo de interrogación), escudo de verificación.
- Los íconos del sistema (atrás, flecha de fila, más, menú de tres puntos y los de la barra de navegación) siguen siendo los de Material, en su variante *rounded*.

## Forma y espacio

- Rejilla de 8. Margen de pantalla 16.
- Sin tarjetas como estructura: las secciones son **grupos de filas** sobre papel alto, con radio 12, sin sombra y separados por raya de 1 px con sangría de 16 (o de 72 cuando la fila lleva cuadrito de ícono).
- Filas de 56 a 72 dp. Objetivos táctiles de 48 dp como mínimo.
- Botones con radio 12. Chips con radio 8. Hoja inferior con radio 20 arriba.
- **Banda superior:** las cuatro pestañas raíz (Inicio, Sanes, Pagos, Perfil) llevan la misma banda larimar hondo, con el título de 28 en blanco y una línea secundaria en `#CFE3EC`. Las pantallas internas usan la barra superior estándar sobre papel.
- Elevación tonal; sin sombras decorativas.

## Firma: «la ronda»

Los turnos del san dibujados como una fila de **puestos numerados** unidos por una raya, en el orden en que se cobra:

- **Ya recibió:** cuadrado (lado adaptable de 22 a 28 dp), radio 6, relleno de tinta y número en papel.
- **El próximo:** borde y número en coral, fondo `#F7E1D8`, con la fecha debajo («15 dic»).
- **Tú:** borde de 2 dp en larimar hondo y la palabra «Tú» debajo. Si «tú» también eres el próximo, gana el coral y se escribe «Tú · 15 dic».
- **Futuro:** borde de 1 dp en contorno y número en tinta suave.

Aparece en Inicio para cada san, en la pestaña Sanes y arriba de la pestaña Turnos del san. La lista de turnos se lee como una libreta: la **fecha en la primera columna**, luego el número, el nombre y el estado. Una banda con «Hoy» separa lo que ya pasó de lo que viene, y los turnos ya entregados se pliegan en una sola fila.

## La libreta no se borra

Un pago confirmado queda **bloqueado**: muestra un candado pequeño y la hora de confirmación, y ya no se puede editar. Si hay que corregir, se agrega un registro nuevo. «Deshacer» existe solo durante los 5 segundos del aviso.

## Movimiento

Un solo momento con intención: al abrir una pantalla, los puestos de la ronda se llenan de izquierda a derecha (300 ms, salida exponencial, 25 ms entre puestos). Todo lo demás usa las transiciones estándar de Material. Si el sistema pide quitar animaciones, la ronda aparece llena sin animar.

## Voz

Español dominicano sobrio, de tú. Los botones dicen su acción con su objeto («Recordar a los 3 con WhatsApp», no «Recordar»). Nada de signos de exclamación de más ni de notas internas en pantalla. Los errores dicen qué pasó y qué hacer. Los datos de cuenta se muestran enmascarados («•••• 4417») salvo a quien tiene que pagarle a esa persona en su turno.

## Plataformas

Android (APK) y web instalable en iPhone. Material 3 en ambas. En la web, la semántica de accesibilidad se activa al iniciar para que VoiceOver lea la app; por eso los avisos con acción se cierran solos explícitamente (`persist: false`).
