begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.cod(p_san uuid, p_nom text) returns text language sql security definer as $$
  select c.codigo from public.miembros m join public.miembros_invitacion c on c.miembro_id = m.id where m.san_id = p_san and m.nombre = p_nom $$;
create function pg_temp.texto(q int, t text) returns text language sql security definer as $$
  select texto from public.notificaciones where persona_id = pg_temp.p(q) and tipo = t order by creada desc limit 1 $$;
-- guarda el armado: p_c2 y p_c3 son los códigos que se devuelven (o null)
create function pg_temp.armar(san uuid, c2 text, c3 text, nombre3 text default 'Invitado 3') returns void language plpgsql as $f$
begin
  perform public.armar_san(san, '[{"n":1,"fecha":"2027-06-07"},{"n":2,"fecha":"2027-06-14"},{"n":3,"fecha":"2027-06-21"}]'::jsonb,
    jsonb_build_array(
      jsonb_build_object('nombre','Yo','numeros',1,'yo',true,'cobros',jsonb_build_array(jsonb_build_object('n',1,'numeros',1))),
      jsonb_build_object('nombre','Invitado 2','telefono','+18095550102','numeros',1,'codigo',c2,'cobros',jsonb_build_array(jsonb_build_object('n',2,'numeros',1))),
      jsonb_build_object('nombre',nombre3,'telefono','+18095550103','numeros',1,'codigo',c3,'cobros',jsonb_build_array(jsonb_build_object('n',3,'numeros',1)))));
end $f$;

reset role;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000);
select pg_temp.como(pg_temp.p(6));
select set_config('t.s', public.crear_san('{"nombre":"Enlace","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3,"numeros_por_fecha":1,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-06-07","mis_numeros":1}'::jsonb)::text, true);
select pg_temp.armar(current_setting('t.s')::uuid, null, null);
select set_config('t.c2', pg_temp.cod(current_setting('t.s')::uuid, 'Invitado 2'), true);
select set_config('t.c3', pg_temp.cod(current_setting('t.s')::uuid, 'Invitado 3'), true);
select is(current_setting('t.c2') is not null and current_setting('t.c3') is not null and current_setting('t.c2') <> current_setting('t.c3'), true, 'Cada invitado tiene su código');
-- guardar otra vez con los códigos devueltos: no cambian
select pg_temp.armar(current_setting('t.s')::uuid, current_setting('t.c2'), current_setting('t.c3'));
select is(pg_temp.cod(current_setting('t.s')::uuid, 'Invitado 2'), current_setting('t.c2'), 'Al guardar otra vez, el código de Invitado 2 no cambia');
select is(pg_temp.cod(current_setting('t.s')::uuid, 'Invitado 3'), current_setting('t.c3'), 'ni el de Invitado 3');
select is((select count(*)::int from public.invitaciones_del_san(current_setting('t.s')::uuid) where codigo in (current_setting('t.c2'), current_setting('t.c3'))), 2, 'invitaciones_del_san los devuelve');
-- sigue respondiendo ver_invitacion, con números y fecha de cobro
select pg_temp.como(pg_temp.p(4));
select is((select para_nombre || '/' || numeros || '/' || mi_fecha from public.ver_invitacion(current_setting('t.c2'))), 'Invitado 2/1.0/2027-06-14', 'ver_invitacion con el enlace viejo: sus números y su fecha de cobro');
-- guardar con otro nombre para el 3: el código se conserva
select pg_temp.como(pg_temp.p(6));
select pg_temp.armar(current_setting('t.s')::uuid, current_setting('t.c2'), current_setting('t.c3'), 'Otra etiqueta');
select is(pg_temp.cod(current_setting('t.s')::uuid, 'Otra etiqueta'), current_setting('t.c3'), 'El código sigue a la persona aunque cambie la etiqueta');
-- código repetido en el mismo guardado: solo uno lo conserva
select pg_temp.armar(current_setting('t.s')::uuid, current_setting('t.c2'), current_setting('t.c2'));
select is((select count(*)::int from public.invitaciones_del_san(current_setting('t.s')::uuid) where codigo = current_setting('t.c2')), 1, 'Un código repetido en el mismo guardado lo conserva uno solo');
select is((select count(distinct codigo)::int from public.invitaciones_del_san(current_setting('t.s')::uuid)), 2, 'y el otro recibe uno nuevo');
-- código de otro san: se ignora
select set_config('t.o', public.crear_san('{"nombre":"Otro","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3,"numeros_por_fecha":1,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-06-07","mis_numeros":1}'::jsonb)::text, true);
select pg_temp.armar(current_setting('t.o')::uuid, null, null);
select set_config('t.co', pg_temp.cod(current_setting('t.o')::uuid, 'Invitado 2'), true);
select pg_temp.armar(current_setting('t.s')::uuid, current_setting('t.co'), null);
select isnt(pg_temp.cod(current_setting('t.s')::uuid, 'Invitado 2'), current_setting('t.co'), 'Un código de otro san no se usa');
select is(pg_temp.cod(current_setting('t.o')::uuid, 'Invitado 2'), current_setting('t.co'), 'y al otro san no se le quita');
-- aceptar con el enlace: el nombre pasa a ser el de la cuenta, y el aviso lo usa
select set_config('t.cv', pg_temp.cod(current_setting('t.s')::uuid, 'Invitado 2'), true);
select pg_temp.como(pg_temp.p(4));
select public.aceptar_invitacion(current_setting('t.cv'));
reset role;
select is((select m.nombre from public.miembros m where m.san_id = current_setting('t.s')::uuid and m.persona_id = pg_temp.p(4)),
  (select trim(pe.nombre || ' ' || pe.apellido) from public.personas pe where pe.id = pg_temp.p(4)), 'El miembro queda con el nombre de la cuenta');
select is(pg_temp.texto(6, 'invitacion_respondida'), public.nombre_corto((select trim(pe.nombre || ' ' || pe.apellido) from public.personas pe where pe.id = pg_temp.p(4))) || ' aceptó la invitación a Enlace', 'y el aviso usa ese nombre');

select * from finish();
rollback;
