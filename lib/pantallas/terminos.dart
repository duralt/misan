import 'package:flutter/material.dart';

import '../tema.dart';
import '../widgets/iconos.dart';

class _Apartado {
  const _Apartado(this.titulo, this.texto);

  final String titulo;
  final String texto;
}

const List<_Apartado> _terminos = <_Apartado>[
  _Apartado(
    'Qué es MiSan',
    'MiSan es una libreta para organizar sanes: guarda los turnos, las cuotas y quién pagó. '
        'Sirve para que todos vean lo mismo y nadie tenga que acordarse de memoria.',
  ),
  _Apartado(
    'Qué no hace MiSan',
    'MiSan no es un banco ni una financiera. No recibe, no guarda ni mueve dinero: cada quien '
        'transfiere de su banco al banco de quien recibe.',
  ),
  _Apartado(
    'Responsabilidades del organizador y de los participantes',
    'Quien organiza el san define las reglas (cuota, fechas, orden y días de gracia) y confirma '
        'los pagos que le llegan. Quienes participan pagan a tiempo y avisan si algo cambia. '
        'Lo que se acuerda en el san lo cumplen ellos.',
  ),
  _Apartado(
    'Pagos y comprobantes',
    'Quien paga sube la captura de su transferencia y quien recibe confirma que le llegó. '
        'Un pago confirmado queda en la libreta con quién y cuándo lo confirmó, y no se borra. '
        'Si hay un error, se agrega un registro nuevo.',
  ),
  _Apartado(
    'Límites de responsabilidad',
    'En lo que la ley permita, la responsabilidad de MiSan se limita a que la libreta, los avisos '
        'y los estados de cuenta funcionen como se describen aquí. MiSan muestra quién pagó y quién '
        'no, pero no puede garantizar que alguien pague.',
  ),
  _Apartado(
    'Cambios a estos términos',
    'Si cambiamos estos términos, te avisamos en la app antes de que apliquen. '
        'Si sigues usando MiSan después del aviso, entendemos que los aceptas.',
  ),
];

const List<_Apartado> _privacidad = <_Apartado>[
  _Apartado(
    'Qué datos guardamos',
    'Tu nombre, tu cédula o pasaporte, tu teléfono, tu cuenta de cobro y el historial de tus '
        'cuotas. Las capturas que subes también quedan guardadas.',
  ),
  _Apartado(
    'Para qué los usamos',
    'Solo para operar el san: mostrar tus turnos y tus pagos, enseñarle tu cuenta a quien te '
        'tiene que pagar y mandarte avisos. La cédula se muestra enmascarada.',
  ),
  _Apartado(
    'Invitaciones por tu número',
    'Si alguien que te tiene en sus contactos te invita, MiSan le dice si ya tienes cuenta. '
        'Puedes apagarlo en Perfil.',
  ),
  _Apartado(
    'Cuánto tiempo los guardamos',
    'Mientras tengas cuenta y el san esté activo. Los pagos confirmados se conservan en la '
        'libreta como constancia del san aunque lo cierren.',
  ),
  _Apartado(
    'Tus derechos',
    'Según la Ley 172-13 puedes pedir ver tus datos, corregirlos o borrarlos, y retirar tu '
        'autorización. Para pagos ya confirmados, solo se corrige agregando un registro nuevo.',
  ),
  _Apartado(
    'Contacto',
    'Por ahora, escríbele a quien organiza tu san. El canal de contacto de MiSan se publicará '
        'aquí antes del lanzamiento.',
  ),
];

/// Términos de uso y política de privacidad (borrador).
class PantallaTerminos extends StatelessWidget {
  const PantallaTerminos({super.key});

  Widget _seccion(BuildContext context, String titulo, List<_Apartado> apartados) {
    final ThemeData t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(header: true, child: Text(titulo, style: t.textTheme.titleLarge)),
        const SizedBox(height: 12),
        for (int i = 0; i < apartados.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('${i + 1}. ${apartados[i].titulo}', style: t.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(apartados[i].texto, style: t.textTheme.bodyLarge),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Términos y privacidad'),
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/perfil'),
              ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: <Widget>[
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.col.pendienteFondo,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                IconoMS(IconoMiSan.documento, tam: 20, color: context.col.pendiente),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Borrador. Falta la revisión de un abogado.',
                    style: t.textTheme.bodyMedium!
                        .copyWith(color: context.col.pendiente, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
            child: _seccion(context, 'Términos de uso', _terminos),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _seccion(context, 'Política de privacidad', _privacidad),
          ),
        ],
      ),
    );
  }
}
