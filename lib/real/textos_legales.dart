// Textos legales del piloto. Van TAL CUAL desde los archivos de texto del plan; no se resumen ni se cambian.
// Los `**…**` son negritas; las líneas que empiezan con «- » son viñetas; la primera línea con «# » es el título.

/// La versión de los términos y del aviso de privacidad que se pide aceptar.
const String versionDeTerminos = '2026-12-13';

/// El correo de soporte (0.42.0): sale en Perfil y en los dos textos de abajo.
const String correoDeSoporte = 'soporte@misan.do';

const String textoTerminosDeUso = r'''# Términos de uso de MiSan (versión del piloto, 13 de diciembre de 2026)

**1. Qué es MiSan.** MiSan es una libreta para llevar un san entre personas que se conocen: quién participa, cuánto se paga, a quién le toca cobrar y qué pagos se han hecho. MISAN es un nombre comercial registrado en la Oficina Nacional de la Propiedad Industrial (ONAPI) de la República Dominicana, con el registro núm. 970506.

**2. MiSan no guarda ni mueve dinero.** Cada pago lo hace una persona directamente a otra, por los medios que ellas elijan (transferencia, efectivo u otro). MiSan solo anota lo que las personas le dicen. MiSan no es un banco, no presta, no cobra y no garantiza que alguien pague.

**3. El san es de quienes participan.** Quien organiza un san y quienes entran en él son los únicos responsables de cumplir lo que acordaron. Antes de entrar a un san, asegúrate de conocer y confiar en quien lo organiza y en las demás personas.

**4. Lo que anotas debe ser verdad.** No marques como pagado algo que no pagaste ni subas un comprobante que no corresponde. Quien recibe un pago debe revisarlo en su banco antes de confirmarlo: un comprobante es una imagen y puede estar equivocado.

**5. Tu cuenta.** Entras con un código que llega a tu correo. Cuida tu correo: quien lo tenga puede entrar a tu cuenta. Debes tener 18 años o más.

**6. Versión de prueba.** Esta es una versión de piloto. Puede tener errores y puede cambiar. Si algo no cuadra, usa «Reportar un problema» o escribe a soporte@misan.do, y guarda tus propios comprobantes.

**7. Uso indebido.** Podemos suspender una cuenta que se use para engañar a otras personas, para hacerse pasar por alguien o para abusar del servicio.

**8. Borrar tu cuenta.** Puedes borrar tu cuenta desde Perfil cuando no tengas sanes en marcha ni pagos sin cerrar. El aviso de privacidad explica qué se borra.

**9. Cambios.** Si estos términos cambian, te lo avisamos dentro de la app y te pedimos aceptarlos otra vez.
''';

const String textoAvisoDePrivacidad = r'''# Aviso de privacidad de MiSan (versión del piloto, 13 de diciembre de 2026)

**1. Qué datos guardamos.**
- Tu nombre y tu correo.
- Tu celular, si lo pones.
- La cuenta donde quieres que te paguen, si la pones (banco y número, tal como los escribes).
- Los sanes en los que participas: cuotas, fechas, turnos, pagos y avisos.
- Las fotos de comprobantes que subes.
- Los reportes de problemas que envías. Si la app falla y aceptas reportarlo, el reporte incluye la pantalla, la versión y el mensaje del fallo.
- Tu opinión sobre MiSan, si decides darla.

**2. Para qué los usamos.** Solo para que el san funcione: mostrar a quién le toca, anotar los pagos, avisarte lo que pasa en tus sanes y atender los problemas que reportes. No vendemos tus datos ni los usamos para publicidad.
Si vinculas tu WhatsApp, MiSan usa tu número solo para mandarte los avisos de tu san. Esos mensajes viajan por WhatsApp (Meta).

**3. Quién ve qué.**
- Las personas de un mismo san ven tu nombre, tus números, tu turno y si tus pagos están enviados o confirmados.
- Tu cuenta de cobro la ve quien tiene que pagarte.
- Un comprobante lo ven quien lo subió, quien recibe ese pago y quien organiza ese san.
- Tu correo no se le muestra a las demás personas.
- Quien administra MiSan puede ver los datos para dar soporte y corregir errores.

**4. Dónde se guardan.** En servidores de un proveedor de servicios en la nube contratado para MiSan. La conexión va cifrada. Cada día se hace una copia de seguridad para no perder los datos si algo falla.

**5. Cuánto tiempo.** Mientras tengas tu cuenta. Si la borras: se borran tu nombre de la cuenta, tu correo, tu celular, tu cuenta de cobro, tus avisos y tus comprobantes (los archivos pueden tardar unos días en borrarse). En los sanes que ya terminaron queda tu nombre como aparecía en el san, sin tu cuenta, para no dañar el registro de las demás personas. Las copias de seguridad se borran solas a los pocos días; hasta entonces, lo que borraste sigue en esas copias, que solo se usan para recuperar el servicio después de una falla.

**6. Tus opciones.** Puedes cambiar tu nombre, tu celular y tu cuenta de cobro en Perfil, y puedes borrar tu cuenta. Para cualquier duda sobre tus datos, usa «Reportar un problema» o escribe a soporte@misan.do.
''';
