# La portada entera en «El almanaque» (0.45.6)

Maqueta: nada de esto se publica. Desarrolla la dirección A de `../0453-portada-hero/` en toda la página.

- `almanaque.html`: la página, en un solo archivo y sin nada de internet.
- `almanaque-390.png` y `almanaque-1280.png`: página completa.
- `almanaque-390-1.png` a `-6.png`: la de celular en trozos. `actual-390-1.png` a `-6.png`: la portada de hoy, igual.

## La idea, sección por sección

| Sección | Cómo lleva el almanaque |
|---|---|
| Inicio | El taco: tu fecha es la hoja de hoy; los turnos se tocan, con su fecha |
| Cambia los datos de tu san | El san se ve en sus meses: recuadro = ya cobraron, rojo = tú, negro = faltan |
| ¿Para qué es tu san? | Solo letra grande: es un descanso |
| ¿Cómo funciona? | Tres hojas del taco; en cada paso se ha arrancado una más |
| Lo que hace | Lista; «Las fechas» enseña las dos quincenas, el 15 y el 30 |
| Es / no es | Hoja blanca y hoja negra |
| Hoy MiSan es gratis | «Hoy» es la hoja de hoy y «Más adelante», la que viene debajo |
| Preguntas | Lista limpia, sin adornos |
| Cierre | El papel se arranca y vuelve el rojo |

El rojo llena el fondo solo arriba y al cierre. En medio, blanco y gris `#F3F1F1`, con rojo en acentos.

## Notas

- Funciona: tocar turno, metas, temas, preguntas y la barra de celular (no sale en las capturas). Fijo: los datos de la calculadora, la película y los vídeos.
- La película muestra un cuadro final redibujado; si se elige esta dirección habría que rehacerla. Las carátulas de los vídeos son las reales y conservan la letra y los colores de hoy.
- Textos: los de `portada/`. La franja negra de arriba repite tres frases de «es / no es», como en la 0.45.3. «Tu turno es de…» y «Antes que tú cobran…» bajan junto a los meses. Los avisos que solo salen con la película en marcha no se ven.
- Fechas de ejemplo fijas: del 15 de enero al 30 de mayo de 2027.
- En celular la página mide unos 10,800 px; la actual, 9,300. La diferencia son sobre todo los meses y la franja negra.
- Medido de 320 a 1600 px: sin desplazamiento horizontal y zonas táctiles de 44 px o más.
- Fuentes: Sofia Sans y Sofia Sans Extra Condensed (OFL); licencias en `../0453-portada-hero/licencias/`.
