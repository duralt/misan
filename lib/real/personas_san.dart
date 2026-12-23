import '../datos.dart';
import '../idioma.dart';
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
    return formando ? tr('{n} de {cupo} personas', {'n': n, 'cupo': cupo}) : tr('{cupo} personas', {'cupo': cupo});
  }
  final int? tope = san.topePersonas;
  final String personas = tope != null ? tr('{n} de {tope} personas', {'n': n, 'tope': tope}) : contar(n, tr('persona'), tr('personas'));
  return '$personas · $cupoTexto';
}

/// «Van 7 de 8 personas» o «Van 7 personas» para la invitación; nulo si el servidor no manda el dato.
String? textoVanEnInvitacion(int? personas, int? tope) {
  if (personas == null) return null;
  if (tope != null) return personas == 1 ? tr('Va 1 de {tope} personas', {'tope': tope}) : tr('Van {personas} de {tope} personas', {'personas': personas, 'tope': tope});
  return personas == 1 ? tr('Va 1 persona') : tr('Van {personas} personas', {'personas': personas});
}

/// «Berta te invitó al san Navidad»; si el nombre ya empieza por «San », «Berta te invitó a San de la oficina»
/// (no «al san San…»). Sin [organiza], «Te invitaron…».
String textoTeInvito(String organiza, String nombre) {
  final String quien = organiza.isEmpty ? tr('Te invitaron') : tr('{organiza} te invitó', {'organiza': organiza});
  return '$quien ${nombre.toLowerCase().startsWith('san ') ? tr('a') : tr('al san')} $nombre';
}
