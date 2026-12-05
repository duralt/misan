-- Corre esto en la base REAL antes de subir las migraciones 20261205180000, 20261205200000, 20261205220000 20261205233000 20261206001000 y 20261206100000.
-- Cada fila debe dar 0; si no, esas filas harían fallar la restricción nueva.
select 'miembros con cantidad que no es ½ ni entera' as revisar, count(*) as filas
  from public.miembros where not (numeros = 0.5 or (numeros >= 1 and numeros = trunc(numeros)))
union all
select 'cobros con cantidad que no es ½ ni entera', count(*)
  from public.cobros where not (numeros = 0.5 or (numeros >= 1 and numeros = trunc(numeros)))
union all
select 'plantilla_miembros con cantidad que no es ½ ni entera', count(*)
  from public.plantilla_miembros where not (numeros = 0.5 or (numeros >= 1 and numeros = trunc(numeros)))
union all
select 'respuestas_renovacion con cantidad que no es ½ ni entera', count(*)
  from public.respuestas_renovacion
 where numeros is not null and not (numeros = 0.5 or (numeros >= 1 and numeros = trunc(numeros)))
union all
select 'miembros con cobros en más de una fecha', count(*)
  from (select miembro_id from public.cobros group by miembro_id having count(*) > 1) x
union all
select 'miembros de sanes que se rifan con números distintos a una entrega (no podrían activarse)', count(*)
  from public.miembros m join public.sanes s on s.id = m.san_id
 where s.orden = 'rifa_cada_entrega' and s.estado = 'formando' and m.estado in ('invitado', 'activo')
   and m.numeros <> s.numeros_por_fecha
union all
select 'sorteos de lista (fecha_id nulo) guardados antes de DB7: quedan sin huella ni foto', count(*)
  from public.sorteos where fecha_id is null and huella is null
union all
select 'invitaciones sin responder en sanes por sorteo que ya tienen sorteo (revisar si hay que retirarlas)', count(*)
  from public.miembros m join public.sanes s on s.id = m.san_id
 where m.estado = 'invitado' and s.orden = 'sorteo_app' and s.estado = 'formando'
   and exists (select 1 from public.sorteos o where o.san_id = s.id and o.fecha_id is null)
union all
select 'sanes por sorteo en la app ya activos sin ningún sorteo guardado (arrancaron sin sortear)', count(*)
  from public.sanes s
 where s.orden = 'sorteo_app' and s.estado <> 'formando'
   and not exists (select 1 from public.sorteos o where o.san_id = s.id and o.fecha_id is null)
union all
select 'teléfonos que no cumplen +dígitos (E.164) en ' || x.tabla, count(*)
  from (
    select 'personas_privado' as tabla, telefono from public.personas_privado
    union all select 'miembros_contacto', telefono from public.miembros_contacto
    union all select 'divisiones', telefono from public.divisiones
    union all select 'plantilla_miembros', telefono from public.plantilla_miembros
  ) x
 where x.telefono is not null and x.telefono !~ '^\+[1-9][0-9]{7,14}$'
 group by x.tabla;
