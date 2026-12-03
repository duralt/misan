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

Inicio y pestañas: `/`, `/sanes`, `/pagos`, `/perfil`.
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
