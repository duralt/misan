# Pantallas del teléfono: nueva organización (0.37.0)

Aprobado por el dueño el 17 dic 2026 con las maquetas de `docs/maquetas/pantallas/` (PNG a 360×800 y su HTML con
las medidas exactas). Todo lo que sale en las maquetas es inventado.

## Para qué

En el teléfono (y en la APK, que usa el mismo diseño) las pantallas gastan espacio y la jerarquía no se ve de un
vistazo. El dueño pidió «mejor estética y organización»; en el san, la zona de abajo ocupa demasiado. El tema
oscuro le gusta menos que el claro: tiene que quedar igual de cuidado.

## Alcance

Solo el diseño de **teléfono** (lo que hoy se ve cuando `esEscritorio(context)` es falso). La computadora no cambia.

1. **Inicio** (`_inicio` en `principal_real.dart`): `inicio-claro.png`, `inicio-oscuro.png`.
2. **Pagos** (pestaña): `pagos-claro.png`.
3. **Pagar mi cuota** (`PantallaPagarReal`): `pagar-claro.png`.
4. **San** (`PantallaSanReal`, `san.dart`, `barra_san_real.dart`): `san-claro.png`, `san-oscuro.png`.
5. **Sanes** y **Perfil** (pestañas): solo la cabecera nueva y, en Sanes, las mismas tarjetas de san de Inicio,
   para que las cuatro pestañas se vean de la misma familia. Su contenido no se reorganiza.

## Reglas

- **No se quita ni se inventa ninguna función.** La maqueta muestra un caso típico; todas las demás filas, estados
  y acciones que hoy existen (Para organizar, Sin terminar, cambio de turno, «Di cómo vas a cobrar», atrasadas,
  cuotas que solo falta confirmar, vacíos, cargando, error con «Reintentar», etc.) siguen, con el estilo nuevo.
- **La barra de abajo sigue con cuatro pestañas** (Inicio, Sanes, Pagos, Perfil). La maqueta dibuja tres por error.
- **Los textos no cambian** salvo donde la maqueta trae otro. Los robots de aceptación (`robots/aceptacion.py`,
  solo lectura) y las pruebas buscan por texto y por semántica: cada texto que cambie o desaparezca se anota en
  `docs/superpowers/specs/2026-12-17-textos-cambiados.md` (antes → ahora, y en qué pantalla).
- **«Te enviaron» en Pagos no confirma con un toque.** Cada fila muestra quién, cuánto y de qué cuota, y un botón
  «Revisar» que abre la revisión de hoy (comprobante, «Me llegó», «No me llegó» con sus confirmaciones). La maqueta
  dice «Me llegó»: no va así, porque confirmar dinero sin ver el comprobante es un riesgo.
- Palabra «comisión», nunca «ganancia». Cada texto se entiende en una lectura.
- Colores solo por `context.col` (todas las paletas). Sin colores sueltos en las pantallas.
- Montos y fechas con cifras tabulares. Objetivos táctiles de 44 px o más. Con letra grande del sistema (1.3×) y a
  320 px de ancho nada se corta ni se sale.
- Accesibilidad igual o mejor que hoy: encabezados con `header: true`, botones con nombre, contraste AA.

## Sistema visual (de las maquetas)

- Cabecera de pestaña sobre el papel, sin banda roja: título en Fraunces (27 px) y una línea de apoyo; en Inicio,
  «Hola,» y el nombre, con la campana de avisos (punto rojo si hay sin leer) en un cuadro de 44 px.
- Tarjetas: fondo `tarjeta`, borde de 1 px `borde`, radio 18. Etiquetas de sección en mayúsculas pequeñas
  (11.5 px, espaciado .09em, color suave) fuera de la tarjeta.
- Una sola cosa grande por pantalla: en Inicio la ficha roja «Te toca» con el monto y «Pagar mi cuota»; en Pagar,
  el monto al centro; en Pagos, los dos números de arriba.
- Píldoras de estado («En marcha», «Armándose», «Cobras RD$…») con fondo tenue y texto del mismo tono.
- San: los datos en fichas pequeñas, un solo bloque «Para empezar faltan N · Aceptaron X de Y» con «Invitar» y
  «Ver quiénes faltan», y abajo una sola fila con «Personas y fechas» y «Empezar el san».
- **Oscuro por capas**: fondo `#17100E`, tarjeta `#221714`, elevado `#2D1F1B`, borde `#3A2A25`, tinta `#F5ECE6`,
  suave `#BBA79D`. Botones llenos en rojo `#C2452D` con texto claro; enlaces y acentos en ámbar `#F2B33D` (el rojo
  como texto sobre fondo oscuro no llega a AA).

## Lo que decide quien programa

Nombres de widgets, cómo repartir el código, qué widgets compartidos crear (cabecera de pestaña, tarjeta, píldora,
etiqueta de sección) y cómo cubrir los estados que la maqueta no dibuja, siguiendo el mismo sistema.

## Hecho cuando

- «Probar rama» pasa completo (todas las pruebas, más las nuevas de estas pantallas a 320, 360 y 412 px, claro y
  oscuro, y con letra 1.3×).
- `pubspec.yaml` en `0.37.0+141`.
- Existe el archivo de textos cambiados (aunque diga «ninguno»).
