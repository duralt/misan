begin;
create extension if not exists pgtap with schema extensions;
select plan(21);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

-- Marisol (06) organiza un san «igual» de 5 y LLEVA a las otras 4 (sin la app). Las fechas ya pasaron.
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Cinco","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":5,"primer_pago":"2026-11-02","mis_numeros":1}'::jsonb)::text, true);
select public.invitar(current_setting('t.s')::uuid, 'S' || i, null, 1, true) from generate_series(1, 4) i;
select public.sortear_reparto(current_setting('t.s')::uuid);
select public.activar_san(current_setting('t.s')::uuid);
select set_config('t.org', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and rol = 'organizadora'), true);

-- el caso real: en las 4 fechas que cobra una persona que lleva él, su cuota antes no traía ninguna fila
select is((select count(*)::int from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
             cross join lateral public.mis_pagos_de_fecha(f.id) x where f.san_id = current_setting('t.s')::uuid and m.rol <> 'organizadora'),
          4, 'En cada fecha que cobra una persona que lleva él, mis_pagos_de_fecha trae UNA fila');
select is((select count(*)::int from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
             cross join lateral public.mis_pagos_de_fecha(f.id) x where f.san_id = current_setting('t.s')::uuid and m.rol <> 'organizadora'
              and x.propio and x.monto = 1000 and x.estado = 'pendiente' and x.para_miembro_id = c.miembro_id and x.via = 'organizadora'), 4,
          'Cada una es propio, de RD$1000, pendiente y a nombre de quien cobra');
select is((select count(*)::int from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
             cross join lateral public.mis_pagos_de_fecha(f.id) x where f.san_id = current_setting('t.s')::uuid and m.rol = 'organizadora'),
          0, 'En su propia fecha no paga nada');
select is((select count(*)::int from public.estado_cuotas e where e.san_id = current_setting('t.s')::uuid and e.miembro_id = current_setting('t.org')::uuid and not e.al_dia and e.debe > 0),
          4, 'Y las 4 cuotas figuran como por pagar');

-- las demás personas pagan por anotar_pago_por (confirmado en el acto) y quien organiza usa el atajo en su cuota
do $$
declare r record; v_s uuid := current_setting('t.s')::uuid;
begin
  for r in select f.id as fid, c.miembro_id as cm, m.rol from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
            where f.san_id = v_s order by f.n loop
    perform public.anotar_pago_por(r.fid, x.id) from public.miembros x where x.san_id = v_s and x.sin_app and x.id <> r.cm;
  end loop;
end $$;
select lives_ok($$ select public.enviar_pago(f.id, c.miembro_id, 1000) from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
                    where f.san_id = current_setting('t.s')::uuid and m.rol <> 'organizadora' order by f.n limit 1 $$, 'Quien organiza envía su cuota a quien lleva');
select is((select estado::text from public.pagos where de_miembro_id = current_setting('t.org')::uuid), 'confirmado', 'Queda confirmada de una vez');
select is((select revisado_por from public.pagos where de_miembro_id = current_setting('t.org')::uuid), 'a0000000-0000-4000-8000-000000000006'::uuid, 'revisada por quien la envió');
select is((select count(*)::int from public.notificaciones where tipo = 'pago_enviado'), 0, 'y sin ningún aviso');
select throws_ok($$ select public.enviar_pago(f.id, c.miembro_id, 1000) from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
                    where f.san_id = current_setting('t.s')::uuid and m.rol <> 'organizadora' order by f.n limit 1 $$, 'P0001', 'Ese pago ya está confirmado', 'Enviarla dos veces se niega');
select is((select (select estado from public.mis_pagos_de_fecha(f.id)) from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
            where f.san_id = current_setting('t.s')::uuid and m.rol <> 'organizadora' order by f.n limit 1), 'confirmado', 'mis_pagos_de_fecha la muestra confirmada');
select lives_ok($$ select public.enviar_pago(f.id, c.miembro_id, 1000) from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
                    where f.san_id = current_setting('t.s')::uuid and m.rol <> 'organizadora' and not exists (select 1 from public.pagos g where g.fecha_id = f.id and g.de_miembro_id = current_setting('t.org')::uuid) $$,
            'Las otras 3 cuotas también');
select is((select count(*)::int from public.estado_cuotas e where e.san_id = current_setting('t.s')::uuid and e.miembro_id = current_setting('t.org')::uuid and e.debe > 0 and e.al_dia),
          4, 'Ya no hay cuotas por pagar de quien organiza');

-- lo que juntó para cada persona (3 cuotas ajenas) se lo pasa con un traspaso y todo cuadra en cero
select public.revisar_pago(public.registrar_traspaso(f.id, c.miembro_id, 3000), 'confirmado')
  from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
 where f.san_id = current_setting('t.s')::uuid and m.rol <> 'organizadora';
select is((select count(*)::int from public.pagos g join public.fechas f on f.id = g.fecha_id where f.san_id = current_setting('t.s')::uuid and g.estado <> 'confirmado'), 0, 'No queda ningún pago sin confirmar');
select is((select count(*)::int from public.cuadre_san(current_setting('t.s')::uuid)), 5, 'El cuadre trae las 5 personas');
select is((select count(*)::int from public.cuadre_san(current_setting('t.s')::uuid) where saldo <> 0), 0, 'y todas en cero');
select is((select sum(pagado)::int - sum(cobrado)::int from public.cuadre_san(current_setting('t.s')::uuid)), 0, 'Lo pagado es igual a lo cobrado');

-- nadie más usa el atajo, y las filas normales no son «propio»
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s2', public.crear_san('{"nombre":"Tres","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3,"primer_pago":"2026-11-02","mis_numeros":1}'::jsonb)::text, true);
select public.invitar(current_setting('t.s2')::uuid, 'Darío', '809-555-0002', 1);
select public.invitar(current_setting('t.s2')::uuid, 'Sin app', null, 1, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.s2')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.sortear_reparto(current_setting('t.s2')::uuid);
select public.activar_san(current_setting('t.s2')::uuid);
select set_config('t.fs', (select f.id::text from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id where f.san_id = current_setting('t.s2')::uuid and m.sin_app), true);
select set_config('t.ms', (select id::text from public.miembros where san_id = current_setting('t.s2')::uuid and sin_app), true);
select set_config('t.fa', (select f.id::text from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id where f.san_id = current_setting('t.s2')::uuid and m.rol = 'organizadora'), true);
select set_config('t.fd', (select f.id::text from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id where f.san_id = current_setting('t.s2')::uuid and m.persona_id = 'a0000000-0000-4000-8000-000000000002'), true);
select is((select propio from public.mis_pagos_de_fecha(current_setting('t.fs')::uuid)), true, 'Quien organiza ve su cuota como propio');
select is((select propio from public.mis_pagos_de_fecha(current_setting('t.fd')::uuid)), false, 'y la que le paga a una persona con la app, no');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select is((select propio from public.mis_pagos_de_fecha(current_setting('t.fs')::uuid)), false, 'Darío paga a quien organiza (fila normal, no propio)');
select throws_ok($$ select public.enviar_pago(current_setting('t.fs')::uuid, current_setting('t.ms')::uuid, 1000) $$, 'P0001', 'A esa persona no le toca cobrar en esa fecha', 'Darío no usa el atajo hacia la persona sin la app');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.enviar_pago(current_setting('t.fs')::uuid, current_setting('t.ms')::uuid, 1000) $$, 'P0001', 'No eres miembro de este san', 'Ni una cuenta de afuera');
select * from finish();
rollback;
