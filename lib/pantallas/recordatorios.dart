import 'package:flutter/material.dart';

import '../tema.dart';
import '../widgets/boton.dart';
import '../widgets/celda.dart';
import '../widgets/vidrio.dart';

class PantallaRecordatorios extends StatefulWidget {
  const PantallaRecordatorios({super.key});

  @override
  State<PantallaRecordatorios> createState() => _EstadoPantallaRecordatorios();
}

class _EstadoPantallaRecordatorios extends State<PantallaRecordatorios> {
  static const List<String> _etiquetas = <String>[
    'Recordar la cuota 2 días antes',
    'Avisar el día del pago',
    'Avisar al grupo cuando alguien paga',
    'Avisar a quien le toca recibir',
    'Mensaje al atrasado al día siguiente',
  ];

  final List<bool> _valores = <bool>[true, true, false, true, true];
  bool _plus = false;

  Widget _interruptor(int i) {
    return Switch(
      value: _valores[i],
      onChanged: (bool v) => setState(() => _valores[i] = v),
      thumbColor: WidgetStateProperty.all<Color>(Colors.white),
      trackColor: WidgetStateProperty.resolveWith<Color>((Set<WidgetState> s) =>
          s.contains(WidgetState.selected) ? Paleta.esmeralda : const Color(0xFFC9CDD3)),
      trackOutlineColor: WidgetStateProperty.all<Color>(const Color(0x00000000)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final EdgeInsets p = MediaQuery.paddingOf(context);
    const Widget insignia = DecoratedBox(
      decoration: BoxDecoration(
        color: Paleta.esmeralda,
        borderRadius: BorderRadius.all(Radius.circular(999)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text('Plus',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
      ),
    );
    return Scaffold(
      backgroundColor: Paleta.fondo,
      body: Stack(
        children: <Widget>[
          ListView(
            padding: EdgeInsets.fromLTRB(16, p.top + 8 + 44 + 12, 16, p.bottom + 32),
            children: <Widget>[
              const Text.rich(
                TextSpan(
                  style: Estilos.titulo,
                  children: <InlineSpan>[
                    TextSpan(text: 'Recordatorios por WhatsApp '),
                    WidgetSpan(alignment: PlaceholderAlignment.middle, child: insignia),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              GrupoCeldas(
                celdas: <Widget>[
                  for (int i = 0; i < _etiquetas.length; i++)
                    Celda(
                      titulo: _etiquetas[i],
                      trailing: _interruptor(i),
                      onTap: () => setState(() => _valores[i] = !_valores[i]),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 12),
                child: Text('Vista previa', style: Estilos.seccion),
              ),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Paleta.neutroFondo, borderRadius: BorderRadius.circular(20)),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(4),
                          topRight: Radius.circular(18),
                          bottomLeft: Radius.circular(18),
                          bottomRight: Radius.circular(18),
                        ),
                      ),
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Hola, Darío. Te recordamos que la cuota del San de la oficina (RD\$2,000) vence el 15 dic. Este turno recibe Junior Matos. — MiSan',
                            style: Estilos.texto,
                          ),
                          SizedBox(height: 4),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text('9:00 a. m.', style: Estilos.leyenda),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Paleta.superficie, borderRadius: BorderRadius.circular(20)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text('MiSan Plus', style: Estilos.encabezado),
                    const SizedBox(height: 4),
                    const Text('RD\$199 al mes por san (precio de prueba)', style: Estilos.secundario),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: Boton(
                        texto: _plus ? 'Plus activo' : 'Activar Plus',
                        icono: _plus ? Icons.check_rounded : null,
                        onTap: () => setState(() => _plus = !_plus),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text('Cada miembro debe aceptar recibir mensajes', style: Estilos.secundario),
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            top: p.top + 8,
            left: 16,
            child: BotonVidrio(
              icono: Icons.arrow_back_ios_new_rounded,
              etiqueta: 'Atrás',
              onTap: () => volver(context, '/cuotas'),
            ),
          ),
        ],
      ),
    );
  }
}
