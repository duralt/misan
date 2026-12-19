# Pulido Impeccable de lo hecho del 14 al 18 dic (0.41.0)

Las críticas completas, con cada hallazgo (F1, F2…), su severidad, dónde está y la corrección:

- App: `docs/superpowers/criticas/2026-12-18-app.md` (72 hallazgos)
- Panel de administración: `docs/superpowers/criticas/2026-12-18-panel.md` (69)
- Portada misan.do: `docs/superpowers/criticas/2026-12-18-portada.md` (35)

## Lo que decidió Alexis (18 dic)

1. **Alcance: todo**, también el pulido (P1, P2 y P3).
2. **Portada:** titular fijo desde el primer segundo y la calculadora con la ronda arriba; la película pasa a
   «Cómo funciona» (con pausa y respetando «menos movimiento»).
3. **«Migrar un san» se llama «Pasar un san que ya empezó»**; el título de esas pantallas, «Pasar tu san a MiSan»;
   el botón final, «Pasar mi san». En ningún texto de pantalla queda «migrar».
4. **Panel:** fuera las píldoras de estado en cada fila, la raya roja de un lado y los rótulos en mayúsculas encima
   de los títulos. El color de estado solo donde hay algo que hacer.

## Decisiones mías donde la crítica deja dos caminos

- Panel F12 («Sin responder»): cambiar el texto (p. ej. «Esperan que los revises»); no se añade escribirle desde el
  panel.
- Panel F26 («Pagos por revisar»): pasa a «De un vistazo», sin rojo.
- Portada F6 (confianza): sube el registro de ONAPI al bloque de confianza (sin dirección ni datos personales) y la
  copia nocturna cifrada como hecho real. **No** se inventa quién está detrás, ni contacto, ni cifras del piloto: eso
  queda pendiente de Alexis.
- Portada F7: el botón de la calculadora abre la app con los datos en la dirección y la app rellena «Nuevo san».
  Dirección: `https://app.misan.do/#/nuevo?cuota=<RD$ entero>&numeros=<n>&frecuencia=<semanal|quincenal|mensual>&primero=<AAAA-MM-DD>`
  (si la app no los entiende, abre «Nuevo san» vacío como hoy).
- Portada F32: enlace «MiSan para Android (piloto)» a `https://misan.do/android/` en el bloque de descarga y en el pie.
- Panel F58 (teléfono y navegador en el reporte) queda para otra vuelta: toca app, base y panel a la vez.

## Reglas que no cambian

- Textos claros a la primera; la palabra es «comisión», nunca «ganancia».
- Nada de testimonios inventados, ni nombrar competidores, ni prometer lo que no funciona.
- ONAPI sí; dirección y datos personales de Alexis, no.
- Datos de prueba inventados; nada real en el repositorio (es público).
- Desde el panel nunca se toca dinero; las intervenciones son último recurso.
- Las marcas fijadas en DESIGN.md (Fraunces + IBM Plex Sans, paleta Flamboyán) se quedan: «overused-font» del
  detector no es un defecto aquí.
- Web y APK iguales. Versión de la app: 0.41.0+149.
