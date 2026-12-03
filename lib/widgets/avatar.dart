import 'package:flutter/material.dart';

class Tinte {
  const Tinte(this.fondo, this.texto);
  final Color fondo;
  final Color texto;
}

const List<Tinte> tintes = <Tinte>[
  Tinte(Color(0xFFDCEFE6), Color(0xFF0B5A40)),
  Tinte(Color(0xFFFDE7D6), Color(0xFF8A3B0E)),
  Tinte(Color(0xFFDDE8FB), Color(0xFF1D4A8F)),
  Tinte(Color(0xFFF8DDE6), Color(0xFF8F2447)),
  Tinte(Color(0xFFFBF0C9), Color(0xFF7A5A00)),
  Tinte(Color(0xFFDCF1F1), Color(0xFF0B6165)),
  Tinte(Color(0xFFE7ECEF), Color(0xFF3C4A57)),
  Tinte(Color(0xFFF3E3D3), Color(0xFF6B4220)),
];

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.nombre, required this.tinte, this.tam = 40});

  final String nombre;
  final int tinte;
  final double tam;

  String get _iniciales {
    final List<String> p =
        nombre.replaceAll('.', '').trim().split(RegExp(r'\s+')).where((String s) => s.isNotEmpty).toList();
    if (p.isEmpty) return '';
    if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
    return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final Tinte t = tintes[tinte % tintes.length];
    return Container(
      width: tam,
      height: tam,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: t.fondo, shape: BoxShape.circle),
      child: Text(
        _iniciales,
        style: TextStyle(fontSize: tam * 0.36, fontWeight: FontWeight.w600, color: t.texto),
      ),
    );
  }
}
