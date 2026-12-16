# MiSan en computadora · plan técnico

Fuente: `/home/claude/lienzo/PLAN-APP.md` (aprobado 16 dic 2026) y `docs/relevo/2026-12-16-app-en-escritorio.md`.
Rama `trabajo/escritorio-app`. Solo `lib/`, `test/` y este archivo.

## Criterio único

- `lib/widgets/marco_escritorio.dart`:
  - `const double anchoEscritorio = 1024`, `anchoRiel = 248`, `anchoMaximoTrabajo = 1120`.
  - `bool esEscritorio(BuildContext)`: verdadero solo dentro del marco (lo marca un `InheritedWidget`).
    El marco decide con el ancho de la VENTANA real; nadie más compara anchos.
  - `MarcoApp` (sustituye a `ColumnaCentrada` en el `builder` de `MaterialApp`): por debajo de 1024, o en la
    maqueta (sin `modoReal`), devuelve `ColumnaCentrada` tal cual hoy. Desde 1024 en el modo real:
    `Row(riel 248 | área de trabajo)`, con `MediaQuery` del ancho del área. El riel solo sale con sesión y
    fuera de las pantallas de marca (entrar, registro, `/u/…`, `/d/…`).
  - `RielEscritorio`: logo, Inicio · Sanes · Pagos · Perfil (mismos iconos y rutas que `BarraPestanas`),
    «Nuevo san», «Unirme con un código» y la persona (abre Perfil).
  - `pestanaPrincipal` (`ValueNotifier<int>`) + `irAPestana(int)`: el riel vuelve a la pantalla principal
    (o la abre) y cambia de pestaña sin recargar.
  - `ColumnaDeTrabajo`: en escritorio, columna de 640 centrada (reusa `ColumnaCentrada`); fuera, nada.
- `main.dart`: cada ruta del modo real se envuelve en `AreaDeRuta(ancha: …)`. Anchas: las pestañas
  principales (cada pestaña decide por dentro) y, desde E3, `/san/<id>`. Las demás, columna de 640.

## Por qué la maqueta no lleva marco

`test/arreglos_0156_test.dart` fija la columna centrada a 1100 px en la maqueta, y app.misan.do es el modo
real. El marco solo aplica con `modoReal`.

## Etapas y pruebas

- E1 Marco · `test/escritorio_marco_test.dart`: riel y sin barra a 1280×800; sin riel a 390×844 y 800×900;
  el riel cambia de pestaña y vuelve desde un san; sin sesión no hay riel.
  `principal_real_test.dart` (1280×800) navega por el riel o por la barra: en escritorio ya no hay barra.
- E2 Inicio (`principal_real.dart`, `InicioEscritorio`): encabezado con fecha, «Hola», Calculadora y avisos;
  «Te toca» en tarjetas; «Para organizar»; «Tus sanes» en rejilla. Prueba a 1280×800 sin desbordes.
- E3 Un san por dentro (`numeros.dart`): dos columnas (cobros y este mes | miembros). Prueba a 1280×800.
- E4 Pagos: lista ancha + panel «Pagar mi cuota» al lado. Prueba a 1280×800.
- E5 Repaso: 1024, 1440, 1920 (tope 1120), nombres largos, san de 4 y de 20, listas vacías.

## Avance

- E0 cerrada.
- E1 cerrada (verde). Nota: la barrera de cada ruta (BlockSemantics) tapaba el riel para el lector de pantalla;
  el área de trabajo es ahora su propio contenedor de semántica.
- E2 cerrada (verde): `_inicioEscritorio` en `principal_real.dart`; pruebas en `test/escritorio_pantallas_test.dart`.
- E3 cerrada (verde): `_escritorio` y `_cabecera` en `numeros.dart`; `/san/<id>` es ruta ancha; `san_real.dart` deja
  cargando/error/cobro obligatorio en la columna.
- E4 cerrada (verde): `_pagosEscritorio` en `principal_real.dart` («Para ahora» | «Más adelante» + «Ya pagados»).
- E5 cerrada (verde, 1936 pruebas): pruebas a 1024, 1440 y 1920, nombres largos, san de 20, vacíos. Por debajo de 900 px de contenido
  (ventanas cerca de 1024) Inicio y Pagos apilan sus dos columnas; el san mantiene cada columna ≥ 360.
- E6a cerrada (verde, 1938 pruebas): un san como `2-san.png`. `LineaDeCobros` (`lib/widgets/linea_cobros.dart`) con
  leyenda; cada puesto abre la tarjeta de su fecha (`_FilaFecha` de siempre) en un diálogo. Compartido con el teléfono:
  `estadoDeFecha`, `_lineaPrecio`, `_sinFechas`, `_accesosDelSan`, `_textoParticipantes`, `elegirEnMenuSan`;
  `CuotasDeFechaReal` y Miembros con `incrustada`. Cuadre y Excel salen como botones (y no se repiten en el menú).
- E6b cerrada (verde): Pagos como `3-pagos.png` (`lib/pantallas/real/pagos_escritorio.dart`): tabla con «Para ahora», «Más adelante»
  y «Ya pagados» y panel con `PantallaPagarReal(enPanel: true)`. Compartido: `cuotasParaAhoraReal`,
  `masAdelanteReal`, `estadoDeMiCuota`, `quienCobraReal`, `comprobanteEnviadoReal`; `filasDePagosReal(sinCuotas:)`.
- E6c cerrada (verde, 1939 pruebas): Inicio como `1-inicio.png`: «Te toca» en fichas (`FichaTeToca`, `lib/widgets/ficha_te_toca.dart`) con la
  cifra grande, de `resumenDePagosReal()` (el mismo resumen de las filas del teléfono) y `misInvitaciones`; cada ficha
  lleva a donde lleva su fila. Lo demás de «Te toca» (salidas, cubiertas, divisiones, cómo cobrar, borradores) va en
  tarjetas con sus filas de siempre (`_teToca(escritorio: true)`).
- Revisión (verde, 1945 pruebas): `MarcoApp` y `ColumnaDeTrabajo` mudan su contenido con una `GlobalKey` al cruzar
  1024 (no se pierde la ruta ni lo escrito); la columna del monto mide la cifra más larga (`anchoDeLaColumnaMonto`);
  el encabezado del san baja sus tarjetas si al nombre le quedarían menos de 360 px; `CuotaReal.montoAPagar`,
  `montoQueTeLlega`, `textoPagosPorConfirmar` y `queDePagosPorConfirmar` como única fuente.

## Fuera de esta versión

- La maqueta (sin `modoReal`) no lleva marco: sigue en la columna de 640 (lo fija `arreglos_0156_test.dart`).
- Este mes y Miembros usan las filas de hoy (sin los avatares de la maqueta en las cuotas). «Tus sanes» usa la
  tarjeta de hoy con su ronda (no los cuadritos vacíos de un san que se está armando).
- Faltan las capturas en 1440, 1024 y 390 (no hay Flutter en esta máquina).
