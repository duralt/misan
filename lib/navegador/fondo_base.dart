/// Las pantallas que arrancan con una banda de color arriba (las cuatro pestañas, la
/// bienvenida y el splash). Sin ruta (todavía no hay pantalla) se cuenta como splash.
bool esPantallaConBanda(String? ruta) {
  switch (ruta) {
    case null:
    case '/':
    case '/inicio':
    case '/sanes':
    case '/pagos':
    case '/perfil':
    case '/bienvenida':
      return true;
  }
  return false;
}
