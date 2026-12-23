import '../datos.dart';
import 'sanes_reales.dart';

/// Cuántas personas van en [san] (las que ocupan números: activas e invitadas sin responder).
int personasQueVan(San san) => san.participaciones.length;

/// «7 personas · 10 números», «7 de 8 personas · 10 números»; en «todos iguales», «10 personas» (en formación,
/// «7 de 10 personas»). Nulo si el servidor todavía no manda el tope de personas.
String? textoPersonasDelSan(San san) {
  if (!san.sabePersonas) return null;
  final int n = personasQueVan(san);
  final String cupoTexto = cantidadTexto(san.numeros, san.escala);
  if (!san.porNumeros) {
    final int cupo = san.numeros ~/ san.escala;
    final bool formando = sanesReales.estadoDe[san.id] == 'formando';
    return formando ? '$n de $cupo personas' : '$cupo personas';
  }
  final int? tope = san.topePersonas;
  final String personas = tope != null ? '$n de $tope personas' : contar(n, 'persona', 'personas');
  return '$personas · $cupoTexto';
}

/// «Van 7 de 8 personas» o «Van 7 personas» para la invitación; nulo si el servidor no manda el dato.
String? textoVanEnInvitacion(int? personas, int? tope) {
  if (personas == null) return null;
  if (tope != null) return personas == 1 ? 'Va 1 de $tope personas' : 'Van $personas de $tope personas';
  return personas == 1 ? 'Va 1 persona' : 'Van $personas personas';
}

/// «Berta te invitó al san Navidad»; si el nombre ya empieza por «San », «Berta te invitó a San de la oficina»
/// (no «al san San…»). Sin [organiza], «Te invitaron…».
String textoTeInvito(String organiza, String nombre) {
  final String quien = organiza.isEmpty ? 'Te invitaron' : '$organiza te invitó';
  return '$quien ${nombre.toLowerCase().startsWith('san ') ? tr('a') : 'al san'} $nombre';
}
