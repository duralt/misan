# Pruebas de punta a punta en la nube

`pruebas_nube.py` hace el recorrido real por la API de Supabase (solo biblioteca estándar de Python). Corre en GitHub con el flujo `pruebas-nube.yml` en cada push que toque `supabase/nube/**`; no se corre desde ninguna computadora.

## Seguridad
- Solo crea y borra cuentas `prueba-<corrida>-<letra>@misan.test` (corrida = 8 letras al azar). Antes de borrar comprueba dominio, prefijo y código de la corrida; la cuenta real del dueño nunca se toca.
- Todo se hace COMO las personas de prueba (su JWT y la llave pública). La llave de servicio solo crea y borra esas cuentas, valida su teléfono y limpia (pagos y sanes de esta corrida, que no cuelgan en cascada).
- Limpieza en un `finally`; al empezar barre cuentas de prueba de corridas viejas (más de 1 hora).
- Nada de llaves, JWT ni teléfonos completos en la salida. Teléfonos de prueba `+1809555` + 4 cifras al azar.

## Qué recorre
A. Cuenta y persona (editar lo propio, no lo ajeno). B. San por sorteo de la app con 4 personas (invitar, aceptar, unirse con clave, sortear, `ver_sorteo`, `repetir_sorteo`, activar; una fecha por persona; una ajena no lo ve; sin teléfonos). C. Pagos de la primera fecha (`enviar_pago`, `revisar_pago`, `estado_cuotas`). D. En un san armado a mano con fechas ya vencidas: «La cubro yo», `devolver_cubierta`, salida con «Lo tomo yo», devolución, `cuadre_san`. E. Negativos: sin sesión y personas ajenas.

## Cómo leer el resultado
Cada paso imprime `bien  <qué>`, `MAL   <qué>: <detalle>` o `salto <qué>: <por qué>`. La última línea es `RESULTADO: <n> bien, <m> mal, <k> saltos`; el código de salida es 1 si hay algún `MAL` o la limpieza dejó restos.

## Mundo de prueba (`mundo.py`)
Sanes «Robots · …» que se QUEDAN, con 4 robots (`robot-*@mundo.misan.test`) y las 2 cuentas del dueño dentro. Flujo `mundo-prueba.yml` con `sembrar` (crea o completa), `avanzar` (los robots pagan y confirman; Beto paga «organizas tú» en el segundo avance) y `borrar` (solo sanes «Robots · » de los robots o del dueño, sus comprobantes y las 4 cuentas robot). Las cuentas del dueño se reconocen solo por la huella SHA-256 de su correo; nunca se imprimen ni se borran, y se actúa como ellas con un enlace mágico del administrador (sin mandar correo). Los comprobantes son un JPEG pequeño (el almacén de capturas solo admite `image/jpeg`).

## Robots (`robots.py`)

Al final de `pruebas_nube.py` corren cuatro robots contra el servidor real (misma corrida, mismos contadores y misma limpieza; se apagan con `ROBOTS=0`):

1. **Carreras**: hilos con barrera que hacen lo mismo a la vez (último lugar, código personal, pago doble, confirmar/rechazar, sorteo doble, activar contra entrar, cupo contra entrar, anotar pago, tomar número), 5 repeticiones cada una; el estado final se revisa con la llave de servicio (solo lectura).
2. **Abuso**: la persona de afuera (E) y un miembro (B) contra las funciones de quien organiza, lecturas y escrituras REST, avisos y capturas ajenas, y valores raros en los parámetros. Todo debe fallar con un 4xx limpio, nunca un 5xx.
3. **Ciclo completo**: un san «igual» y uno «por números» con una persona sin la app, de la creación al cuadre en cero.
4. **Carga ligera**: 3 personas a la vez, 100 lecturas cada una; se imprimen la mediana y el p95 (informativo).

Gasta unas 1000 llamadas y 1 o 2 minutos. Un 5xx en cualquier punto es un MAL.

**DB19 (gente de verdad).** Bloques M y N de `pruebas_nube.py` (se saltan si la base de producción no tiene `borrar_san`): san en formación, reportes y términos (M), y los topes diarios reales y `borrar_mi_cuenta` con una cuenta desechable F (N). Las cuentas A a E reciben topes subidos (tabla `topes_personas`, solo con la llave de servicio) porque crean muchos sanes; F no, para probar el tope de verdad. El robot «abuso DB19» prueba cada función nueva con una ajena, un miembro y valores raros.
