# La portada entera en «El almanaque» (0.45.6)

Maqueta: nada de esto se publica. Desarrolla la dirección A de `../0453-portada-hero/` en toda la página.

- `almanaque.html`: la página, en un solo archivo y sin nada de internet.
- `almanaque-390.png` y `almanaque-1280.png`: página completa.
- `naranjas-390.png`: el naranja exacto de la app y el recomendado, lado a lado.
- `almanaque-390-1.png` a `-6.png`: la de celular en trozos. `actual-390-1.png` a `-6.png`: la portada de hoy, igual.

## La idea, sección por sección

| Sección | Cómo lleva el almanaque |
|---|---|
| Inicio | El taco: tu fecha es la hoja de hoy; los turnos se tocan, con su fecha |
| Cambia los datos de tu san | El san se ve en sus meses: recuadro = ya cobraron, naranja = tú, oscuro = faltan |
| ¿Para qué es tu san? | Solo letra grande: es un descanso |
| ¿Cómo funciona? | Tres hojas del taco; en cada paso se ha arrancado una más |
| Lo que hace | Lista; «Las fechas» enseña las dos quincenas, el 15 y el 30 |
| Es / no es | Hoja clara y hoja oscura |
| Hoy MiSan es gratis | «Hoy» es la hoja de hoy y «Más adelante», la que viene debajo |
| Preguntas | Lista limpia, sin adornos |
| Cierre | El papel se arranca y vuelve el naranja |

El naranja llena el fondo solo arriba y al cierre. En medio, papel y crema, con naranja en acentos.

## Color

El dueño eligió la A, pero en naranja como la app, no en rojo. Todo sale de Flamboyán claro (`lib/tema.dart`) menos el naranja de marca, que va un punto más vivo.

| Uso | Valor | En la app |
|---|---|---|
| Naranja de marca | `#BF4417` | derivado de `primario` `#A8341F` y `bandaA` `#B83A22` |
| Papel | `#FFFCFA` | `tarjeta` |
| Crema de fondo | `#F7F2EE` | `superficie` |
| Tinta (botones, franjas, pie) | `#241612` | `tinta` |
| Texto secundario | `#6E5148` | `tintaSuave` |
| Rayas | `#EAD9CF` | `borde` |
| Puesto de acento en el símbolo | `#F2B33D` | `acento` |

¿Por qué no el exacto? `#A8341F` en una superficie tan grande se sigue viendo rojo ladrillo. `#BF4417` gira el tono de 9° a 16° y conserva el contraste: 5.18:1 con blanco, 5.07:1 con el papel y 4.66:1 sobre la crema. Se cambia en un solo sitio: `--naranja`.

## Notas

- Funciona: tocar turno, metas, temas, preguntas y la barra de celular (no sale en las capturas). Fijo: los datos de la calculadora, la película y los vídeos.
- La película muestra un cuadro final redibujado; si se elige esta dirección habría que rehacerla. Las carátulas de los vídeos son las reales y conservan la letra y los colores de hoy.
- Textos: los de `portada/`. La franja oscura de arriba repite tres frases de «es / no es», como en la 0.45.3. «Tu turno es de…» y «Antes que tú cobran…» bajan junto a los meses. Los avisos que solo salen con la película en marcha no se ven.
- Fechas de ejemplo fijas: del 15 de enero al 30 de mayo de 2027.
- En celular la página mide unos 10,800 px; la actual, 9,300. La diferencia son sobre todo los meses y la franja oscura.
- Medido de 320 a 1600 px: sin desplazamiento horizontal y zonas táctiles de 44 px o más.
- Fuentes: Sofia Sans y Sofia Sans Extra Condensed (OFL); licencias en `../0453-portada-hero/licencias/`.
