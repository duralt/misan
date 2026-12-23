# Glosario y reglas para traducir MiSan (es → en, fr)

MiSan es una app dominicana para llevar las cuentas de un «san»: un grupo de personas que aporta una cuota fija cada
cierto tiempo, y en cada fecha una de ellas cobra el total. La app NO mueve dinero: anota quién pagó y quién cobra.
Tono: claro, sobrio, cercano. Español de «tú» → inglés «you» sencillo; francés de «vous».

## No se traduce
MiSan · MiSan Plus · san (plural: en `sans`, fr `sans`) · «¡Chin a chin, todos llegan!» · WhatsApp · nombres de
personas, de sanes y de bancos · dinero y símbolos (`RD$`, `US$`) · códigos y correos · todo lo que va entre llaves.

## Llaves y formato (obligatorio)
- Los valores entre llaves (`{total}`, `{0}`) se copian IGUALES, todos y solo esos; puedes cambiarlos de lugar.
- Conserva saltos de línea (`\n`), comillas, puntos suspensivos y el punto final si el original lo tiene.
- Largo parecido al original: son botones y títulos de teléfono. Si la traducción literal queda larga, acorta.
- Inglés: sin «¿» ni «¡»; mayúscula solo al inicio de la frase (no Title Case), salvo nombres propios.
- Francés: espacio de no separación (U+00A0) antes de `?` `!` `:` `;` y dentro de « »; mayúscula solo inicial.
- Un fragmento suelto en minúscula (p. ej. `veces`, `cada semana`) se traduce como fragmento, en minúscula.
- Lo que ya es igual en los tres idiomas (un número, `OK`, `WhatsApp`) se deja idéntico.

## Términos
| español | inglés | francés |
|---|---|---|
| san por números | san by numbers | san par numéros |
| número (parte que lleva alguien) | number | numéro |
| turno | turn | tour |
| cuota | contribution | cotisation |
| cobrar / cobras / cobro | get paid / you get / payout | recevoir / vous recevez / versement |
| pagar / pago | pay / payment | payer / paiement |
| entrega (del total a quien cobra) | payout | versement |
| comisión | commission | commission |
| quien organiza / organizador(a) | organizer | organisateur |
| participante / tu gente | member / your people | participant / vos proches |
| invitar / invitación | invite / invitation | inviter / invitation |
| aviso(s) | notification(s) | notification(s) |
| recordatorio | reminder | rappel |
| comprobante | proof of payment | justificatif |
| cuadre | tally | bilan |
| sorteo / sortear | draw / draw lots | tirage au sort / tirer au sort |
| semanal / quincenal / mensual | weekly / twice a month / monthly | hebdomadaire / deux fois par mois / mensuel |
| cada quincena | twice a month | deux fois par mois |
| fecha (de cobro, de pago) | date | date |
| cuenta de cobro | payout account | compte de versement |
| celular | mobile number (teléfono: phone) | portable |
| correo | email | e-mail |
| código (de 6 cifras) | code (6-digit) | code (à 6 chiffres) |
| Inicio · Sanes · Pagos · Perfil | Home · Sans · Payments · Profile | Accueil · Sans · Paiements · Profil |
| Entrar / Cerrar sesión | Sign in / Sign out | Se connecter / Se déconnecter |
| Guardar · Continuar · Seguir · Volver · Cancelar · Listo | Save · Continue · Next · Back · Cancel · Done | Enregistrar · Continuer · Suivant · Retour · Annuler · Terminé |
| pesos / dólares | pesos / dollars | pesos / dollars |
| Apariencia: Claro / Oscuro / Como el teléfono | Appearance: Light / Dark / Same as phone | Apparence : Clair / Sombre / Comme le téléphone |
| meses abreviados ene…dic | Jan…Dec | janv. févr. mars avr. mai juin juil. août sept. oct. nov. déc. |
| días lun…dom | Mon…Sun | lun. mar. mer. jeu. ven. sam. dim. |

La primera vez que la ayuda («¿Cómo funciona un san?») explica qué es un san, añade la equivalencia:
en «a savings circle (also called susu, partner or tontine)»; fr «une tontine (appelée aussi sòl)».

## Decididos al revisar la 0.45.0 (23 dic 2026)
| español | inglés | francés |
|---|---|---|
| armar (el san, las fechas) | set up | préparer (nunca «créer»: eso es «crear») |
| comprobante | etiqueta: proof of payment · en botones y frases: proof (incontable: «new proof», no «another proof») | justificatif |
| cédula | ID card (etiqueta) / ID number | cédula (sin traducir; en minúscula dentro de una frase) |
| aviso de privacidad | privacy notice | politique de confidentialité |
| llevar números | take / have numbers | avoir («a 2 numéros») |
| cobra por {quien organiza} (persona sin la app) | gets paid through | reçoit via |
| paletas de color | se traducen (Cayena = Hibiscus) | se traducen (Cayena = Hibiscus) |

- Inglés: apóstrofo tipográfico (’) y comillas “ ”; «5%» pegado; ortografía de EE. UU. (canceled, color).
- Francés: « » y `? ! : ; %` con espacio duro (U+00A0); sin género para la otra persona (nada de «il/elle» ni
  participios concordados como «invité»: usa el presente o un giro neutro).
- Una novedad (`novedades/<versión>.json`) no pasa de 120 letras: la app la recorta y saldría sin traducir.
  `comprobar.py --estricto` lo impide.
