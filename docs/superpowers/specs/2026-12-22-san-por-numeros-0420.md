# 0.42.0 · San por números, como se hace de verdad (plan del cerebro)

Encargo: `docs/relevo/2026-12-22-san-por-numeros.md`. Maquetas aprobadas (22 dic): `docs/maquetas/0420-san-por-numeros/`
(3 y 4: duración; 5 y 6: fecha tentativa; 7 y 8: aviso tras la rifa y pedir cambio). El dueño aprobó también el
contador «La pidieron N» y el botón «Me quedo con el …».

Reglas de siempre: español, toda pregunta con ¿ y ?, datos inventados (nunca nombres, correos ni teléfonos reales),
ningún secreto en el repo, no decir «jugar» ni «organizadora» (se dice «quien organiza»), cuentas de prueba
`@misan.test`. No se publica nada: solo rama de trabajo.

## Lo que YA existe y no se rehace
- `public.repartir` ya arma grupos: cada persona con todos sus números en una fecha, sumando lo que cabe.
- `public.cambio_regla` ya exige «mismos números» para cambiar turno (cada fecha queda cuadrada).
- `pedir_cambio`/`responder_cambio`/`resolver_cambio`, `turnos_para_cambiar`: se reutilizan tal cual.

## Contrato del servidor (migración nueva `20261222010000_san_por_numeros.sql`)

Estilo: funciones `security definer`, `set search_path = ''`, errores en español, `revoke … from public, anon` y
`grant execute … to authenticated` (y `anon` solo donde se dice). Para cambiar una función existente: copiar su ÚLTIMA
definición (buscar en todas las migraciones, sin distinguir mayúsculas) y cambiar solo lo necesario.

1. Columnas: `sanes.pide_fecha boolean not null default false`; `miembros.fecha_pref smallint` (el `n` de la fecha
   preferida; nulo = «me da igual»).
2. `crear_san(p jsonb)`: lee `p ->> 'pide_fecha'`; solo queda `true` si `modalidad = 'por_numeros'` y
   `orden = 'sorteo_app'`. Nada más cambia.
3. `public.cabe(p_nums numeric[], p_caps numeric[]) returns boolean` (immutable): ¿caben esos grupos enteros en esas
   capacidades? Vuelta atrás exacta, de mayor a menor, tope 20000 pasos (si se pasa del tope devuelve `true`: no bloquea).
4. `public.cabe_en_san(p_san uuid, p_extra numeric, p_sin_miembro uuid default null) returns boolean` (interna, sin
   permisos para la app): con las capacidades reales (fechas existentes menos cobros pedidos, o `cupo / numeros_por_fecha`
   fechas de `numeros_por_fecha`), ¿caben los miembros `invitado`/`activo` sin cobro pedido (menos `p_sin_miembro`) más
   un grupo de `p_extra`? Solo aplica a `por_numeros` + `sorteo_app` no `a_medida`; en otro caso `true`.
5. `unirse_con_clave` (misma firma): en la rama de persona nueva, tras el «Solo quedan %», si no `cabe_en_san` →
   `raise exception 'Con % el san ya no cuadra. Elige otra cantidad.'` (con `num_txt`).
6. `public.fechas_para_pedir(p_clave text) returns jsonb` (anon y authenticated; acepta la clave del san o un código
   personal, como `ver_invitacion`; san `formando`; si no existe → `null`):
   `{"pide_fecha": bool, "libres": numeric, "opciones": [numeric…] | null, "fechas": [{"n":1,"fecha":"2027-01-12","pedidas":2}…]}`.
   `opciones`: cantidades (de ½ en ½ si `medios`, si no enteras; hasta el menor de tope por persona, libres y
   `numeros_por_fecha`) que pasan `cabe_en_san`; `null` si no es por números con sorteo. `fechas`: las del san (filas
   de `fechas` o `calcular_fechas`); `pedidas` = miembros `invitado`/`activo` con ese `fecha_pref`. `fechas` va vacía si
   `pide_fecha` es falso.
7. `public.decir_fecha(p_san uuid, p_n smallint default null) returns void`: mi fila (`invitado` o `activo`) en un san
   `formando` con `pide_fecha`; valida `1..n de fechas`; nulo borra. Errores: «Este san no pregunta la fecha.»,
   «Esa fecha no es de este san.», «El san ya empezó.».
8. Sorteo con pedidos. `public.repartir_con_pedidos(p_semilla text, p_gente jsonb, p_caps jsonb) returns jsonb`
   (`p_gente` puede traer `"pide": n`): por cada fecha pedida, ordena a quienes la pidieron por
   `sha256(semilla || ':pide:' || miembro)` y acepta mientras quepan; reparte a los demás con `repartir` sobre lo que
   queda; si no hay reparto, devuelve al montón al último aceptado (orden global por ese hash) y reintenta, hasta sin
   pedidos. Devuelve lo de `repartir` más `"pedidos":[{"miembro","pidio":n,"salio":bool,"pidieron":int,"cabian":int}]`
   (`cabian` = cuántos de esa fecha quedaron aceptados al final).
   `sortear_reparto`: si `s.pide_fecha`, usa esa función y añade a cada elemento de `resultado` las claves `pidio`,
   `salio`, `pidieron`, `cabian` cuando la persona pidió fecha. Sin `pide_fecha`, igual que hoy.
9. Cuando no cuadra, `sortear_reparto` devuelve `mensaje` =
   `'No cuadra todavía: a %s le tocan %s juntos y no queda una fecha con ese espacio. Cámbiale la cantidad a alguien o ponle la fecha a mano.'`
   (nombre, `num_txt(numeros)` + « números»/« número»). Se mantienen `no_cabe` y `libres`.
10. Aviso tras la rifa, dentro de `sortear_reparto` al guardar: borra los avisos `tu_fecha` anteriores de ese san y deja
    uno por persona con cobro (`aviso(persona, 'tu_fecha', texto, {"san_id","fecha_id"})`):
    `Ya se hizo la rifa de {san}: te toca el {12 de enero}. · Puedes cambiar con {Marta R.} ({28 de enero}) o con {Julio S.} ({12 de marzo}), que llevan los mismos números que tú.`
    Con un solo candidato: `Puedes cambiar con {…} ({…}), que lleva los mismos números que tú.` Sin candidatos:
    `Toca para ver tu fecha.` Candidatos = `cambio_regla(...) is null`, los dos de fecha más cercana. Crear
    `public.dia_largo(date)` → «12 de enero» si no existe.
11. `public.mi_sorteo(p_san uuid) returns jsonb`: mi elemento del último sorteo de reparto
    (`{"n","fecha","numeros","pidio_fecha","salio","pidieron","cabian"}`; las cuatro últimas nulas si no pedí) o `null`.
12. Números que sobran: `public.ofrecer_libres(p_san uuid) returns integer` (solo quien organiza, `formando`, libres > 0;
    borra los `numeros_libres` anteriores del san y avisa a cada miembro activo con cuenta, menos quien organiza:
    `Quedan {2 números libres} en {san}. · ¿Los quieres? Toca para tomar más.`, datos `{"san_id","libres"}`; devuelve a
    cuántos avisó). `public.tomar_mas(p_san uuid, p_numeros numeric) returns void` (miembro activo, `formando`, sin cobro
    pedido; valida `revisar_numeros`, tope por persona y `numeros_por_fecha` sobre el total nuevo, libres y
    `cabe_en_san(san, total nuevo, mi fila)`; avisa a quien organiza `tomo_mas`: `{Nombre} tomó {2 números} más en {san}`).
    Errores: «Solo quedan % números», «Pasa el tope de % por persona», «Con % el san ya no cuadra. Elige otra cantidad.»,
    «Tu fecha ya está puesta: pídeselo a quien organiza.».
13. Pruebas pgTAP `supabase/tests/300_san_por_numeros.sql` (estilo de `supabase/tests/*cambio*`): cada punto de arriba,
    incluido el san de 100 números / 10 fechas / 27 personas (nadie más de 5) que sortea y deja cada fecha en 10; pedidos
    6 para una fecha donde caben 3; arreglar las pruebas viejas que esperan «no le caben sus números juntos».
    Actualizar `supabase/README.md` y `supabase/verificar_antes_de_subir.sql` si listan funciones o columnas.

## App (Flutter) — textos exactos

A. `lib/pantallas/nuevo.dart`, `_Q.porFecha` (maquetas 3 y 4): título `¿Cuántas fechas dura el san?`, ayuda
   `La app te propone una. Cámbiala si quieres.` Selector − / + con el número grande y `fechas` debajo. Duraciones
   válidas: divisores D del total de números con 2 ≤ D ≤ 60. Propuesta: la más cercana a 10 (empate → la menor). Tarjeta
   `Tu san de {100 números} de {RD$1,000}` con filas `En cada fecha se reúnen`, `Cobran en cada fecha` (`10 números`),
   `Cada número cobra`, `Termina` (`26 de mayo de 2027`). Nota: `Con 100 números puede durar 4, 5, 10, 20 o 25 fechas: son las que reparten parejo.`
   (si hay más de 5, las 5 más cercanas a la propuesta, en orden). Con una sola duración posible: `Con N números solo puede durar D fechas.`
   Se conserva el estado interno (`_kFecha` = números por fecha, `_kVarios`, borradores viejos, Excel). El resumen
   muestra la fila `Fechas` además de `Cobran por fecha`.
B. Interruptor al crear (solo por números + «Que lo sortee la app»): `Dejar que cada quien diga cuándo prefiere cobrar`,
   debajo `No es seguro: si varios piden la misma fecha, se sortea entre ellos.` Se guarda en el borrador y viaja como
   `pide_fecha` en `datosDeCrear`. Fila en el resumen: `Fecha preferida` → `Cada quien la dice` / `No se pregunta`.
C. `lib/pantallas/real/invitacion_real.dart` (maquetas 5 y 6): las cantidades ofrecidas son `opciones` de
   `fechas_para_pedir` cuando no es nulo. Si pide más de lo que queda (o el servidor responde «Solo quedan …»):
   diálogo `Solo quedan 2, ¿los tomas?` con `Sí, los tomo` / `No`. Si `pide_fecha`: tras elegir cantidad, `Seguir` lleva
   al paso 2: `Paso 2 de 2`, `¿Cuándo prefieres cobrar?`,
   `Si varios piden la misma fecha, se sortea entre ellos. No es seguro: se hará lo posible.`, banda
   `Llevas 3 números · cobras RD$30,000` con `Cambiar`, opción `Me da igual` / `La rifa decide mi fecha.` (marcada al
   entrar), rótulo `O dinos cuál prefieres`, y las fechas en dos columnas (`12 de enero`) con `Nadie la ha pedido`,
   `La pidió 1`, `La pidieron N`; la elegida: `La pidieron N, contigo` (N ya cuenta a la persona). Botones `Atrás` y
   `Aceptar invitación`. Al aceptar: lo de hoy y después `decir_fecha` si eligió fecha.
D. Pantalla nueva `lib/pantallas/real/mi_fecha_real.dart`, ruta `/mi-fecha/{sanId}` (maquetas 7 y 8): barra
   `Tu fecha de cobro` + nombre del san; tarjeta `Ya se hizo la rifa` / `Te toca el 12 de enero` /
   `Ese día cobras RD$30,000 por tus 3 números.`; si pidió fecha: no salió →
   `Pediste el 12 de marzo. La pidieron 6 personas y cabían 3: se sorteó y no saliste.`; salió con sorteo →
   `Pediste el 12 de marzo y saliste: la pidieron 6 personas y cabían 3.`; salió sin competencia →
   `Pediste el 12 de marzo y te tocó.` Sección `¿Prefieres otra fecha?` /
   `Puedes cambiar con quienes llevan 3 números, igual que tú.`; filas con iniciales, nombre, `Cobra el 28 de enero` y
   botón `Pedir cambio`; nota
   `La otra persona tiene que aceptar y después lo aprueba quien organiza. Puedes pedirlo más tarde en «Cambiar mi turno».`
   Sin candidatos: `Nadie más lleva 3 números: no hay con quién cambiar.` Botón fijo `Me quedo con el 12 de enero`
   (cierra). Hoja al tocar `Pedir cambio`: `¿Pedirle el cambio a Marta Reyes?`, cajas `Tú cobrarías el` / `Marta cobraría el`
   (fecha de hoy tachada y la nueva), `Los dos llevan 3 números y cobran RD$30,000: las dos fechas siguen cuadradas.`,
   `Le pediremos a Marta que acepte. Después lo aprueba quien organiza (Carmen Díaz).` (los mismos textos condicionales
   que ya usa `cambios_real.dart` si la otra persona no tiene la app), `Pedir el cambio` / `Ahora no`. Usa
   `turnosParaCambiar` y `pedirCambio` de `lib/real/cambios_reales.dart`.
   `destinoDeAviso`: `tu_fecha` → `/mi-fecha/{sanId}`; `numeros_libres` → `/tomar-mas/{sanId}`. Con varias fechas de
   cobro, la tarjeta dice `Te toca el 12 de enero y el 28 de marzo` y la lista usa la primera.
E. Números libres: quien organiza, en el san `formando` con libres > 0 y alguien activo, ve
   `Ofrecer los 2 que quedan a quienes ya están` → `ofrecer_libres` → `Listo: les avisamos a N personas.` Pantalla
   `/tomar-mas/{sanId}`: `Quedan 2 números libres`, `¿Cuántos más quieres?`, cantidades, `Tomar` → `tomar_mas` →
   `Listo: ahora llevas 5 números.`
F. Cuando el sorteo no cuadra se muestra el `mensaje` del servidor (ya se hace): comprobarlo.
G. Pruebas Dart nuevas para A–E y arreglo de las que buscan textos viejos (`En cada fecha, ¿cuántos números cobran?`,
   `Varios en la misma fecha`, `Uno solo`…). `robots/*.py`: cambiar a la par los textos que busquen.
   Versión `0.42.0+152` en `pubspec.yaml` y `novedades/0.42.0.json` (leer `novedades/LEEME.md`).
