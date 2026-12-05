# MiSan

MiSan es una app para organizar sanes dominicanos: cuotas, turnos y recordatorios. Por ahora es una maqueta con datos de prueba.

**Probarla:** https://duralt.github.io/misan/

## Instalarla en el teléfono

- **iPhone:** abre el enlace en Safari → Compartir → «Agregar a pantalla de inicio».
- **Android:** abre el enlace en Chrome → menú → «Instalar app» o «Agregar a pantalla principal».

## Compilar en local

```
flutter pub get
flutter build web --base-href /misan/
flutter build apk
```

## Rutas de la maqueta (0.4)

Entrada: `/` (pantalla de carga con la ronda llenándose, luego pasa a `/bienvenida`). No se guarda sesión: cada vez que se abre o se recarga, empieza por la entrada. Todas las rutas directas siguen funcionando para saltar a cualquier pantalla.
Entrar con cuenta (sin contraseñas: número, código y PIN): `/entrar`, `/entrar/codigo`, `/entrar/pin`, y `/entrar/pin-nuevo` para «¿Olvidaste tu PIN?» (últimos 4 dígitos de la cédula de muestra: `5673`).
Inicio y pestañas: `/inicio`, `/sanes`, `/pagos`, `/perfil`.
Sanes: `/san/oficina`, `/san/familiar`, `/san/primas`, `/san/barrio` (se rifa en cada entrega: próxima entrega, quién falta por cobrar y ya cobraron; la rifa con la app y la del papelito son hojas), `/san/contabilidad` (por números: pestañas Cobros, Este mes y Miembros; también `/san/contabilidad/mes` y `/san/contabilidad/miembros`), `/proximo` (preparar el próximo san; sin argumentos, el de Contabilidad), `/importar` (traer un san desde Excel, pegando o subiendo un CSV), `/asignar` (la organizadora asigna los números del «San de la cooperativa», que está en formación; con un `San` en los argumentos abre ese), `/cuotas`, `/cambio`, `/orden`, `/miembro`, `/estado`.
Pagos (0.7.2: con los 4 sanes; Inicio y Pagos salen de la misma lista): `/validar`, `/pagar`, `/cuenta`, `/recordatorios`, `/avisos`, `/notificaciones`.
Apariencia (0.7): `/apariencia`, también desde Perfil. Se elige entre 7 colores (Flamboyán es el de la marca y el de por defecto; «Ámbar de noche» es solo oscuro) y el modo Claro, Oscuro o Como el teléfono. La elección se guarda en el teléfono (localStorage en la web) y se lee al abrir. Las pantallas de antes de entrar siempre se ven en la marca.
Crear e invitar: `/nuevo` (3 pasos), `/invitar`, `/invitacion`, `/unirme`, `/u/K7M2QX9P` (el enlace; `/u/R9T4ALMC` es la invitación a un san por números donde cada quien escoge; `/u/coop` es la del «San de la cooperativa», donde la organizadora ya te apartó 5 números; un código que empieza con `APRO` es de un san donde se aprueba a cada persona).
Registro: `/bienvenida`, `/registro/telefono`, `/registro/codigo`, `/registro/datos`, `/registro/cuenta`, `/registro/terminos`, `/registro/seguridad`.
Seguridad y textos: `/bloqueo`, `/terminos`.

Modalidad «por números»: cada persona lleva varios números y en una misma fecha cobran varias. `repartirCobros` (en `lib/datos.dart`) arma las fechas con la clave del sorteo (`CONTA-2026` en el San de Contabilidad) y `planDePagos` dice quién le paga a quién, directo o a través de la organizadora (también por persona). Las pruebas de `test/numeros_test.dart` comprueban que las cuentas cuadran.

En la maqueta cualquier código de 6 dígitos y cualquier PIN de 6 dígitos pasan, salvo `000000`.

## Pruebas

```
flutter test
flutter test --platform chrome test/sorteo_test.dart
```

## Letra y créditos

Títulos en **Fraunces** (500 y 600) y el resto en **IBM Plex Sans**, ambas con licencia SIL OFL 1.1 (`assets/fonts/OFL.txt` y `assets/fonts/OFL-Fraunces.txt`). Las cifras siempre van en Plex.

## Íconos de la web y gorrito navideño

Los íconos se dibujan desde cero con `python3 tools/generar_iconos.py` (necesita Pillow). Crea dos juegos en `web/icons/normal/` y `web/icons/navidad/` (la marca a 1024 px y los tamaños de la web). Hoy `web/icons/` y `web/favicon.png` tienen el juego de navidad. **Para volver al normal después del 6 de enero**, desde la carpeta `web`:

```
cp icons/normal/Icon-*.png icons/normal/apple-touch-icon.png icons/
cp icons/normal/favicon.png favicon.png
```

Dentro de la app, el gorrito de la marca aparece solo del 1 de diciembre al 6 de enero (`temporadaNavidad` en `lib/widgets/marca.dart`).

## Nota sobre la rifa (maqueta)

En «Se rifa en cada entrega», la libreta de la maqueta vive en memoria y se reinicia al recargar la página. En la app real la rifa se hace en el servidor y queda guardada para siempre: no se puede repetir ni deshacer. El sufijo al azar de la clave (por ejemplo `BARRIO-2026-12-05-5-Q7KM`) se saca al rifar con `Random.secure()`, así nadie puede adivinar el resultado antes.

0.9.2: Plus por san (`/plus`), «Avisos a ti» con «Por dónde», recordatorios por san (`/recordatorios` y `/recordatorios/<id>`), Perfil en grupos (Tu cuenta de cobro, Tu plan, Avisos, Seguridad y privacidad, La app) y el fondo de la página web sigue al tema (sin franja crema en el iPhone).

0.10.0: «Armar el san» (`/armar`, también `/asignar`): en el san por números quien organiza arma en una sola pantalla cuántos números lleva cada persona y en qué fecha cobra; cada fecha tiene que sumar sus números, MiSan dice qué falta y acomoda a quienes no tienen fecha. Las cuentas del paso 1 son tres datos y una frase. Traer desde Excel lee el formato real (títulos «Participantes», «Numeros», «Montos», «Fechas de entrega»), arregla las fechas con el día y el mes al revés y ofrece un modelo descargable. El teléfono se exige para terminar, no para armar. Los textos no llevan género («quien organiza»).

0.10.1: se puede subir el Excel de verdad (`.xlsx`) y descargar el modelo y el san como `.xlsx`, sin paquetes: `lib/xlsx/` tiene un lector de zip, `inflar` (DEFLATE) y un lector de la hoja en Dart puro, y un escritor mínimo. «Armar el san» pule sus fechas completas (plegadas en dos líneas), lleva la razón de abajo al lugar que falta y estrena «Mis contactos» en la fila del título.

0.11.0: «Acomodar» busca con vuelta atrás la combinación en que cada fecha suma sus números: quien ya tiene fecha no se mueve y todos los demás se sortean con una clave comprobable; si hay que partir a alguien, propone cómo («Para que cuadre»). Las hojas llevan una sola pregunta, «¿Qué turno pidió?» (Ninguno · El primero · El último · Otro); quien fue puesto a mano lleva «Turno pedido» y, en el Excel, «primero» o «último» en la columna de fecha lo pide. En `/nuevo`, un san por números ya no pregunta el orden y el san igual para todos ofrece tres opciones. «Desde una foto» (`/foto`) es solo una demostración con una lista de ejemplo: la lectura de fotos de verdad se hará en el servidor.

0.12.0: el san sin terminar se guarda solo en el almacén del navegador (aparece en Inicio y en Sanes, se sigue donde iba y caduca a los 30 días con avisos) y el san puede llevar medio número como lo mínimo: «Va a medias con otra persona», media casilla en la tira de fechas y Excel que entiende «0,5», «½», «1/2» y «medio». Por dentro, con medio número todas las cantidades van en mitades de número (`escala` 2), así las cuentas salen exactas.

0.12.1: el medio número llega a todas partes: la invitación (tope, cupo y lo que queda en mitades, contador de ½ en ½, montos exactos), el estado de cuenta, la plantilla guardada (conserva la escala) y todos los textos de «números»; crear el san desde una plantilla también borra el borrador.

0.13.0 (parte A): quien organiza puede abrir «Que la gente elija» en «Armar el san» (fechas que se pueden elegir, fecha límite y enlace), aceptar o no los pedidos, que apartan su lugar en todo, y cerrar la elección para sortear a quienes no eligieron; además, la excepción al máximo por persona. Los medios, las marcas «Eligió este turno» y «Con excepción» y el guardado de la elección siguen las mismas reglas.

0.13.0 (parte B): quien recibe el enlace de un san abierto para elegir ve «¿Cuántos números quieres?» y «¿Cuándo quieres cobrar?» (una fecha abierta donde quepa, o «Me da igual: que me lo rifen»), pide su puesto y queda como «Pediste tu puesto» (con «Cambiar» y «Retirar mi pedido») y «Pendiente de que te acepten» en Sanes. La demostración usa el san del almacén (`/u/R9T4ALMC`) con los botones «Demo: me aceptaron» y «Demo: llega la fecha límite».

0.14.0: se entra con Google, Apple o un código por correo (sin contraseñas); el celular se confirma una sola vez al crear la cuenta (WhatsApp por defecto) y se puede cambiar en Perfil. «Ya tengo cuenta» ya no pide el celular y trae «Cambié de celular». En la maqueta Google y Apple abren una hoja de demostración.

0.15.0 (parte 1): «Confirmar pagos» es una sola pantalla para los tres tipos de san: lista con miniatura del comprobante y estado, visor «uno por uno», marcas provisionales y una hoja final «¿Confirmar estos pagos?» que es la que guarda (lo confirmado vive en `EstadoApp` y sigue ahí al volver a entrar). La palabra visible «captura» pasó a «comprobante».

0.15.0 (parte 2): las cuentas claras al cobrar. `desgloseDeCobro(san, persona, fecha)` (en `datos.dart`) da el turno, la cuota propia de esa fecha, la ganancia de quien organiza y lo que de verdad llega; un solo componente (`DesgloseCobroTarjeta`) lo muestra. Donde la app dice lo que cobra quien cobra (Inicio, el san, Confirmar pagos, invitaciones, Armar, Estado de cuenta, avisos) aparece «Te llegan …» con la resta. Con medio número y cobro parcial las cuentas son exactas.

0.15.1: cada quien ve lo suyo. El rol va por san: `puedeOrganizar(san)` es la única regla y `san.organizadora` es la persona real de cada san. En un san donde solo participas no salen las acciones de quien organiza (ni por botón ni por ruta: «Esto lo hace quien organiza este san.»); Miembros enseña de otra persona solo nombre, turno y fecha; «Para organizar», «A tu gente» y «Cuando alguien se atrasa» salen solo si organizas algún san.
