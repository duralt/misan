import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'almacen/almacen_base.dart';
import 'idioma.dart';

/// Los colores de MiSan como tokens. Todo widget los toma del tema: `context.col`.
@immutable
class ColoresMiSan extends ThemeExtension<ColoresMiSan> {
  const ColoresMiSan({
    required this.bandaDe,
    required this.bandaA,
    required this.sobreBanda,
    required this.sobreBandaSuave,
    required this.primario,
    required this.sobrePrimario,
    required this.primarioClaro,
    required this.sobrePrimarioClaro,
    required this.secundario,
    required this.secundarioClaro,
    required this.sobreSecundarioClaro,
    required this.acento,
    required this.superficie,
    required this.tarjeta,
    required this.borde,
    required this.contorno,
    required this.tinta,
    required this.tintaSuave,
    required this.error,
    required this.errorFondo,
    required this.pendiente,
    required this.pendienteFondo,
    required this.marcaCuadro,
    required this.marcaLleno,
    required this.marcaVacio,
    required this.marcaAcento,
    required this.gorroCuerpo,
    required this.gorroBorde,
    this.elevadoDado,
    this.enlaceDado,
    this.rellenoDado,
    this.sobreRellenoDado,
    this.fichaDeDado,
    this.fichaADado,
    this.sobreFichaSuaveDado,
  });

  /// Degradado de la banda: extremo de arriba a la izquierda.
  final Color bandaDe;

  /// Degradado de la banda: extremo de abajo a la derecha.
  final Color bandaA;

  /// Título sobre la banda.
  final Color sobreBanda;

  /// Subtítulo sobre la banda.
  final Color sobreBandaSuave;

  /// Botones.
  final Color primario;

  /// Texto sobre el botón.
  final Color sobrePrimario;

  /// Chip de «te toca» y fecha del próximo turno.
  final Color primarioClaro;

  /// Texto sobre [primarioClaro].
  final Color sobrePrimarioClaro;

  /// Íconos propios, pestaña elegida y enlaces de navegación.
  final Color secundario;

  /// Indicador de la barra y chips neutros.
  final Color secundarioClaro;

  /// Texto sobre [secundarioClaro].
  final Color sobreSecundarioClaro;

  /// Solo decoración, nunca texto.
  final Color acento;

  /// Fondo de las pantallas.
  final Color superficie;

  /// Fondo de tarjetas y grupos.
  final Color tarjeta;

  /// Rayas y bordes finos.
  final Color borde;

  /// Contorno de campos y botones.
  final Color contorno;

  /// Texto principal.
  final Color tinta;

  /// Texto secundario.
  final Color tintaSuave;

  /// Texto y borde de error.
  final Color error;

  /// Fondo de un error.
  final Color errorFondo;

  /// Texto de «pendiente».
  final Color pendiente;

  /// Fondo de «pendiente».
  final Color pendienteFondo;

  /// Marca: cuadro redondeado.
  final Color marcaCuadro;

  /// Marca: asientos llenos.
  final Color marcaLleno;

  /// Marca: asientos vacíos (contorno).
  final Color marcaVacio;

  /// Marca: asiento de acento.
  final Color marcaAcento;

  /// Gorrito: cuerpo.
  final Color gorroCuerpo;

  /// Gorrito: borde y pompón.
  final Color gorroBorde;

  // ---------- 0.37.0: pantallas del teléfono por capas ----------
  // Los que una paleta no da se sacan de los suyos (ver los «get» de abajo).

  /// Capa elevada (píldoras de datos, avatares, pestañas de segmento), si la paleta la da.
  final Color? elevadoDado;

  /// Enlaces y acentos de texto, si la paleta los da.
  final Color? enlaceDado;

  /// Botones llenos, si la paleta los da.
  final Color? rellenoDado;

  /// Texto sobre el botón lleno, si la paleta lo da.
  final Color? sobreRellenoDado;

  /// La ficha grande «Te toca»: degradado, si la paleta lo da.
  final Color? fichaDeDado;
  final Color? fichaADado;

  /// Texto secundario sobre la ficha «Te toca», si la paleta lo da.
  final Color? sobreFichaSuaveDado;

  /// Si la paleta es oscura (por su tarjeta).
  bool get esOscura => tarjeta.computeLuminance() < 0.2;

  /// Capa elevada sobre la tarjeta: píldoras de datos, avatares, fondo de las pestañas de segmento.
  Color get elevado => elevadoDado ?? Color.lerp(tarjeta, borde, 0.5)!;

  /// Enlaces y acentos de texto («Nuevo san», «Copiar»): siempre con contraste AA sobre el papel.
  Color get enlace => enlaceDado ?? primario;

  /// Botones llenos («Pagar», «Invitar», «Ya se la envié»).
  Color get relleno => rellenoDado ?? primario;

  /// Texto sobre [relleno].
  Color get sobreRelleno => sobreRellenoDado ?? sobrePrimario;

  /// Ficha grande «Te toca»: degradado de [fichaDe] a [fichaA], con [sobreBanda] encima.
  Color get fichaDe => fichaDeDado ?? bandaA;
  Color get fichaA => fichaADado ?? bandaDe;

  /// Texto secundario sobre la ficha «Te toca».
  Color get sobreFichaSuave => sobreFichaSuaveDado ?? sobreBandaSuave;

  /// Avance y «para ahora» (la raya de la fecha de hoy, el borde de la cuota que toca): ámbar con contraste de
  /// 3:1 sobre la tarjeta.
  Color get avance => esOscura ? acento : Color.lerp(acento, pendiente, 0.5)!;

  /// Píldora de «todo bien» («En marcha», «Cobras RD\$…»): texto y fondo.
  Color get exito => esOscura ? const Color(0xFF8FD0AA) : const Color(0xFF1F5134);
  Color get exitoFondo => esOscura ? const Color(0xFF173324) : const Color(0xFFD7E9DF);

  @override
  ColoresMiSan copyWith({
    Color? bandaDe,
    Color? bandaA,
    Color? sobreBanda,
    Color? sobreBandaSuave,
    Color? primario,
    Color? sobrePrimario,
    Color? primarioClaro,
    Color? sobrePrimarioClaro,
    Color? secundario,
    Color? secundarioClaro,
    Color? sobreSecundarioClaro,
    Color? acento,
    Color? superficie,
    Color? tarjeta,
    Color? borde,
    Color? contorno,
    Color? tinta,
    Color? tintaSuave,
    Color? error,
    Color? errorFondo,
    Color? pendiente,
    Color? pendienteFondo,
    Color? marcaCuadro,
    Color? marcaLleno,
    Color? marcaVacio,
    Color? marcaAcento,
    Color? gorroCuerpo,
    Color? gorroBorde,
    Color? elevadoDado,
    Color? enlaceDado,
    Color? rellenoDado,
    Color? sobreRellenoDado,
    Color? fichaDeDado,
    Color? fichaADado,
    Color? sobreFichaSuaveDado,
  }) {
    return ColoresMiSan(
      bandaDe: bandaDe ?? this.bandaDe,
      bandaA: bandaA ?? this.bandaA,
      sobreBanda: sobreBanda ?? this.sobreBanda,
      sobreBandaSuave: sobreBandaSuave ?? this.sobreBandaSuave,
      primario: primario ?? this.primario,
      sobrePrimario: sobrePrimario ?? this.sobrePrimario,
      primarioClaro: primarioClaro ?? this.primarioClaro,
      sobrePrimarioClaro: sobrePrimarioClaro ?? this.sobrePrimarioClaro,
      secundario: secundario ?? this.secundario,
      secundarioClaro: secundarioClaro ?? this.secundarioClaro,
      sobreSecundarioClaro: sobreSecundarioClaro ?? this.sobreSecundarioClaro,
      acento: acento ?? this.acento,
      superficie: superficie ?? this.superficie,
      tarjeta: tarjeta ?? this.tarjeta,
      borde: borde ?? this.borde,
      contorno: contorno ?? this.contorno,
      tinta: tinta ?? this.tinta,
      tintaSuave: tintaSuave ?? this.tintaSuave,
      error: error ?? this.error,
      errorFondo: errorFondo ?? this.errorFondo,
      pendiente: pendiente ?? this.pendiente,
      pendienteFondo: pendienteFondo ?? this.pendienteFondo,
      marcaCuadro: marcaCuadro ?? this.marcaCuadro,
      marcaLleno: marcaLleno ?? this.marcaLleno,
      marcaVacio: marcaVacio ?? this.marcaVacio,
      marcaAcento: marcaAcento ?? this.marcaAcento,
      gorroCuerpo: gorroCuerpo ?? this.gorroCuerpo,
      gorroBorde: gorroBorde ?? this.gorroBorde,
      elevadoDado: elevadoDado ?? this.elevadoDado,
      enlaceDado: enlaceDado ?? this.enlaceDado,
      rellenoDado: rellenoDado ?? this.rellenoDado,
      sobreRellenoDado: sobreRellenoDado ?? this.sobreRellenoDado,
      fichaDeDado: fichaDeDado ?? this.fichaDeDado,
      fichaADado: fichaADado ?? this.fichaADado,
      sobreFichaSuaveDado: sobreFichaSuaveDado ?? this.sobreFichaSuaveDado,
    );
  }

  @override
  ColoresMiSan lerp(ThemeExtension<ColoresMiSan>? other, double t) {
    if (other is! ColoresMiSan) return this;
    return ColoresMiSan(
      bandaDe: Color.lerp(bandaDe, other.bandaDe, t)!,
      bandaA: Color.lerp(bandaA, other.bandaA, t)!,
      sobreBanda: Color.lerp(sobreBanda, other.sobreBanda, t)!,
      sobreBandaSuave: Color.lerp(sobreBandaSuave, other.sobreBandaSuave, t)!,
      primario: Color.lerp(primario, other.primario, t)!,
      sobrePrimario: Color.lerp(sobrePrimario, other.sobrePrimario, t)!,
      primarioClaro: Color.lerp(primarioClaro, other.primarioClaro, t)!,
      sobrePrimarioClaro: Color.lerp(sobrePrimarioClaro, other.sobrePrimarioClaro, t)!,
      secundario: Color.lerp(secundario, other.secundario, t)!,
      secundarioClaro: Color.lerp(secundarioClaro, other.secundarioClaro, t)!,
      sobreSecundarioClaro: Color.lerp(sobreSecundarioClaro, other.sobreSecundarioClaro, t)!,
      acento: Color.lerp(acento, other.acento, t)!,
      superficie: Color.lerp(superficie, other.superficie, t)!,
      tarjeta: Color.lerp(tarjeta, other.tarjeta, t)!,
      borde: Color.lerp(borde, other.borde, t)!,
      contorno: Color.lerp(contorno, other.contorno, t)!,
      tinta: Color.lerp(tinta, other.tinta, t)!,
      tintaSuave: Color.lerp(tintaSuave, other.tintaSuave, t)!,
      error: Color.lerp(error, other.error, t)!,
      errorFondo: Color.lerp(errorFondo, other.errorFondo, t)!,
      pendiente: Color.lerp(pendiente, other.pendiente, t)!,
      pendienteFondo: Color.lerp(pendienteFondo, other.pendienteFondo, t)!,
      marcaCuadro: Color.lerp(marcaCuadro, other.marcaCuadro, t)!,
      marcaLleno: Color.lerp(marcaLleno, other.marcaLleno, t)!,
      marcaVacio: Color.lerp(marcaVacio, other.marcaVacio, t)!,
      marcaAcento: Color.lerp(marcaAcento, other.marcaAcento, t)!,
      gorroCuerpo: Color.lerp(gorroCuerpo, other.gorroCuerpo, t)!,
      gorroBorde: Color.lerp(gorroBorde, other.gorroBorde, t)!,
      elevadoDado: Color.lerp(elevadoDado, other.elevadoDado, t),
      enlaceDado: Color.lerp(enlaceDado, other.enlaceDado, t),
      rellenoDado: Color.lerp(rellenoDado, other.rellenoDado, t),
      sobreRellenoDado: Color.lerp(sobreRellenoDado, other.sobreRellenoDado, t),
      fichaDeDado: Color.lerp(fichaDeDado, other.fichaDeDado, t),
      fichaADado: Color.lerp(fichaADado, other.fichaADado, t),
      sobreFichaSuaveDado: Color.lerp(sobreFichaSuaveDado, other.sobreFichaSuaveDado, t),
    );
  }
}


extension ContextoColores on BuildContext {
  /// Los colores de MiSan del tema actual.
  ColoresMiSan get col {
    final ColoresMiSan? ext = Theme.of(this).extension<ColoresMiSan>();
    assert(ext != null, 'Falta ColoresMiSan en el tema');
    return ext ?? paletaMarca.claro!;
  }
}

/// La tarjeta de MI turno: en claro, el chip de siempre; en oscuro, una superficie teñida suave con el
/// ACENTO de la paleta (no el rojo oscuro de [ColoresMiSan.primarioClaro]) y la tinta principal encima
/// (contraste muy por encima de AA).
({Color fondo, Color texto}) coloresDeMiTurno(BuildContext context) {
  final ColoresMiSan k = context.col;
  if (Theme.of(context).brightness == Brightness.dark) {
    return (fondo: Color.alphaBlend(k.acento.withAlpha(56), k.tarjeta), texto: k.tinta);
  }
  return (fondo: k.primarioClaro, texto: k.sobrePrimarioClaro);
}

/// Papel blanco de la hoja A4 del estado de cuenta: sigue blanco también en modo oscuro.
const Color papelA4 = Color(0xFFFFFFFF);


/// Una paleta de MiSan: sus colores en claro y en oscuro. «Ámbar de noche» es solo oscuro.
class PaletaMiSan {
  const PaletaMiSan({
    required this.id,
    required String nombre,
    required this.claro,
    required this.oscuro,
    required this.soloOscuro,
  }) : _nombre = nombre;

  final String id;
  final String _nombre;
  String get nombre => tr(_nombre);
  final ColoresMiSan? claro;
  final ColoresMiSan oscuro;
  final bool soloOscuro;

  ColoresMiSan colores(Brightness b) => (b == Brightness.light && claro != null) ? claro! : oscuro;
}

/// Las 7 paletas. La primera, Flamboyán, es la marca y el color por defecto.

const ColoresMiSan _flamboyanClaro = ColoresMiSan(
  bandaDe: Color(0xFF8E2A1B),
  bandaA: Color(0xFFB83A22),
  sobreBanda: Color(0xFFFFFFFF),
  sobreBandaSuave: Color(0xFFFBE3D6),
  primario: Color(0xFFA8341F),
  sobrePrimario: Color(0xFFFFFFFF),
  primarioClaro: Color(0xFFFBE3D6),
  sobrePrimarioClaro: Color(0xFF7A2416),
  secundario: Color(0xFF7A2416),
  secundarioClaro: Color(0xFFFCEBC2),
  sobreSecundarioClaro: Color(0xFF6B4A00),
  acento: Color(0xFFF2B33D),
  superficie: Color(0xFFF7F2EE),
  tarjeta: Color(0xFFFFFCFA),
  borde: Color(0xFFEAD9CF),
  contorno: Color(0xFF8E7A70),
  tinta: Color(0xFF241612),
  tintaSuave: Color(0xFF6E5148),
  error: Color(0xFF8C1D18),
  errorFondo: Color(0xFFF9DEDC),
  pendiente: Color(0xFF7A5300),
  pendienteFondo: Color(0xFFF2E6C9),
  marcaCuadro: Color(0xFF7A2416),
  marcaLleno: Color(0xFFFFFFFF),
  marcaVacio: Color(0xFFF3B9A6),
  marcaAcento: Color(0xFFF2B33D),
  gorroCuerpo: Color(0xFFE5483A),
  gorroBorde: Color(0xFFFFFFFF),
  elevadoDado: Color(0xFFF3E9E2),
  fichaDeDado: Color(0xFFA8341F),
  fichaADado: Color(0xFF8E2B19),
);

/// Flamboyán oscuro «por capas» (0.37.0): fondo, tarjeta y capa elevada cada vez más claros, con su borde; botones
/// llenos en rojo y enlaces en ámbar (el rojo como texto sobre el fondo oscuro no llega a AA).
const ColoresMiSan _flamboyanOscuro = ColoresMiSan(
  bandaDe: Color(0xFF4A140C),
  bandaA: Color(0xFF7A2416),
  sobreBanda: Color(0xFFFFFFFF),
  sobreBandaSuave: Color(0xFFFBE3D6),
  primario: Color(0xFFF2B33D),
  sobrePrimario: Color(0xFF241612),
  primarioClaro: Color(0xFF4A1B10),
  sobrePrimarioClaro: Color(0xFFFBE3D6),
  secundario: Color(0xFFF3B9A6),
  secundarioClaro: Color(0xFF3A2A10),
  sobreSecundarioClaro: Color(0xFFFCEBC2),
  acento: Color(0xFFF2B33D),
  superficie: Color(0xFF17100E),
  tarjeta: Color(0xFF221714),
  borde: Color(0xFF3A2A25),
  contorno: Color(0xFF8C776D),
  tinta: Color(0xFFF5ECE6),
  tintaSuave: Color(0xFFBBA79D),
  error: Color(0xFFF2B8B5),
  errorFondo: Color(0xFF601410),
  pendiente: Color(0xFFF2D38A),
  pendienteFondo: Color(0xFF3D2E05),
  marcaCuadro: Color(0xFF5A1A10),
  marcaLleno: Color(0xFFFFFFFF),
  marcaVacio: Color(0xFFF3B9A6),
  marcaAcento: Color(0xFFF2B33D),
  gorroCuerpo: Color(0xFFE5483A),
  gorroBorde: Color(0xFFFFFFFF),
  elevadoDado: Color(0xFF2D1F1B),
  enlaceDado: Color(0xFFF2B33D),
  rellenoDado: Color(0xFFC2452D),
  sobreRellenoDado: Color(0xFFFFF7F2),
  fichaDeDado: Color(0xFFC2452D),
  fichaADado: Color(0xFF8E2B19),
  sobreFichaSuaveDado: Color(0xFFFFF7F2),
);

const ColoresMiSan _larimarClaro = ColoresMiSan(
  bandaDe: Color(0xFF123F55),
  bandaA: Color(0xFF1D6585),
  sobreBanda: Color(0xFFFFFFFF),
  sobreBandaSuave: Color(0xFFCFE3EC),
  primario: Color(0xFFB5502D),
  sobrePrimario: Color(0xFFFFFFFF),
  primarioClaro: Color(0xFFF8DED2),
  sobrePrimarioClaro: Color(0xFF8A3A1E),
  secundario: Color(0xFF17506B),
  secundarioClaro: Color(0xFFD7E6EE),
  sobreSecundarioClaro: Color(0xFF0E3447),
  acento: Color(0xFFD97757),
  superficie: Color(0xFFF2F4F3),
  tarjeta: Color(0xFFFBFCFC),
  borde: Color(0xFFD5DBDA),
  contorno: Color(0xFF788185),
  tinta: Color(0xFF142127),
  tintaSuave: Color(0xFF535F63),
  error: Color(0xFFA4243B),
  errorFondo: Color(0xFFFADCE0),
  pendiente: Color(0xFF7A5300),
  pendienteFondo: Color(0xFFF2E6C9),
  marcaCuadro: Color(0xFF17506B),
  marcaLleno: Color(0xFFFFFFFF),
  marcaVacio: Color(0xFFCFE3EC),
  marcaAcento: Color(0xFFD97757),
  gorroCuerpo: Color(0xFFA4243B),
  gorroBorde: Color(0xFFFFFFFF),
);

const ColoresMiSan _larimarOscuro = ColoresMiSan(
  bandaDe: Color(0xFF0B2633),
  bandaA: Color(0xFF123F55),
  sobreBanda: Color(0xFFFFFFFF),
  sobreBandaSuave: Color(0xFFCFE3EC),
  primario: Color(0xFFE8916F),
  sobrePrimario: Color(0xFF2A0F05),
  primarioClaro: Color(0xFF4A2416),
  sobrePrimarioClaro: Color(0xFFF8DED2),
  secundario: Color(0xFF9CCBE0),
  secundarioClaro: Color(0xFF123F55),
  sobreSecundarioClaro: Color(0xFFD7E6EE),
  acento: Color(0xFFD97757),
  superficie: Color(0xFF141110),
  tarjeta: Color(0xFF1E1A18),
  borde: Color(0xFF3A322E),
  contorno: Color(0xFF7D706A),
  tinta: Color(0xFFF1E9E4),
  tintaSuave: Color(0xFFC2B4AC),
  error: Color(0xFFF2B8B5),
  errorFondo: Color(0xFF601410),
  pendiente: Color(0xFFF2D38A),
  pendienteFondo: Color(0xFF3D2E05),
  marcaCuadro: Color(0xFF0E3447),
  marcaLleno: Color(0xFFFFFFFF),
  marcaVacio: Color(0xFFCFE3EC),
  marcaAcento: Color(0xFFD97757),
  gorroCuerpo: Color(0xFFE5483A),
  gorroBorde: Color(0xFFFFFFFF),
);

const ColoresMiSan _barroClaro = ColoresMiSan(
  bandaDe: Color(0xFF8E3A1F),
  bandaA: Color(0xFFA8472A),
  sobreBanda: Color(0xFFFFFFFF),
  sobreBandaSuave: Color(0xFFFFF1EA),
  primario: Color(0xFFB5502D),
  sobrePrimario: Color(0xFFFFFFFF),
  primarioClaro: Color(0xFFF8DED2),
  sobrePrimarioClaro: Color(0xFF8A3A1E),
  secundario: Color(0xFF17506B),
  secundarioClaro: Color(0xFFD7E6EE),
  sobreSecundarioClaro: Color(0xFF0E3447),
  acento: Color(0xFFD97757),
  superficie: Color(0xFFF7F3EE),
  tarjeta: Color(0xFFFFFDFB),
  borde: Color(0xFFE8DDD3),
  contorno: Color(0xFF7D746E),
  tinta: Color(0xFF231A16),
  tintaSuave: Color(0xFF6B5A50),
  error: Color(0xFF8C1D18),
  errorFondo: Color(0xFFF9DEDC),
  pendiente: Color(0xFF7A5300),
  pendienteFondo: Color(0xFFF2E6C9),
  marcaCuadro: Color(0xFFF7F3EE),
  marcaLleno: Color(0xFFB5502D),
  marcaVacio: Color(0xFFC9A08C),
  marcaAcento: Color(0xFF17506B),
  gorroCuerpo: Color(0xFFE5483A),
  gorroBorde: Color(0xFFFFFFFF),
);

const ColoresMiSan _barroOscuro = ColoresMiSan(
  bandaDe: Color(0xFF3E1A0E),
  bandaA: Color(0xFF6B2E17),
  sobreBanda: Color(0xFFFFFFFF),
  sobreBandaSuave: Color(0xFFFFF1EA),
  primario: Color(0xFFE8916F),
  sobrePrimario: Color(0xFF2A0F05),
  primarioClaro: Color(0xFF4A342B),
  sobrePrimarioClaro: Color(0xFFF5CEBE),
  secundario: Color(0xFF9CCBE0),
  secundarioClaro: Color(0xFF3A4144),
  sobreSecundarioClaro: Color(0xFF9CCBE0),
  acento: Color(0xFFD97757),
  superficie: Color(0xFF141110),
  tarjeta: Color(0xFF1E1A18),
  borde: Color(0xFF3A322E),
  contorno: Color(0xFF7D706A),
  tinta: Color(0xFFF1E9E4),
  tintaSuave: Color(0xFFC2B4AC),
  error: Color(0xFFF2B8B5),
  errorFondo: Color(0xFF601410),
  pendiente: Color(0xFFF2D38A),
  pendienteFondo: Color(0xFF3D2E05),
  marcaCuadro: Color(0xFF3E1A0E),
  marcaLleno: Color(0xFFF8DED2),
  marcaVacio: Color(0xFFC9A08C),
  marcaAcento: Color(0xFF17506B),
  gorroCuerpo: Color(0xFFE5483A),
  gorroBorde: Color(0xFFFFFFFF),
);

const ColoresMiSan _cacaoClaro = ColoresMiSan(
  bandaDe: Color(0xFF2E1C14),
  bandaA: Color(0xFF4A2E1F),
  sobreBanda: Color(0xFFFFFFFF),
  sobreBandaSuave: Color(0xFFF2E3C4),
  primario: Color(0xFF9A5A17),
  sobrePrimario: Color(0xFFFFFFFF),
  primarioClaro: Color(0xFFFBE8C8),
  sobrePrimarioClaro: Color(0xFF5A3A0E),
  secundario: Color(0xFF4A2E1F),
  secundarioClaro: Color(0xFFF2E3C4),
  sobreSecundarioClaro: Color(0xFF4A2E1F),
  acento: Color(0xFFE2A04A),
  superficie: Color(0xFFF6F1EA),
  tarjeta: Color(0xFFFFFCF7),
  borde: Color(0xFFE6DCCD),
  contorno: Color(0xFF7D746E),
  tinta: Color(0xFF22160F),
  tintaSuave: Color(0xFF6E5C4C),
  error: Color(0xFF8C1D18),
  errorFondo: Color(0xFFF9DEDC),
  pendiente: Color(0xFF7A5300),
  pendienteFondo: Color(0xFFF2E6C9),
  marcaCuadro: Color(0xFF3B2418),
  marcaLleno: Color(0xFFF2E3C4),
  marcaVacio: Color(0xFFB89B7A),
  marcaAcento: Color(0xFFE2A04A),
  gorroCuerpo: Color(0xFFE5483A),
  gorroBorde: Color(0xFFFFFFFF),
);

const ColoresMiSan _cacaoOscuro = ColoresMiSan(
  bandaDe: Color(0xFF1A100B),
  bandaA: Color(0xFF2E1C14),
  sobreBanda: Color(0xFFFFFFFF),
  sobreBandaSuave: Color(0xFFF2E3C4),
  primario: Color(0xFFE2A04A),
  sobrePrimario: Color(0xFF22160F),
  primarioClaro: Color(0xFF493723),
  sobrePrimarioClaro: Color(0xFFF2D4AE),
  secundario: Color(0xFFF2E3C4),
  secundarioClaro: Color(0xFF4D463E),
  sobreSecundarioClaro: Color(0xFFF2E3C4),
  acento: Color(0xFFE2A04A),
  superficie: Color(0xFF141110),
  tarjeta: Color(0xFF1E1A18),
  borde: Color(0xFF3A322E),
  contorno: Color(0xFF7D706A),
  tinta: Color(0xFFF1E9E4),
  tintaSuave: Color(0xFFC2B4AC),
  error: Color(0xFFF2B8B5),
  errorFondo: Color(0xFF601410),
  pendiente: Color(0xFFF2D38A),
  pendienteFondo: Color(0xFF3D2E05),
  marcaCuadro: Color(0xFF1A100B),
  marcaLleno: Color(0xFFF2E3C4),
  marcaVacio: Color(0xFFB89B7A),
  marcaAcento: Color(0xFFE2A04A),
  gorroCuerpo: Color(0xFFE5483A),
  gorroBorde: Color(0xFFFFFFFF),
);

const ColoresMiSan _cayenaClaro = ColoresMiSan(
  bandaDe: Color(0xFF6E1E3A),
  bandaA: Color(0xFF9C2C55),
  sobreBanda: Color(0xFFFFFFFF),
  sobreBandaSuave: Color(0xFFF6D9E3),
  primario: Color(0xFF8E2650),
  sobrePrimario: Color(0xFFFFFFFF),
  primarioClaro: Color(0xFFF6D9E3),
  sobrePrimarioClaro: Color(0xFF8E2650),
  secundario: Color(0xFF6E1E3A),
  secundarioClaro: Color(0xFFF6D9E3),
  sobreSecundarioClaro: Color(0xFF6E1E3A),
  acento: Color(0xFFF28AA6),
  superficie: Color(0xFFF7F3F4),
  tarjeta: Color(0xFFFFFCFD),
  borde: Color(0xFFEBDCE1),
  contorno: Color(0xFF7D746E),
  tinta: Color(0xFF23141A),
  tintaSuave: Color(0xFF6B5560),
  error: Color(0xFF8C1D18),
  errorFondo: Color(0xFFF9DEDC),
  pendiente: Color(0xFF7A5300),
  pendienteFondo: Color(0xFFF2E6C9),
  marcaCuadro: Color(0xFF5E1932),
  marcaLleno: Color(0xFFFFFFFF),
  marcaVacio: Color(0xFFE9AFC2),
  marcaAcento: Color(0xFFF28AA6),
  gorroCuerpo: Color(0xFFE5483A),
  gorroBorde: Color(0xFFFFFFFF),
);

const ColoresMiSan _cayenaOscuro = ColoresMiSan(
  bandaDe: Color(0xFF3A0F1F),
  bandaA: Color(0xFF5E1932),
  sobreBanda: Color(0xFFFFFFFF),
  sobreBandaSuave: Color(0xFFF6D9E3),
  primario: Color(0xFFF28AA6),
  sobrePrimario: Color(0xFF2A0B15),
  primarioClaro: Color(0xFF4D3337),
  sobrePrimarioClaro: Color(0xFFF9CAD7),
  secundario: Color(0xFFF6D9E3),
  secundarioClaro: Color(0xFF4E4445),
  sobreSecundarioClaro: Color(0xFFF6D9E3),
  acento: Color(0xFFF28AA6),
  superficie: Color(0xFF141110),
  tarjeta: Color(0xFF1E1A18),
  borde: Color(0xFF3A322E),
  contorno: Color(0xFF7D706A),
  tinta: Color(0xFFF1E9E4),
  tintaSuave: Color(0xFFC2B4AC),
  error: Color(0xFFF2B8B5),
  errorFondo: Color(0xFF601410),
  pendiente: Color(0xFFF2D38A),
  pendienteFondo: Color(0xFF3D2E05),
  marcaCuadro: Color(0xFF5E1932),
  marcaLleno: Color(0xFFFFFFFF),
  marcaVacio: Color(0xFFE9AFC2),
  marcaAcento: Color(0xFFF28AA6),
  gorroCuerpo: Color(0xFFE5483A),
  gorroBorde: Color(0xFFFFFFFF),
);

const ColoresMiSan _tintaClaro = ColoresMiSan(
  bandaDe: Color(0xFF17191C),
  bandaA: Color(0xFF2A2E33),
  sobreBanda: Color(0xFFFFFFFF),
  sobreBandaSuave: Color(0xFFE9E2D6),
  primario: Color(0xFF9A5A17),
  sobrePrimario: Color(0xFFFFFFFF),
  primarioClaro: Color(0xFFF6D9C2),
  sobrePrimarioClaro: Color(0xFF6B3A10),
  secundario: Color(0xFF2A2E33),
  secundarioClaro: Color(0xFFE9E2D6),
  sobreSecundarioClaro: Color(0xFF2A2E33),
  acento: Color(0xFFE2A04A),
  superficie: Color(0xFFF3F2EF),
  tarjeta: Color(0xFFFFFFFF),
  borde: Color(0xFFDCD9D2),
  contorno: Color(0xFF7D746E),
  tinta: Color(0xFF17191C),
  tintaSuave: Color(0xFF5C5F64),
  error: Color(0xFF8C1D18),
  errorFondo: Color(0xFFF9DEDC),
  pendiente: Color(0xFF7A5300),
  pendienteFondo: Color(0xFFF2E6C9),
  marcaCuadro: Color(0xFF2A2E33),
  marcaLleno: Color(0xFFE9E2D6),
  marcaVacio: Color(0xFF8C8F94),
  marcaAcento: Color(0xFFE2A04A),
  gorroCuerpo: Color(0xFFE5483A),
  gorroBorde: Color(0xFFFFFFFF),
);

const ColoresMiSan _tintaOscuro = ColoresMiSan(
  bandaDe: Color(0xFF17191C),
  bandaA: Color(0xFF2A2E33),
  sobreBanda: Color(0xFFFFFFFF),
  sobreBandaSuave: Color(0xFFE9E2D6),
  primario: Color(0xFFE2A04A),
  sobrePrimario: Color(0xFF22160F),
  primarioClaro: Color(0xFF493723),
  sobrePrimarioClaro: Color(0xFFF2D4AE),
  secundario: Color(0xFFE9E2D6),
  secundarioClaro: Color(0xFF4B4642),
  sobreSecundarioClaro: Color(0xFFE9E2D6),
  acento: Color(0xFFE2A04A),
  superficie: Color(0xFF141110),
  tarjeta: Color(0xFF1E1A18),
  borde: Color(0xFF3A322E),
  contorno: Color(0xFF7D706A),
  tinta: Color(0xFFF1E9E4),
  tintaSuave: Color(0xFFC2B4AC),
  error: Color(0xFFF2B8B5),
  errorFondo: Color(0xFF601410),
  pendiente: Color(0xFFF2D38A),
  pendienteFondo: Color(0xFF3D2E05),
  marcaCuadro: Color(0xFF0B0C0E),
  marcaLleno: Color(0xFFE9E2D6),
  marcaVacio: Color(0xFF8C8F94),
  marcaAcento: Color(0xFFE2A04A),
  gorroCuerpo: Color(0xFFE5483A),
  gorroBorde: Color(0xFFFFFFFF),
);

const ColoresMiSan _ambarNocheOscuro = ColoresMiSan(
  bandaDe: Color(0xFF2E2319),
  bandaA: Color(0xFF3B2C1E),
  sobreBanda: Color(0xFFFFFFFF),
  sobreBandaSuave: Color(0xFFF2D9A8),
  primario: Color(0xFFE2A04A),
  sobrePrimario: Color(0xFF1A1208),
  primarioClaro: Color(0xFF3A2A10),
  sobrePrimarioClaro: Color(0xFFF2D9A8),
  secundario: Color(0xFFF2C46B),
  secundarioClaro: Color(0xFF4B3F28),
  sobreSecundarioClaro: Color(0xFFF2C46B),
  acento: Color(0xFFF2C46B),
  superficie: Color(0xFF12100D),
  tarjeta: Color(0xFF1C1915),
  borde: Color(0xFF34302A),
  contorno: Color(0xFF7D706A),
  tinta: Color(0xFFF3ECE3),
  tintaSuave: Color(0xFFC8BBA9),
  error: Color(0xFFF2B8B5),
  errorFondo: Color(0xFF601410),
  pendiente: Color(0xFFF2D38A),
  pendienteFondo: Color(0xFF3D2E05),
  marcaCuadro: Color(0xFF1E1A16),
  marcaLleno: Color(0xFFF2D9A8),
  marcaVacio: Color(0xFF6E6253),
  marcaAcento: Color(0xFFE2A04A),
  gorroCuerpo: Color(0xFFE5483A),
  gorroBorde: Color(0xFFFFFFFF),
);

// idiomas: claves
const List<PaletaMiSan> paletasMiSan = <PaletaMiSan>[
  PaletaMiSan(id: 'flamboyan', nombre: 'Flamboyán', claro: _flamboyanClaro, oscuro: _flamboyanOscuro, soloOscuro: false),
  PaletaMiSan(id: 'larimar', nombre: 'Larimar y barro', claro: _larimarClaro, oscuro: _larimarOscuro, soloOscuro: false),
  PaletaMiSan(id: 'barro', nombre: 'Barro', claro: _barroClaro, oscuro: _barroOscuro, soloOscuro: false),
  PaletaMiSan(id: 'cacao', nombre: 'Cacao y ámbar', claro: _cacaoClaro, oscuro: _cacaoOscuro, soloOscuro: false),
  PaletaMiSan(id: 'cayena', nombre: 'Cayena', claro: _cayenaClaro, oscuro: _cayenaOscuro, soloOscuro: false),
  PaletaMiSan(id: 'tinta', nombre: 'Tinta y ámbar', claro: _tintaClaro, oscuro: _tintaOscuro, soloOscuro: false),
  PaletaMiSan(id: 'ambarNoche', nombre: 'Ámbar de noche', claro: null, oscuro: _ambarNocheOscuro, soloOscuro: true),
];
// idiomas: dentro

PaletaMiSan paletaPorId(String id) =>
    paletasMiSan.firstWhere((PaletaMiSan p) => p.id == id, orElse: () => paletasMiSan.first);

/// La marca: Flamboyán claro. Lo usan siempre las pantallas de antes de entrar.
final PaletaMiSan paletaMarca = paletasMiSan.first;

/// Lo que cada quien eligió en Perfil → Apariencia. En la maqueta vive en memoria.
class PreferenciasApariencia extends ChangeNotifier {
  String _paletaId = 'flamboyan';
  ThemeMode _modo = ThemeMode.system;
  AlmacenLocal _almacen = const AlmacenNulo();

  static const String _clavePaleta = 'misan.paleta';
  static const String _claveModo = 'misan.modo';

  /// Pone el almacén del teléfono y lee de él lo guardado. Se llama antes del primer cuadro.
  void usarAlmacen(AlmacenLocal almacen) {
    _almacen = almacen;
    final String? id = almacen.leer(_clavePaleta);
    if (id != null && paletasMiSan.any((PaletaMiSan p) => p.id == id)) _paletaId = id;
    final String? modo = almacen.leer(_claveModo);
    for (final ThemeMode m in ThemeMode.values) {
      if (m.name == modo) _modo = m;
    }
    notifyListeners();
  }

  String get paletaId => _paletaId;
  PaletaMiSan get paleta => paletaPorId(_paletaId);

  /// Lo que elegió la persona (con «Ámbar de noche» no se puede cambiar: es solo oscuro).
  ThemeMode get modoElegido => _modo;

  /// Lo que se aplica: el color solo oscuro fuerza el modo oscuro.
  ThemeMode get modo => paleta.soloOscuro ? ThemeMode.dark : _modo;

  void elegirPaleta(String id) {
    if (id == _paletaId) return;
    _paletaId = id;
    _almacen.guardar(_clavePaleta, id);
    notifyListeners();
  }

  void elegirModo(ThemeMode m) {
    if (m == _modo) return;
    _modo = m;
    _almacen.guardar(_claveModo, m.name);
    notifyListeners();
  }

  String get modoTexto {
    switch (_modo) {
      case ThemeMode.light:
        return tr('claro');
      case ThemeMode.dark:
        return tr('oscuro');
      case ThemeMode.system:
        return tr('como el teléfono');
    }
  }

  /// «Flamboyán · como el teléfono».
  String get resumen =>
      paleta.soloOscuro ? tr('{nombre} · solo oscuro', {'nombre': paleta.nombre}) : '${paleta.nombre} · $modoTexto';
}

final PreferenciasApariencia apariencia = PreferenciasApariencia();

/// Pone la marca (Flamboyán claro) debajo: pantallas de antes de entrar y la hoja A4.
class TemaMarca extends StatelessWidget {
  const TemaMarca({super.key, required this.child});

  final Widget child;

  static final ThemeData _tema = construirTema(paletaMarca, Brightness.light);

  @override
  Widget build(BuildContext context) {
    // Barra de estado: íconos oscuros sobre fondo claro; el splash y la bienvenida ponen los suyos.
    return Theme(
      data: _tema,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Color(0x00000000),
          systemNavigationBarColor: Color(0x00000000),
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarIconBrightness: Brightness.dark,
          systemNavigationBarContrastEnforced: false,
        ),
        child: child,
      ),
    );
  }
}

const String familiaLetra = 'IBMPlexSans'; // idiomas: no

/// Lema de MiSan, en un solo lugar (splash y bienvenida). El cargador de web/index.html lo copia con tools/generar_cargador.py.
const String lemaMiSan = '¡Chin a chin, todos llegan!';

/// Fuente de títulos: Fraunces (500 y 600). Las cifras nunca la usan.
const String familiaTitulo = 'Fraunces'; // idiomas: no

/// Estilo de título en Fraunces; sin color, toma el del texto que lo rodea.
TextStyle estiloTitulo(double tam, {FontWeight peso = FontWeight.w600, double? altura, Color? color}) {
  return TextStyle(
    fontFamily: familiaTitulo,
    fontSize: tam,
    fontWeight: peso,
    height: altura,
    color: color,
  );
}

TextStyle _estilo(double tam, FontWeight peso, Color color, {double? espaciado, double? altura}) {
  return TextStyle(
    fontFamily: familiaLetra,
    fontSize: tam,
    fontWeight: peso,
    letterSpacing: espaciado,
    height: altura,
    color: color,
  );
}

const Color _transparente = Color(0x00000000);

/// Arma el tema de una paleta en claro u oscuro. El ColorScheme sale de los tokens.
ThemeData construirTema(PaletaMiSan p, Brightness b) {
  final ColoresMiSan k = p.colores(b);
  final Brightness brillo = (p.claro == null) ? Brightness.dark : b;
  final ColorScheme esquema = ColorScheme(
    brightness: brillo,
    primary: k.primario,
    onPrimary: k.sobrePrimario,
    primaryContainer: k.primarioClaro,
    onPrimaryContainer: k.sobrePrimarioClaro,
    secondary: k.secundario,
    onSecondary: k.tarjeta,
    secondaryContainer: k.secundarioClaro,
    onSecondaryContainer: k.sobreSecundarioClaro,
    tertiary: k.primario,
    tertiaryContainer: k.primarioClaro,
    onTertiaryContainer: k.sobrePrimarioClaro,
    error: k.error,
    onError: k.errorFondo,
    errorContainer: k.errorFondo,
    onErrorContainer: k.error,
    surface: k.superficie,
    onSurface: k.tinta,
    onSurfaceVariant: k.tintaSuave,
    outline: k.contorno,
    outlineVariant: k.borde,
    surfaceTint: _transparente,
    inverseSurface: k.tinta,
    onInverseSurface: k.superficie,
    surfaceContainerLowest: k.tarjeta,
    surfaceContainerLow: k.tarjeta,
    surfaceContainer: Color.lerp(k.superficie, k.borde, 0.35)!,
    surfaceContainerHigh: Color.lerp(k.superficie, k.borde, 0.65)!,
    surfaceContainerHighest: k.borde,
  );

  final TextTheme textos = TextTheme(
    headlineSmall: estiloTitulo(28, altura: 1.2, color: k.tinta),
    titleLarge: estiloTitulo(20, altura: 1.25, color: k.tinta),
    titleMedium: _estilo(16, FontWeight.w600, k.tinta, altura: 1.3),
    bodyLarge: _estilo(16, FontWeight.w400, k.tinta, altura: 1.35),
    bodyMedium: _estilo(14, FontWeight.w400, k.tinta, altura: 1.4),
    labelLarge: _estilo(15, FontWeight.w600, k.tinta),
    labelMedium: _estilo(12, FontWeight.w500, k.tinta),
    labelSmall: _estilo(12, FontWeight.w500, k.tinta),
    // Leyenda (12/500), subtítulo pequeño y cifras grandes: en Plex, dentro de la escala de DESIGN.
    bodySmall: _estilo(12, FontWeight.w500, k.tinta, altura: 1.35),
    titleSmall: _estilo(14, FontWeight.w600, k.tinta, altura: 1.3),
    headlineMedium: _estilo(28, FontWeight.w600, k.tinta, altura: 1.2),
  );

  final RoundedRectangleBorder forma12 =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  const Size minimo = Size(64, 48);

  OutlineInputBorder bordeCampo(Color color, double grosor) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: grosor),
      );

  return ThemeData(
    useMaterial3: true,
    brightness: brillo,
    fontFamily: familiaLetra,
    colorScheme: esquema,
    scaffoldBackgroundColor: k.superficie,
    textTheme: textos,
    extensions: <ThemeExtension<dynamic>>[k],
    // Estados de toque y puntero: una capa de tinta al 6 % sobre la tarjeta (no el color del fondo de pantalla),
    // para que el renglón no se vea «rasgado» ni quede marcado al soltar.
    hoverColor: k.tinta.withValues(alpha: 0.06),
    highlightColor: k.tinta.withValues(alpha: 0.06),
    focusColor: k.tinta.withValues(alpha: 0.06),
    splashColor: k.tinta.withValues(alpha: 0.06),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: minimo, shape: forma12),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: minimo,
        shape: forma12,
        side: BorderSide(color: k.contorno),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: minimo, shape: forma12),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: k.tarjeta,
      border: bordeCampo(k.contorno, 1),
      enabledBorder: bordeCampo(k.contorno, 1),
      focusedBorder: bordeCampo(k.primario, 2),
      errorBorder: bordeCampo(k.error, 1),
      focusedErrorBorder: bordeCampo(k.error, 2),
      labelStyle: _estilo(16, FontWeight.w400, k.tintaSuave),
      errorStyle: _estilo(12, FontWeight.w500, k.error),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      side: BorderSide(color: k.borde),
      selectedColor: k.secundarioClaro,
      backgroundColor: _transparente,
      labelStyle: _estilo(14, FontWeight.w500, k.tinta),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: k.tarjeta,
      surfaceTintColor: _transparente,
      indicatorColor: k.secundarioClaro,
      elevation: 0,
      height: 72,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>((Set<WidgetState> s) {
        final bool sel = s.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: familiaLetra,
          fontSize: 12,
          fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
          color: sel ? k.tinta : k.tintaSuave,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>((Set<WidgetState> s) {
        final bool sel = s.contains(WidgetState.selected);
        return IconThemeData(size: 24, color: sel ? k.secundario : k.tintaSuave);
      }),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: k.tinta,
      contentTextStyle: TextStyle(
        fontFamily: familiaLetra,
        fontSize: 14,
        color: k.superficie,
      ),
      actionTextColor: k.secundarioClaro,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: k.tarjeta,
      modalBackgroundColor: k.tarjeta,
      surfaceTintColor: _transparente,
      showDragHandle: true,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: k.tarjeta,
      surfaceTintColor: _transparente,
    ),
    dividerTheme: DividerThemeData(color: k.borde, thickness: 1, space: 1),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith<Color?>((Set<WidgetState> s) {
        if (s.contains(WidgetState.selected) && !s.contains(WidgetState.disabled)) {
          return k.secundario;
        }
        return null;
      }),
      thumbColor: WidgetStateProperty.resolveWith<Color?>((Set<WidgetState> s) {
        if (s.contains(WidgetState.selected) && !s.contains(WidgetState.disabled)) {
          return k.tarjeta;
        }
        return null;
      }),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith<Color?>((Set<WidgetState> s) {
          return s.contains(WidgetState.selected) ? k.secundarioClaro : _transparente;
        }),
        foregroundColor: WidgetStateProperty.resolveWith<Color?>((Set<WidgetState> s) {
          return s.contains(WidgetState.selected) ? k.sobreSecundarioClaro : k.tinta;
        }),
        side: WidgetStatePropertyAll<BorderSide>(BorderSide(color: k.contorno)),
        minimumSize: const WidgetStatePropertyAll<Size>(Size(48, 48)),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: WidgetStateColor.resolveWith((Set<WidgetState> s) {
        return s.contains(WidgetState.scrolledUnder)
            ? Color.lerp(k.superficie, k.borde, 0.35)!
            : k.superficie;
      }),
      foregroundColor: k.tinta,
      surfaceTintColor: _transparente,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: estiloTitulo(20, color: k.tinta),
    ),
  );
}

/// Campo de texto de MiSan: el color sale del tema (contorno de 12, foco en el color primario).
InputDecoration campo(String etiqueta, {String? errorText}) {
  return InputDecoration(labelText: etiqueta, errorText: errorText);
}

void volver(BuildContext context, String destino) {
  final NavigatorState nav = Navigator.of(context);
  if (nav.canPop()) {
    nav.pop();
  } else {
    nav.pushReplacementNamed(destino);
  }
}

final GlobalKey<ScaffoldMessengerState> claveAvisos = GlobalKey<ScaffoldMessengerState>();

/// Cierra el aviso visible cada vez que cambia la ruta.
class ObservadorAvisos extends NavigatorObserver {
  void _ocultar() => claveAvisos.currentState?.hideCurrentSnackBar();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _ocultar();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _ocultar();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _ocultar();
}

/// Cierra el aviso visible (cambio de pestaña, de segmento...).
void ocultarAviso() => claveAvisos.currentState?.hideCurrentSnackBar();

ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _avisoActual;

void avisar(BuildContext context, String texto, {String? accion, VoidCallback? alTocar}) {
  final ScaffoldMessengerState m = claveAvisos.currentState ?? ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  final ScaffoldFeatureController<SnackBar, SnackBarClosedReason> ctl = m.showSnackBar(SnackBar(
    // El lector de pantalla lo anuncia solo: la barra de aviso de Flutter es una región viva.
    content: Text(texto),
    duration: Duration(seconds: accion != null ? 8 : 3),
    action: accion == null
        ? null
        : SnackBarAction(label: accion, onPressed: alTocar ?? () {}),
  ));
  _avisoActual = ctl;
  Timer(Duration(seconds: accion != null ? 8 : 3), () {
    if (identical(_avisoActual, ctl)) {
      _avisoActual = null;
      if (m.mounted) m.hideCurrentSnackBar();
    }
  });
}

/// Colores de la pantalla «Entrar» con la marca (maqueta aprobada: docs/maquetas/entrar/maqueta.html). Son de la
/// marca y no cambian con la apariencia: la pantalla siempre es roja.
const Color entrarRojoArriba = Color(0xFFB23A22);
const Color entrarRojoMedio = Color(0xFF8E2B19);
const Color entrarRojoAbajo = Color(0xFF7A2416);
const Color entrarCrema = Color(0xFFF7F2EE);
const Color entrarDorado = Color(0xFFF2B33D);
const Color entrarPapel = Color(0xFFFFFCFA);
const Color entrarTinta = Color(0xFF241612);
const Color entrarTintaSuave = Color(0xFF6E5148);
const Color entrarContornoCampo = Color(0xFFD9C4B8);
const Color entrarAvisoFondo = Color(0xFFFCEBC2);
const Color entrarAvisoTexto = Color(0xFF6B4A00);
const Color entrarFrase = Color(0xFFF3DCD2);
const Color entrarPie = Color(0xFFE9C9BC);
const Color entrarMarcaRojo = Color(0xFFA8341F);
const Color entrarSombra = Color(0x733C0E06);
