# La portada entera en «El rótulo» y en «El calado» (0.45.7)

Maquetas: nada de esto se publica. Desarrollan las direcciones B y C de `../0453-portada-hero/` en toda la página, con el mismo alcance que la A (`../0456-portada-almanaque/`).

- `rotulo.html` y `calado.html`: cada página, en un solo archivo y sin nada de internet.
- `tres-390-arriba.png` y `tres-390-medio.png`: A, B y C lado a lado en celular (primeros 1,700 px y los 1,700 siguientes).
- `rotulo-390.png`, `rotulo-1280.png`, `calado-390.png`, `calado-1280.png`: página completa. `…-390-1.png` a `-6.png`: la de celular en trozos.

## La idea, sección por sección

| Sección | B · El rótulo | C · El calado |
|---|---|---|
| Inicio | Pared pintada con la lista de quién pagó | El muro: diez turnos, su fecha y la leyenda |
| Toca tu turno | Lista de la pared con los diez turnos | Va arriba, en el muro |
| Cambia los datos | La cuenta, en un cuadro blanco | Celdas pegadas, como hiladas |
| ¿Para qué es tu san? | El grito pintado sobre azul petróleo | Letra grande y una fila de bloques con luz |
| ¿Cómo funciona? | Números pintados, unidos por flechas a brocha | El bloque se va encendiendo: 1, 2 y 4 pétalos |
| Lo que hace | La lista del colmado | Muro trabado: ladrillos de texto y bloques |
| Es / no es | Azul petróleo y rojo | Con luz y sin luz |
| ¿Para quién es? | Tres franjas pintadas desde el borde | Tres muros: el centro, tu turno y separados |
| Hoy MiSan es gratis | El letrero de la puerta, «Hoy» y «Más adelante» | Bloque con luz (ahora) y sin luz (más adelante) |
| Preguntas | Lista limpia | Lista limpia |
| Cierre | Vuelve la pared amarilla | Todo el muro con luz |

## Los riesgos anotados en la 0.45.3

- **B, «informal para hablar de dinero»:** lo pintado es solo para títulos. Montos, fechas y estados de pago van en Barlow, con cifras de ancho fijo, en columna y sobre fondo claro. La fecha grande del resultado y la del cierre sí van en letra de rótulo.
- **C, «sus colores necesitan leyenda»:** la leyenda es la última hilada del muro («Ya cobraron», «Tú», «Faltan»). En los bloques, mango = con luz, ciruela = todavía no y rojo = tú. Los bloques rosados junto al vídeo, en computadora, son solo fondo. Las fechas, que no cabían, van debajo de cada bloque.

## Notas

- Funciona: tocar turno, metas, temas, preguntas y la barra de celular (no sale en las capturas). Fijo: los datos de la calculadora, la película y los vídeos.
- Textos: los de `portada/`. Añadidos: la leyenda de C y, en la lista de B, «pagó», «falta», «y 5 más.» y «y 3 más.». La franja de arriba repite tres frases de «es / no es», como en la A.
- La película muestra un cuadro final redibujado; habría que rehacerla. Las carátulas de los vídeos son las reales, con la letra y los colores de hoy.
- Datos de ejemplo: los nombres ya estaban en la portada; que Carlos D. falte por pagar es inventado. Fechas fijas, del 15 de enero al 30 de mayo de 2027.
- En celular miden unos 11,500 px (B) y 11,000 px (C); la A, 10,800.
- Medido de 320 a 1600 px: sin desplazamiento horizontal; zonas táctiles de 44 px en celular y tableta.
- Contraste calculado en los pares principales: texto normal 5.38:1 o más. El rojo con amarillo de B (3.87:1) se usa solo en letra grande.
- Fuentes (OFL): Shrikhand, Lilita One y Barlow en B; Anybody y Hanken Grotesk en C. Licencias en `../0453-portada-hero/licencias/`.
