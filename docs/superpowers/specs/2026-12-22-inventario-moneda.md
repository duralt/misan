# MiSan: inventario de la suposición «el dinero es en pesos»

Rama main, commit `075e03d` (0.43.0). Solo lectura. «Vigente» = última definición de cada función SQL aplicando las migraciones en orden (análisis de texto, no contra una base viva).

## (a) Resumen

| Capa | Números clave |
|---|---|
| App `lib/` | **364** llamadas a `rd(`/`rdReal(` en **43 archivos**; **7** dibujos de `MontoRD` contando su constructor (6 usos); **53** líneas de código con «RD$» a mano (27 son el ejemplo de `importar.dart`), más 64 en comentarios |
| Base | 2 sobrecargas de `public.rd`; **20 llamadas en 13 funciones vigentes**; **4 líneas** vigentes con «RD$» a mano en 3 funciones |
| Avisos WhatsApp | 5 plantillas; **ninguna lleva «RD$» fijo**: el importe llega en `{{monto}}` |
| Admin | 1 formateador `dinero()` (3 usos) + 1 línea de encuesta con «RD$» |
| Portada | `index.html`: 19 «RD$» en 17 líneas; `encuesta/index.html`: 9 en 2 líneas |
| Pruebas | `test/` 79 archivos / 535 apariciones; `supabase/tests` 14 / 60; `robots` 4 / 115; `admin/pruebas` 1 / 9; `servicios/avisos/pruebas` 2 / 4. **Total: 100 archivos, 723 apariciones** |

No existe ninguna columna de moneda para el san. No encontrado: `rdCorto`, formateo con decimales, `NumberFormat`, «DOP».

## (b.1) App

### Formateadores
| Qué | Dónde |
|---|---|
| `String miles(int valor)` (comas, sin símbolo) | `lib/datos.dart:762` |
| `String rd(int valor) => 'RD\$${miles(valor)}'` | `lib/datos.dart:773` |
| `String rdReal(int? v)` («—» si nulo) | `lib/pantallas/real/pagos_real.dart:2285` |
| `montoPegado()`: pone espacio duro solo delante de `' RD$'` | `lib/datos.dart:814` |
| `MontoRD` (widget, «RD$» al 60 %) | `lib/widgets/monto.dart:11`, símbolo en `:33` |
| `DesgloseCobro._sinRD` (usa `miles`, dice «pesos») | `lib/datos.dart:1425`, frase en `:1418` |

`MontoRD` se usa en: `pagar.dart:395`, `widgets/captura.dart:91`, `san.dart:288` y `:592`, `pagos.dart:20`, `validar.dart:729`.

### Llamadas por archivo (25 mayores; los otros 18 suman 36)
| n | archivo | n | archivo |
|--:|---|--:|---|
|48|datos.dart|8|pantallas/barrio.dart|
|47|pantallas/real/pagos_real.dart|8|pantallas/real/pagos_escritorio.dart|
|29|pantallas/real/invitacion_real.dart|7|pantallas/estado_cuenta.dart|
|27|pantallas/numeros.dart|7|pantallas/san.dart|
|14|pantallas/detalle_cobro.dart|7|pantallas/armar.dart|
|14|pantallas/nuevo.dart|7|pantallas/calculadora.dart|
|12|libro.dart|6|real/pagos_reales.dart|
|12|salidas.dart|6|pantallas/pagos.dart|
|10|real/mensajes.dart|6|pantallas/real/cuadre_real.dart|
|10|pantallas/invitacion.dart|5|real/detalle_cobro.dart|
|10|pantallas/real/division_real.dart|5|pantallas/importar.dart|
|9|pantallas/validar.dart|5|pantallas/real/salida_real.dart|
|9|pantallas/inicio.dart| | |

Hay pantallas de demostración (`lib/pantallas/*` con datos inventados) y conectadas (`lib/pantallas/real/*`); comparten `datos.dart`.

### «RD$» escrito a mano (todas las líneas de código)
| Archivo:línea | Qué es |
|---|---|
| `ayudas.dart:22, 30, 42, 85` | ejemplos de ayuda |
| `ayudas.dart:128` | precio Plus RD$199 |
| `datos.dart:773, 814` | formateador y `montoPegado` |
| `datos.dart:4969, 4971, 4973, 8318, 8327` | mensajes y avisos de demostración |
| `pantallas/apariencia.dart:145` | muestra de letra «RD$20,000» |
| `pantallas/calculadora.dart:74` | **lógica**: `valor.startsWith('RD\$')` decide si es dinero |
| `pantallas/calculadora.dart:204` | campo «Cuota por número en RD$» |
| `pantallas/importar.dart:56-82` | lista de ejemplo pegada (27 líneas) |
| `pantallas/importar.dart:421` | campo «Valor del número (RD$)» |
| `pantallas/nuevo.dart:2105` | campo «Cada número paga (RD$)» / «Cuota en RD$» |
| `pantallas/nuevo.dart:2113` | «Montos sugeridos»: RD$500, 1,000, 2,000, 5,000 |
| `pantallas/perfil.dart:125`, `pantallas/plus.dart:62`, `widgets/plus.dart:77` | precio Plus |
| `pantallas/real/whatsapp_bloque.dart:292` | vista previa del WhatsApp |
| `pantallas/reglas.dart:92, 93, 99` | ejemplos de reglas |
| `widgets/monto.dart:33` | símbolo de `MontoRD` |

### «peso/pesos» escrito a mano (textos visibles o nombres)
- `calculadora.dart:33` «Pon la cuota por número, en pesos.»
- `datos.dart:1418` «Te llegan N pesos. Los demás te pagan N…» (lector de pantalla)
- `real/pagos_reales.dart:600` `textoMontoEntero` «Escribe el monto en pesos enteros, sin centavos.» (función `montoEnPesos`, `:594`)
- `pantallas/real/division_real.dart:40` «…no da pesos enteros…»

### Campos de entrada de dinero
`nuevo.dart` (`_campoGrande`, `:1515`, solo dígitos), `calculadora.dart:195-204`, `importar.dart:420-421`. Los montos de pago se validan con `montoEnPesos` (solo enteros).

### Modelo de datos (dónde guardar la moneda)
- `class San` `datos.dart:1036` (campo `cuota` en `:1041/1096`); `class SanNuevo` `datos.dart:388` (`cuota` `:498`). Ahí iría `moneda`.
- `ContextoDivision` `datos.dart:2664` (`cuotaNumero`) necesita la moneda para quien no es miembro.
- `real/sanes_reales.dart:16-18` `columnasSanes` (lista explícita de columnas: añadir `moneda`); construcción del `San` hacia `:189-215`; `BorradorReal` `:450` (`cuota` `:533`).
- `real/acciones_reales.dart:34-75` `datosDeCrear` (mapa que va a `crear_san`): añadir `'moneda'`.
- Guardado local de lo sin terminar: `nuevo.dart:467` y `:547` (`'cuota'`), `sin_terminar.dart`.
- Enlace de la portada: `pantallas/real/rutas_real.dart:47-68` `#/nuevo?cuota=…` sin moneda (acepta 1 a 7 dígitos).

### «Nuevo san» (`pantallas/nuevo.dart`)
Orden de preguntas (`_lista`, `:1260`; `_ordenCompleto`, `:1281`): nombre → modalidad → **cuota** → frecuencia → primer pago → cuántas → … Lo natural: una pregunta nueva `_Q.moneda` justo antes de `_Q.cuota`, o un selector RD$/US$ dentro de `_Q.cuota` (`:2096-2122`). Además: resumen `:1655, :2657, :3115`, edición `:2912`, entrada desde Excel/calculadora (solo pregunta lo que falta: hay que decidir el valor por defecto).

### Sumas entre varios sanes (mezclarían monedas)
| Dónde | Qué |
|---|---|
| `pantallas/real/pagos_real.dart:165` `resumenDePagosReal().total` | suma `porMandar` de todas las cuotas de todos los sanes |
| se muestra en `pagos_real.dart:205` (fila) y `:353`→`:380` (resumen del teléfono) | «N cuotas por pagar · RD$X» |
| `pantallas/real/principal_real.dart:662` y `:806` | ficha «TE TOCA» con ese total |
| `principal_real.dart:1033` | ficha «cuotas por pagar» de computadora, `rd(r.total)` |

Las demás sumas vistas (ganancia, detalle de cobro, exportar, deudas de antes, cuadre) son por san.

### Exportaciones y compartir
| Salida | Archivo | Símbolo |
|---|---|---|
| CSV/XLSX del san | `excel.dart:740-800` (`filasDeSan`) | sin símbolo; encabezados «Paga por fecha», «Cobra en total» no dicen moneda |
| XLSX del modo real | `real/exportar_real.dart:70-150`, `xlsx/escribir_xlsx.dart:31` | celdas numéricas sin símbolo ni formato de moneda |
| Libro (historial/tabla) | `libro.dart:748-775, 860-950` | `rd()` en frases |
| Estado de cuenta | `pantallas/estado_cuenta.dart:212-350` | `rd()` |
| Recibo | `real/recibo.dart:67` | `rd()` |
| Importar Excel | `excel.dart` ~`:541` (`entero`) | quita todo lo que no es dígito: acepta «US$ 100» sin comprobar la moneda |
| PDF / imagen para compartir | **no encontrado** (ni `toImage`/`RepaintBoundary` ni paquete de PDF) |

### Mensajes de WhatsApp que arma la app
`real/mensajes.dart:23, 56-59, 71, 103-104, 119-121, 220`; `pantallas/hoja_recordar.dart:94`; `pantallas/invitar.dart:885`. Todos usan `rd()`.

## (b.2) Base de datos

### `public.rd` — `migrations/20261207150000_avisos_claros.sql:13-18`
`rd(integer)` y `rd(numeric)` (redondea): `'RD$' || to_char(…, 'FM999,999,999,990')`.

### Funciones vigentes que la llaman (20 llamadas, 13 funciones)
| Función | Migración (20261…) | n | Aviso |
|---|---|--:|---|
| `anotar_pago_por` | 207150000:88 | 1 | pago_enviado |
| `cambiar_san` | 207150000:324 | 1 | cuota_cambiada |
| `cubrir_cuota` | 207150000:448 | 2 | pago_enviado, cuota_cubierta |
| `devolver_cubierta` | 207150000:514 | 1 | pago_enviado |
| `revisar_pago` | 207150000:1368 | 3 | pago_revisado |
| `recordar_pago` | 207180000:147 | 1 | recordatorio |
| `enviar_ganancia` | 207200000:190 | 1 | pago_enviado |
| `pagar_devolucion` | 207150000:865 | 1 | pago_enviado |
| `pagar_devolucion_division` | 209500000:143 | 1 | pago_enviado |
| `enviar_pago` | 210100000:121 | 1 | pago_enviado |
| `encolar_avisos_vispera` | 214190000:438 (líneas 465, 482) | 2 | variable `monto` de WhatsApp |
| `trg_wa_pago` | 218060000:718 (736, 743, 751) | 3 | variable `monto` de WhatsApp |
| `editar_san` | 223010000:279 (422) | 2 | «la cuota pasó de … a …» |

En todas hay un san accesible, así que se puede pasar la moneda a `rd(monto, moneda)`.

### «RD$» a mano en SQL vigente
- `enviar_pago` `20261210100000_textos_pulido.sql:189` y `:195`
- `pagar_devolucion` `20261207150000_avisos_claros.sql:897`
- `pagar_devolucion_division` `20261209500000_division_lecturas.sql:168`

(53 apariciones en 16 migraciones en total; el resto son definiciones sustituidas, comentarios o encuesta.)

### Columnas de dinero (todas `integer`, unidades enteras)
| Columna | Dónde |
|---|---|
| `sanes.cuota` (`> 0`) | `20261204120000_esquema.sql:51` → aquí iría `sanes.moneda text not null default 'DOP'` con `check` |
| `sanes.ganancia` | `:55` (la app pone 0) |
| `sanes.ganancia_pct` smallint 0–10 | `20261205180000_reglas_dic5.sql:46-47` |
| `pagos.monto` | `esquema.sql:117` |
| `plantillas.cuota` | `esquema.sql:225` (no encontré uso en `lib/`) |
| `cubiertas.monto` | `20261206130000_salidas_cuadre.sql:34` |

No hay columnas de cobro de comisión aparte: la comisión es un pago tipo `ganancia`.

### Avisos
`public.aviso(persona, tipo, texto, datos)` (`20261204120200_funciones.sql:76`) guarda el **texto ya armado** en `notificaciones.texto`. Los guardados quedan como están (todos son de pesos, así que siguen siendo correctos). La cola de WhatsApp guarda el `monto` ya formateado.

### Funciones que devuelven importes a la app (números, no texto)
`cuotas_trozos`, `cuotas_por_pagar`, `mis_pagos_de_fecha`, `detalle_de_cobro`, `pagos_por_confirmar`, `lo_que_te_llega`, `cuadre_calculo`/`cuadre_san`/`mi_cuadre`, `cuenta_de_salida`, `cuenta_de_division`, `ver_salidas`, `divisiones_vista`, `mis_divisiones`, `ver_division`, `ver_invitacion`; admin: `admin_sanes`, `admin_san` (devuelven `cuota`).
- Las que sirven a quien **aún no es miembro** tienen que devolver la moneda: `ver_invitacion` (`20261211110000:601`), `ver_division` (`20261210110000:11`), y `mis_divisiones`/`divisiones_vista`. Cambiar las columnas de un `returns table` obliga a `drop` + `create` y volver a dar permisos.
- Ninguna devuelve importes formateados, salvo dentro de textos de aviso y errores.
- No encontré ninguna que sume dinero de varios sanes.

### Lógica que depende de enteros
| Regla | Dónde |
|---|---|
| Con medio número, lo que paga cada número es par | `revisar_san` `20261223010000:81-83`; `cambiar_san` `207150000:343-345`; `cambiar_cupo` `209100000:149-150`; app `nuevo.dart:1375` |
| La mitad de la cuota tiene que dar entero | `pedir_division` `210170000:437-438`; app `datos.dart:2713` (comentario) |
| «La cuenta no da pesos enteros» | `a_pesos()` `205150000:71-74`, `anotar_pago_por:130`, `cubrir_cuota:493`, `heredar_cuotas:774`, `partes_division:671` |
| Comisión = piso del % | app `datos.dart:469, 1117, 2847, 3694`; base `floor(…*pct/100)` en `ver_invitacion` y `sin_la_app.sql:605` |

El nombre `a_pesos` y los mensajes dicen «pesos»; la aritmética sirve igual para dólares enteros.

## (b.3) Servicio de WhatsApp (`servicios/avisos/`)
`plantillas.json`: 5 cuerpos, líneas 8, 16, 24, 32, 40, todos con `{{monto}}` sin símbolo fijo. «RD$ 1,500»/«RD$ 15,000» aparecen solo en `ejemplos` (líneas 9, 17, 25, 33, 41; el ejemplo lleva espacio y el real no). `avisos.py:325-337` envía los datos tal cual como parámetros (`_limpiar_parametro`, `:309`). **No hace falta volver a aprobar plantillas** (a confirmar en el administrador de Meta que lo aprobado coincide con el JSON; no lo verifiqué contra Meta). `alta_plantillas.py:94` sube `cuerpo`.

## (b.4) Admin y portada
**Admin (`admin/admin.js`)**: `dinero(n)` `:108` (antepone «RD$»); usos `:1015` (lista de sanes, columna Cuota), `:1146` (ficha), `:2026` (precio de encuesta, sigue en pesos). `:1008` ordena por `cuota` (mezclaría monedas). `:1950` rangos de cuota de la encuesta en RD$. `:1951` la encuesta ya pregunta «¿En qué moneda?» (Pesos/Dólares/Las dos): mirar esas respuestas. `:1512` usa US$ para el costo de WhatsApp (otra cosa). SQL: `admin_sanes`/`admin_san` deben devolver `moneda`.

**Portada** (puede seguir en pesos): `index.html` líneas 20 (og:image:alt), 872 y 901 (calculadora), 923-931 (chips RD$500-5,000 y «Otro monto»), 1006, 1138, 1189, 1388, 1412, 1483, 1637, 1788 (demos, película y script de la calculadora); «en pesos» `:931, :1412, :1812`; límite 1 a 9,999,999. `encuesta/index.html` 9 apariciones; `portada/LEEME.md` 4. Las imágenes y videos no los revisé.

## (b.5) Pruebas y robots
| Carpeta | Archivos con «RD$» | Apariciones (líneas) | Mayores |
|---|--:|--:|---|
| `test/` | 79 | 535 (427) | widget_test 38, libro_0164 19, piloto_0227 15, arreglos_0157 15, mensajes 14, arreglos_0160 14 |
| `supabase/tests/` | 14 | 60 (54) | 150_salidas_cuadre 13, 233 8, 214 8, 160 7 |
| `robots/` | 4 | 115 (63) | aceptacion.py 55 |
| `admin/pruebas` | 1 | 9 (5) | probar.py |
| `servicios/avisos/pruebas` | 2 | 4 (4) | test_avisos 3 |

No encontré ayudas de prueba que construyan importes formateados: van literales. 32 llamadas a `rd(` en 9 archivos de `test/`. Además `portada/encuesta/probar.py` tiene 9. Si los sanes en pesos se ven igual que hoy, estas pruebas no deberían cambiar; hacen falta pruebas nuevas en US$.

## (b.6) Reglas ligadas al peso
- **Mínimo de cuota**: `> 0`. **Máximo**: no hay en la base (solo el tipo entero); portada 9,999,999; enlace `#/nuevo` 7 dígitos.
- **Comisión**: 0 a 10 %, redondeada hacia abajo a unidad entera (en US$ el piso pesa más: 5 % de US$50 = US$2, no 2.50).
- **Plus «RD$199 al mes por san»**: texto en `ayudas.dart:128`, `plus.dart:62`, `widgets/plus.dart:77`, `perfil.dart:125`. Existe la tabla `planes_plus` (`esquema.sql:162`, activo/desde/hasta/proveedor/referencia, sin importe). No encontré pasarela de pago ni cobro. Es el precio del servicio, no dinero del san: se queda en RD$.
- **Montos sugeridos**: 500/1,000/2,000/5,000 no sirven en US$ (p. ej. 20/50/100/200).
- **Encuesta**: precios 125/150/199 en `check` de la base; no afecta.

## (c) Puntos delicados
1. **Totales entre sanes** («Te toca», «N cuotas por pagar · total»): con dos monedas hay que mostrar dos cifras; no basta cambiar el símbolo.
2. **Apps ya instaladas**: piden columnas explícitas, ignorarían `moneda` y mostrarían un san en US$ como RD$. No encontré mecanismo de versión mínima obligatoria (solo el aviso de «hay versión nueva»). También la app vieja seguiría creando en DOP (bien, si hay `default`).
3. **Avisos y WhatsApp se arman en el servidor**: `public.rd` necesita la moneda en sus 20 llamadas más las 4 líneas a mano; si se olvida una, sale «RD$» en un san en dólares. Conviene no dejar valor por defecto en la nueva firma.
4. **`montoPegado` y `calculadora.dart:74`** reconocen literalmente «RD$».
5. **Volumen mecánico en la app**: 364 llamadas; `rd()` no sabe de qué san es. Muchas están en funciones que solo reciben un `int` (mensajes, `salidas.dart`, `libro.dart`, divisiones, pantallas de pagos con `PagoReal` que solo lleva `fechaId`): habrá que pasar la moneda o el san. Un parámetro obligatorio deja que el compilador encuentre todo; una variable global «moneda actual» es arriesgada en pantallas que mezclan sanes.
6. **Enteros**: sin centavos. Las reglas de «par» y «la cuenta no da enteros» se notan mucho más con montos pequeños en US$.
7. **Exportaciones sin símbolo**: un XLSX en dólares no diría que son dólares.
8. **Divisiones e invitaciones**: las ve gente que aún no es miembro; la moneda tiene que venir en el RPC (drop/create).

## (d) Preguntas abiertas para el diseño
1. ¿Se puede cambiar la moneda con «Editar san»? ¿Solo mientras nadie más haya entrado y no haya pagos?
2. En «Te toca» con sanes de ambas monedas, ¿dos cifras («RD$4,000 · US$100») o una ficha por moneda?
3. ¿US$ solo en enteros, como hoy, o con centavos? (Recomendación: enteros.)
4. ¿Pregunta propia antes de la cuota o selector dentro de la pregunta de la cuota, con RD$ marcado de entrada?
5. ¿Qué montos sugeridos en US$ (20/50/100/200)?
6. ¿La calculadora suelta de la app (y la de la portada) ofrece US$ y pasa `moneda` en el enlace `#/nuevo`?
7. ¿Cómo tratar las apps viejas al crear el primer san en US$ (forzar actualización, o no dejarlas entrar a ese san)?
8. ¿Qué se muestra: «US$» siempre como prefijo, y los sanes actuales quedan todos en DOP sin preguntar?

## (e) Tamaño estimado
| Capa | Tamaño | Por qué |
|---|---|---|
| App | **Grande** | 364 llamadas en 43 archivos, modelo, «Nuevo san»/editar y totales entre sanes |
| Base | **Mediano** | una columna y `rd`, pero reescribir ~13 funciones y varios RPC con `drop`/`create` |
| WhatsApp | **Pequeño** | el importe ya llega como variable; quizá solo ejemplos y una prueba |
| Admin | **Pequeño** | `dinero()` y 2 RPC |
| Portada | **Nada/pequeño** | puede seguir en pesos |
| Pruebas | **Mediano** | lo existente en DOP debería pasar sin cambios; hay que escribir casos en US$ por capa |
