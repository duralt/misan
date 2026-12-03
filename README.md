# MiSan

MiSan es una app para organizar sanes dominicanos: cuotas, turnos y recordatorios. Por ahora es una maqueta con datos de prueba.

**Probarla:** https://duralt.github.io/misan/

## Instalarla en el teléfono

- **iPhone:** abre el enlace en Safari → Compartir → «Agregar a pantalla de inicio».
- **Android:** abre el enlace en Chrome → menú → «Instalar app» o «Agregar a pantalla principal».

## Compilar en local

```
flutter pub get
flutter build web --base-href /misan/
flutter build apk
```

## Rutas de la maqueta (0.4)

Entrada: `/` (pantalla de carga con la ronda llenándose, luego pasa a `/bienvenida`). No se guarda sesión: cada vez que se abre o se recarga, empieza por la entrada. Todas las rutas directas siguen funcionando para saltar a cualquier pantalla.
Entrar con cuenta (sin contraseñas: número, código y PIN): `/entrar`, `/entrar/codigo`, `/entrar/pin`, y `/entrar/pin-nuevo` para «¿Olvidaste tu PIN?» (últimos 4 dígitos de la cédula de muestra: `5673`).
Inicio y pestañas: `/inicio`, `/sanes`, `/pagos`, `/perfil`.
Sanes: `/san/oficina`, `/san/familiar`, `/san/primas`, `/cuotas`, `/cambio`, `/orden`, `/miembro`, `/estado`.
Pagos: `/validar`, `/pagar`, `/cuenta`, `/recordatorios`, `/avisos`, `/notificaciones`.
Crear e invitar: `/nuevo` (3 pasos), `/invitar`, `/invitacion`, `/unirme`, `/u/K7M2QX9P` (el enlace; un código que empieza con `APRO` es de un san donde se aprueba a cada persona).
Registro: `/bienvenida`, `/registro/telefono`, `/registro/codigo`, `/registro/datos`, `/registro/cuenta`, `/registro/terminos`, `/registro/seguridad`.
Seguridad y textos: `/bloqueo`, `/terminos`.

En la maqueta cualquier código de 6 dígitos y cualquier PIN de 6 dígitos pasan, salvo `000000`.

## Pruebas

```
flutter test
flutter test --platform chrome test/sorteo_test.dart
```

## Letra y créditos

Títulos en **Fraunces** (500 y 600) y el resto en **IBM Plex Sans**, ambas con licencia SIL OFL 1.1 (`assets/fonts/OFL.txt` y `assets/fonts/OFL-Fraunces.txt`). Las cifras siempre van en Plex.

## Íconos de la web y gorrito navideño

Los íconos se dibujan desde cero con `python3 tools/generar_iconos.py` (necesita Pillow). Crea dos juegos en `web/icons/normal/` y `web/icons/navidad/` (la marca a 1024 px y los tamaños de la web). Hoy `web/icons/` y `web/favicon.png` tienen el juego de navidad. **Para volver al normal después del 6 de enero**, desde la carpeta `web`:

```
cp icons/normal/Icon-*.png icons/normal/apple-touch-icon.png icons/
cp icons/normal/favicon.png favicon.png
```

Dentro de la app, el gorrito de la marca aparece solo del 1 de diciembre al 6 de enero (`temporadaNavidad` en `lib/widgets/marca.dart`).
