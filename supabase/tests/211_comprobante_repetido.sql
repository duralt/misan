begin;
create extension if not exists pgtap with schema extensions;
select plan(13);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.mk(p_nom text, p_org uuid, p_otros uuid[]) returns uuid language plpgsql as $f$
declare s uuid; c text; u uuid;
begin
  perform pg_temp.como(p_org);
  s := public.crear_san(jsonb_build_object('nombre', p_nom, 'modalidad', 'igual', 'frecuencia', 'semanal', 'dias', '[1]'::jsonb, 'cuota', 1000,
        'cupo', 1 + cardinality(p_otros), 'primer_pago', '2026-11-02', 'mis_numeros', 1, 'entran_solos', true));
  select clave into c from public.sanes where id = s;
  foreach u in array p_otros loop perform pg_temp.como(u); perform public.unirse_con_clave(c, 1); end loop;
  perform pg_temp.como(p_org);
  perform public.sortear_reparto(s);
  perform public.activar_san(s);
  return s;
end $f$;

-- Los sanes de ejemplo ya no estorban.
update public.sanes set estado = 'terminado' where estado = 'activo';
update public.pagos set estado = 'confirmado' where estado = 'enviado';
-- San 1: Marisol (06), Darío (02), Junior (03). San 2 ajeno a Marisol: Ana Lucía (04) y Eddy (05).
select set_config('t.s1', pg_temp.mk('Uno', 'a0000000-0000-4000-8000-000000000006', array['a0000000-0000-4000-8000-000000000002'::uuid, 'a0000000-0000-4000-8000-000000000003'::uuid])::text, true);
select set_config('t.s2', pg_temp.mk('Dos', 'a0000000-0000-4000-8000-000000000004', array['a0000000-0000-4000-8000-000000000005'::uuid])::text, true);
reset role;
create function pg_temp.fe(p_san text, p_cobra uuid) returns uuid language sql as $f$
  select f.id from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
   where f.san_id = p_san::uuid and m.persona_id = p_cobra $f$;
create function pg_temp.mi(p_san text, p_p uuid) returns uuid language sql as $f$ select id from public.miembros where san_id = p_san::uuid and persona_id = p_p $f$;
-- archivos: A y A' son el mismo contenido (misma huella) con rutas distintas; B es otro
insert into storage.objects (bucket_id, name, owner, metadata) values
 ('capturas', 'a0000000-0000-4000-8000-000000000002/a1.jpg', 'a0000000-0000-4000-8000-000000000002', '{"eTag":"\"aaa\""}'),
 ('capturas', 'a0000000-0000-4000-8000-000000000002/a2.jpg', 'a0000000-0000-4000-8000-000000000002', '{"eTag":"\"aaa\""}'),
 ('capturas', 'a0000000-0000-4000-8000-000000000002/b.jpg',  'a0000000-0000-4000-8000-000000000002', '{"eTag":"\"bbb\""}'),
 ('capturas', 'a0000000-0000-4000-8000-000000000003/a3.jpg', 'a0000000-0000-4000-8000-000000000003', '{"eTag":"\"aaa\""}'),
 ('capturas', 'a0000000-0000-4000-8000-000000000005/a4.jpg', 'a0000000-0000-4000-8000-000000000005', '{"eTag":"\"aaa\""}');

-- Darío paga a Marisol y a Junior con el MISMO archivo (dos rutas).
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.enviar_pago(pg_temp.fe(current_setting('t.s1'), 'a0000000-0000-4000-8000-000000000006'), pg_temp.mi(current_setting('t.s1'), 'a0000000-0000-4000-8000-000000000006'), 1000, 'a0000000-0000-4000-8000-000000000002/a1.jpg');
select public.enviar_pago(pg_temp.fe(current_setting('t.s1'), 'a0000000-0000-4000-8000-000000000003'), pg_temp.mi(current_setting('t.s1'), 'a0000000-0000-4000-8000-000000000003'), 1000, 'a0000000-0000-4000-8000-000000000002/a2.jpg');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select repetido from public.pagos_por_confirmar()), true, 'Marisol: el pago con archivo repetido sale señalado');
select matches((select repetido_donde from public.pagos_por_confirmar()), '^cuota del \d+ nov$', 'con «cuota del …» y sin más (misma persona)');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select is((select repetido from public.pagos_por_confirmar()), true, 'Junior: el otro pago también se señala');
-- con huella distinta
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
reset role;
update public.pagos set captura_path = 'a0000000-0000-4000-8000-000000000002/b.jpg' where para_miembro_id = pg_temp.mi(current_setting('t.s1'), 'a0000000-0000-4000-8000-000000000003');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select repetido from public.pagos_por_confirmar()), false, 'Con archivos distintos no se señala');
select is((select captura_huella from public.pagos where para_miembro_id = pg_temp.mi(current_setting('t.s1'), 'a0000000-0000-4000-8000-000000000003') limit 1), 'bbb', 'La huella se guarda sin comillas');
-- sin captura
reset role;
update public.pagos set captura_path = null where para_miembro_id = pg_temp.mi(current_setting('t.s1'), 'a0000000-0000-4000-8000-000000000003');
select is((select captura_huella from public.pagos where para_miembro_id = pg_temp.mi(current_setting('t.s1'), 'a0000000-0000-4000-8000-000000000003')), null, 'Sin captura no hay huella');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select is((select repetido from public.pagos_por_confirmar()), false, 'y el pago sin captura no es repetido');

-- Junior paga a Marisol con el mismo contenido (otra persona, mismo san).
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.enviar_pago(pg_temp.fe(current_setting('t.s1'), 'a0000000-0000-4000-8000-000000000006'), pg_temp.mi(current_setting('t.s1'), 'a0000000-0000-4000-8000-000000000006'), 1000, 'a0000000-0000-4000-8000-000000000003/a3.jpg');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select count(*)::int from public.pagos_por_confirmar() where repetido), 2, 'Marisol ve los dos señalados');
select ok((select bool_or(repetido_donde ~ '\(lo envió otra persona\)$') from public.pagos_por_confirmar()), 'y dice que lo envió otra persona');

-- Eddy (de otro san) usa el mismo archivo: Marisol no está en ese san.
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select public.enviar_pago(pg_temp.fe(current_setting('t.s2'), 'a0000000-0000-4000-8000-000000000004'), pg_temp.mi(current_setting('t.s2'), 'a0000000-0000-4000-8000-000000000004'), 1000, 'a0000000-0000-4000-8000-000000000005/a4.jpg');
reset role;
update public.pagos set enviado = now() + interval '1 hour' where de_miembro_id = pg_temp.mi(current_setting('t.s2'), 'a0000000-0000-4000-8000-000000000005');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select is((select repetido_donde from public.pagos_por_confirmar()), 'otro san', 'Ana Lucía: el otro pago es de un san donde no está, «otro san»');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select ok((select bool_or(repetido_donde = 'otro san') from public.pagos_por_confirmar()), 'Marisol también ve «otro san» (sin nombre ni fecha)');
-- quien no revisa no ve nada
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select is((select count(*)::int from public.pagos_por_confirmar()), 0, 'Quien solo paga no ve pagos por confirmar');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select is((select count(*)::int from public.pagos_por_confirmar()), 0, 'Una persona de afuera tampoco');
select * from finish();
rollback;
