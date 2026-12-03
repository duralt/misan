---
name: MiSan
world: libreta-de-quincena
mode: operate
platform: adaptive
replaces: "Cristal nativo" (DISENO_v2.md, retirado el 3 dic 2026)
---

# MiSan · «Libreta de quincena»

Sobrio tipo banca. MiSan organiza sanes, el ahorro rotativo dominicano: un grupo aporta una cuota cada quincena (o cada semana) y en cada fecha uno de los miembros recibe todo. El mundo visual sale de dos cosas que el público conoce de memoria: **la libreta de ahorros** (papel, tinta, fechas en columna, cifras que cuadran) y **el ritmo del 15 y el 30**. La app es primero una app de trabajo (modo Operar): el mundo aporta solo letra, paleta, densidad y una firma. La navegación y los controles son los estándar de Material 3.

## Prohibido

Cristal o desenfoque, degradados, brillos radiales, avatares de colores pastel, una pastilla de estado en cada fila, tarjetas iguales apiladas como estructura, tarjetas dentro de tarjetas, barras de color en un solo lado de una caja, sombras difusas grandes, emoji, controles con forma de iPhone (segmentado iOS, interruptores iOS), texto de menos de 12 sp, gris claro ilegible, etiquetas o «eyebrows» encima de los títulos, anillos de progreso como adorno, papel rayado o sellos como disfraz.

## Paleta (roles de Material 3)

| Rol | Valor | Uso |
|---|---|---|
| Papel (surface / fondo) | `#F4F2EC` | Fondo de todas las pantallas |
| Papel alto (surfaceContainerLow) | `#FBFAF7` | Grupos de filas, hojas inferiores, barra inferior |
| Tinta (onSurface) | `#17201C` | Texto principal (14.9:1 sobre papel) |
| Tinta suave (onSurfaceVariant) | `#56615C` | Texto secundario (5.8:1). Nunca más claro para texto |
| Raya (outlineVariant) | `#D9D4C8` | Líneas finas de 1 px entre filas |
| Contorno (outline) | `#8C8678` | Bordes de controles y de los puestos futuros de la ronda |
| Verde libreta (primary) | `#0E4A38` | Marca, barra superior de Inicio, botones primarios, interruptores, selección |
| Sobre verde (onPrimary) | `#FFFFFF`; texto secundario `#C9E3D6` | Texto sobre la banda verde |
| Verde claro (primaryContainer) | `#DCE8E2` / texto `#0B3528` | Selección de chips y del segmentado |
| Dorado (tertiary) | `#8A5E17` sobre `#F3E6CC` | Solo «el próximo»: el turno que sigue en la ronda |
| Atrasado | `#9E2A1E` sobre `#F6DFDA` | Deuda vencida |
| Pendiente | `#7A5300` sobre `#F2E6C9` | Cuota aún a tiempo |
| Pagado | sin color: ícono de cotejo en tinta y texto en tinta suave | El verde queda para la marca y las acciones |

El color de estado solo aparece donde hay algo que hacer. Lo que ya está bien (pagado, entregado) se escribe en tinta suave, sin pastilla.

## Letra

Una sola familia: **IBM Plex Sans** (OFL), incluida en `assets/fonts/` en 400, 500, 600 y 700. Sus cifras son tabulares de serie, así que los montos y las fechas cuadran en columna. Escala (sp): título de pantalla 28/600 (−0.3) · título de sección 20/600 · encabezado de fila 16/600 · cuerpo 16/400 · secundario 14/400 · botón 15/600 · leyenda 12/500 (mínimo). Montos: «RD$» en 500 al 60 % del tamaño de la cifra, alineado a la base.

## Forma y espacio

- Rejilla de 8. Margen de pantalla 16.
- Sin tarjetas como estructura: las secciones son **grupos de filas** sobre papel alto, con radio 12, sin sombra y separados por raya de 1 px con sangría de 16.
- Filas de 56 a 72 dp. Objetivos táctiles de 48 dp como mínimo.
- Botones con radio 12 (Material: FilledButton, OutlinedButton, TextButton). Chips con radio 8. Hoja inferior con radio 20 arriba.
- Elevación tonal: la barra superior pasa a papel alto al desplazar. Sin sombras decorativas.
- Íconos Material, siempre en su variante *outlined* o *rounded*, de 24 dp.

## Firma: «la ronda»

Los turnos del san dibujados como una fila de **puestos numerados** unidos por una raya, en el orden en que se cobra:

- **Ya recibió:** cuadrado de 28 dp, radio 6, relleno de tinta y número en papel.
- **El próximo:** borde y número en dorado, fondo `#F3E6CC`, con la fecha debajo («15 dic»).
- **Tú:** borde de 2 dp en verde libreta y la palabra «Tú» debajo. Si «tú» también es el próximo, gana el dorado y se mantiene «Tú».
- **Futuro:** borde de 1 dp en contorno y número en tinta suave.

Aparece en Inicio para cada san y arriba de la pestaña Turnos del san. Con 8 a 12 puestos cabe en 358 dp; con más, se desplaza de lado. Tiene una etiqueta accesible: «Ronda: 5 ya recibieron, próximo turno 6 el 15 dic, tu turno es el 7».

La lista de turnos se lee como una libreta: la **fecha en la primera columna** (tabular), luego el número, el nombre y el estado. Una raya con la palabra «Hoy» separa lo que ya pasó de lo que viene, y los turnos ya entregados se pliegan en una sola fila («Turnos 1 a 5 · ya recibieron»).

## Movimiento

Un solo momento con intención: al abrir una pantalla, los puestos de la ronda se llenan de izquierda a derecha (300 ms, salida exponencial, 25 ms entre puestos). Todo lo demás usa las transiciones estándar de Material. Si el sistema pide quitar animaciones, la ronda aparece llena sin animar.

## Voz

Español dominicano sobrio, de tú. Los botones dicen su acción con su objeto («Recordar a los 4 que deben», no «Recordar cuota»). Nada de signos de exclamación de más ni de notas internas en pantalla. Los errores dicen qué pasó y qué hacer.

## Plataformas

Android (APK) y web instalable en iPhone. Material 3 en ambas. En la web, la semántica de accesibilidad se activa al iniciar para que VoiceOver lea la app.
