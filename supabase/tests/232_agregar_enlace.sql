begin;
create extension if not exists pgtap with schema extensions;
select plan(29);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.nom(mid uuid) returns text language sql security definer as $$ select nombre from public.miembros where id = mid $$;
create function pg_temp.est(mid uuid) returns text language sql security definer as $$ select estado::text from public.miembros where id = mid $$;
create function pg_temp.cod(mid uuid) returns text language sql security definer as $$ select codigo from public.miembros_invitacion where miembro_id = mid $$;
create function pg_temp.tope(q int) returns int language sql security definer as $$
  select coalesce(sum(n), 0)::int from public.topes_diarios where persona_id = pg_temp.p(q) and tipo = 'personas' $$;
create function pg_temp.nuevo(orden text, cupo int) returns uuid language plpgsql as $f$
begin
  perform pg_temp.como(pg_temp.p(6));
  return public.crear_san(jsonb_build_object('nombre','Enlaces','modalidad','igual','frecuencia','semanal','dias',jsonb_build_array(1),
    'cuota',1000,'cupo',cupo,'orden',orden,'primer_pago','2027-06-07','mis_numeros',1));
end $f$;
-- armado de 4 con tres enlaces/personas: a (miembro a), b (miembro b) y uno nuevo sin teléfono
create function pg_temp.armar(p_san uuid, ma uuid, mb uuid, pedido_a boolean default false, extra jsonb default '{}') returns void language plpgsql as $f$
begin
  perform public.armar_san(p_san,
    '[{"n":1,"fecha":"2027-06-07"},{"n":2,"fecha":"2027-06-14"},{"n":3,"fecha":"2027-06-21"},{"n":4,"fecha":"2027-06-28"}]'::jsonb,
    jsonb_build_array(
      jsonb_build_object('nombre','Yo','numeros',1,'yo',true,'cobros',jsonb_build_array(jsonb_build_object('n',1,'numeros',1))),
      jsonb_build_object('miembro_id',ma,'numeros',1,'cobros',jsonb_build_array(jsonb_build_object('n',2,'numeros',1,'pedido',pedido_a))),
      jsonb_build_object('miembro_id',mb,'numeros',1,'cobros',jsonb_build_array(jsonb_build_object('n',3,'numeros',1))),
      jsonb_build_object('nombre','Nuevo','numeros',1,'cobros',jsonb_build_array(jsonb_build_object('n',4,'numeros',1))) || extra));
end $f$;

reset role;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000);
select set_config('t.s', pg_temp.nuevo('a_mano', 4)::text, true);

-- agregar_enlace
select set_config('t.a', (select miembro_id::text from public.agregar_enlace(current_setting('t.s')::uuid, 1)), true);
select is(pg_temp.nom(current_setting('t.a')::uuid), 'Invitación 1', 'Sin etiqueta: «Invitación 1»');
select is(length(pg_temp.cod(current_setting('t.a')::uuid)), 16, 'y nace con su código');
select set_config('t.b', (select miembro_id::text from public.agregar_enlace(current_setting('t.s')::uuid, 1, '  Mamá ')), true);
select is(pg_temp.nom(current_setting('t.b')::uuid), 'Mamá', 'Con etiqueta: la etiqueta recortada');
select set_config('t.c', (select miembro_id::text from public.agregar_enlace(current_setting('t.s')::uuid, 1)), true);
select is(pg_temp.nom(current_setting('t.c')::uuid), 'Invitación 2', 'La siguiente sin etiqueta usa el menor número libre');
select throws_ok($$ select * from public.agregar_enlace(current_setting('t.s')::uuid, 1, repeat('x', 61)) $$, 'P0001', 'El nombre va hasta 60 letras', 'Etiqueta de más de 60 letras');
select throws_ok($$ select * from public.agregar_enlace(current_setting('t.s')::uuid, 1) $$, 'P0001', 'Solo quedan 0 números', 'Los números ya están reservados: no caben más');
select is((select count(*)::int from public.invitaciones_del_san(current_setting('t.s')::uuid)), 3, 'invitaciones_del_san trae a quienes se crearon con agregar_enlace');
select is((select count(*)::int from public.miembros_contacto c join public.miembros m on m.id = c.miembro_id where m.san_id = current_setting('t.s')::uuid and m.rol = 'miembro'), 0, 'Sin teléfono: no hay contacto');
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select * from public.agregar_enlace(current_setting('t.s')::uuid, 1) $$, 'P0001', 'Solo quien organiza puede invitar', 'Una ajena no agrega enlaces');
select pg_temp.como(pg_temp.p(6));
select public.retirar_invitacion(current_setting('t.s')::uuid, current_setting('t.c')::uuid);
select lives_ok($$ select * from public.agregar_enlace(current_setting('t.s')::uuid, 1) $$, 'Retirar un enlace libera sus números');
select set_config('t.c', (select miembro_id::text from public.invitaciones_del_san(current_setting('t.s')::uuid) where nombre = 'Invitación 2'), true);
select is(pg_temp.tope(6), 4, 'El tope diario de personas contó los 4 enlaces creados');

-- acepta antes de «Listo»
select pg_temp.como(pg_temp.p(2));
select set_config('t.ca', pg_temp.cod(current_setting('t.a')::uuid), true);
select is((select numeros from public.ver_invitacion(current_setting('t.ca'))), 1.0, 'ver_invitacion con el enlace: sus números');
select public.aceptar_invitacion(current_setting('t.ca'));
select is(pg_temp.est(current_setting('t.a')::uuid) || '/' || pg_temp.nom(current_setting('t.a')::uuid), 'activo/Darío Santos', 'Acepta antes de «Listo»: activo con el nombre de su cuenta');
select pg_temp.como(pg_temp.p(6));
select set_config('t.cb', pg_temp.cod(current_setting('t.b')::uuid), true);
select throws_ok($$ select pg_temp.armar(current_setting('t.s')::uuid, current_setting('t.b')::uuid, current_setting('t.c')::uuid) $$, 'P0001', 'Falta incluir a Darío Santos: ya entró al san', 'Si quien ya entró no viene en la lista, no se guarda');
select throws_ok($$ select pg_temp.armar(current_setting('t.s')::uuid, current_setting('t.a')::uuid, 'a0000000-0000-4000-8000-0000000000ff') $$, 'P0001', 'Esa persona no es de este san', 'miembro_id que no existe');
select throws_ok($$ select pg_temp.armar(current_setting('t.s')::uuid, current_setting('t.a')::uuid, current_setting('t.a')::uuid) $$, 'P0001', 'Esa persona no es de este san', 'miembro_id repetido');
select throws_ok($$ select pg_temp.armar(current_setting('t.s')::uuid, current_setting('t.a')::uuid, (select id from public.miembros where san_id = current_setting('t.s')::uuid and rol = 'organizadora')) $$, 'P0001', 'Esa persona no es de este san', 'miembro_id de la organizadora');
select set_config('t.o', pg_temp.nuevo('a_mano', 4)::text, true);
select set_config('t.ajeno', (select miembro_id::text from public.agregar_enlace(current_setting('t.o')::uuid, 1)), true);
select throws_ok($$ select pg_temp.armar(current_setting('t.s')::uuid, current_setting('t.a')::uuid, current_setting('t.ajeno')::uuid) $$, 'P0001', 'Esa persona no es de este san', 'miembro_id de otro san');
-- «Listo» con el turno que eligió la persona
select pg_temp.armar(current_setting('t.s')::uuid, current_setting('t.a')::uuid, current_setting('t.b')::uuid, true);
select is(pg_temp.cod(current_setting('t.b')::uuid), current_setting('t.cb'), '«Listo» conserva el código de quien aún no acepta');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.s')::uuid and rol = 'miembro'), 3, 'y no duplica filas (a, b y el nuevo; Invitación 2 se descartó)');
select is((select pedido_por from public.cobros k join public.fechas f on f.id = k.fecha_id where k.miembro_id = current_setting('t.a')::uuid and f.san_id = current_setting('t.s')::uuid), 'organiza', 'El turno marcado «pedido» sin antecedente queda como de quien organiza');
reset role;
update public.cobros set pedido_por = 'persona' where miembro_id = current_setting('t.a')::uuid;
select pg_temp.como(pg_temp.p(6));
select pg_temp.armar(current_setting('t.s')::uuid, current_setting('t.a')::uuid, current_setting('t.b')::uuid, true);
select is((select pedido_por from public.cobros k join public.fechas f on f.id = k.fecha_id where k.miembro_id = current_setting('t.a')::uuid and f.san_id = current_setting('t.s')::uuid), 'persona', 'El turno que eligió la persona no se pierde al guardar');
select is((select numeros from public.miembros where id = current_setting('t.a')::uuid), 1.0, 'Los números se actualizan con lo que viene');
-- mi_fecha después de «Listo», con el enlace de quien aún no acepta
select pg_temp.como(pg_temp.p(3));
select is((select mi_fecha from public.ver_invitacion(current_setting('t.cb'))), '2027-06-21'::date, 'mi_fecha: la fecha de su turno ya existe tras «Listo»');
select public.aceptar_invitacion(current_setting('t.cb'));
select is(pg_temp.nom(current_setting('t.b')::uuid), 'Junior Rosario', 'B acepta: nombre de la cuenta');
select is(pg_temp.tope(6), 7, 'El tope diario no vuelve a contar a quien ya tenía fila: solo suma al nuevo de cada guardado (4 enlaces + 1 de otro san + 2)');

-- en un san por sorteo también se crean enlaces y se puede aceptar antes
select pg_temp.como(pg_temp.p(6));
select set_config('t.z', pg_temp.nuevo('sorteo_app', 4)::text, true);
select set_config('t.za', (select miembro_id::text from public.agregar_enlace(current_setting('t.z')::uuid, 1)), true);
select pg_temp.como(pg_temp.p(4));
select lives_ok($$ select public.aceptar_invitacion(pg_temp.cod(current_setting('t.za')::uuid)) $$, 'Sorteo: se acepta antes del armado');
select is(pg_temp.est(current_setting('t.za')::uuid), 'activo', 'y queda activo');
-- armar_san sin miembro_id sigue pidiendo nombre
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.armar_san(current_setting('t.o')::uuid, '[]'::jsonb, '[{"numeros":1}]'::jsonb) $$, 'P0001', null, 'Sin miembro_id, el nombre sigue siendo obligatorio (o el armado no cuadra)');

select * from finish();
rollback;
