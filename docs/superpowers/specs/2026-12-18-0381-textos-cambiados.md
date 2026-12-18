# Textos cambiados en la app (0.38.1)

## Para los robots (`robots/`)

- **`robots/aceptacion.py` 3342 y 3415** buscan `Falta un paso: responde S[ÍI] en WhatsApp`. Texto nuevo exacto:
  «Falta un paso: en WhatsApp, toca el botón para compartir tu número (o responde SÍ).» Regex sugerida:
  `Falta un paso: en WhatsApp, toca el bot[oó]n`.
- **`robots/aceptacion.py` 526 y 3629, `robots/galeria.py` 334, 335, 626, 1299** buscan `¿Cómo vas a cobrar en`. El
  título ahora es «¿Cómo vas a cobrar?» y el san va en el texto de abajo. Regex sugerida: `¿Cómo vas a cobrar\?`.
- Entrar: quien busque `Escribe el código de 6 cifras` debe buscar «Revisa tu correo».

## Entrar con el código

| Antes | Ahora |
|---|---|
| Título «Escribe el código de 6 cifras que te mandamos a {correo}» | Título «Revisa tu correo»; texto «Te enviamos un código de 6 cifras a»; el correo en su línea (negrita, una línea, recortado por el medio si no cabe) con «Cambiar» |
| Campo «Código de 6 cifras» | Etiqueta «Código» encima del campo |
| — | «¿No te llegó? Mira en Spam.» sobre «Pedir otro código en N s» |
| Aviso «Te mandamos otro código.» | «Te enviamos otro código.» |

## Cobrar

| Antes | Ahora |
|---|---|
| Título «¿Cómo vas a cobrar en {san}?» + «Tu turno es el {fecha} de {año}. Los demás necesitan saber cómo pagarte.» | Título «¿Cómo vas a cobrar?» + «En {san}, tu turno es el {fecha} de {año}. Los demás necesitan saber cómo pagarte.» (sin fecha: «En {san}. Los demás necesitan saber cómo pagarte.») |

## Perfil, «Tu celular» y WhatsApp

| Antes | Ahora |
|---|---|
| Celular: «Validado» | «Validado por WhatsApp» con marca verde |
| Avisos por WhatsApp (conectado): «Recibe en WhatsApp los avisos de tu san» | «Conectado · te avisamos por WhatsApp» |
| «Tu celular»: «… Con él te encuentran quienes te invitan. Más adelante lo validaremos por WhatsApp.» | «… Con él te encuentran quienes te invitan.» y abajo: «Validado por WhatsApp.» / «Tu WhatsApp ya está conectado. Falta validar este número.» + «Validar por WhatsApp» / «Se valida cuando conectas los avisos por WhatsApp.» |
| «Falta un paso: responde SÍ en WhatsApp.» | «Falta un paso: en WhatsApp, toca el botón para compartir tu número (o responde SÍ).» |
| «2. MiSan te pregunta si quieres conectar. Responde SÍ.» | «2. MiSan te pregunta si quieres conectar. Toca el botón para compartir tu número (o responde SÍ).» |
