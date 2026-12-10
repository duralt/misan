-- DB31: cambiar de turno entre dos personas. Hace falta el sí de quien recibe el pedido (B) y de quien organiza (O).
-- Estados: pedido (falta B) -> por_aprobar (falta O) -> aceptado; finales alternos: rechazado, cancelado.
-- Si al aceptar o aprobar una regla ya no se cumple, la llamada falla con el motivo y el cambio sigue en su estado
-- (un error deshace la llamada entera); se cierra con «No aprobar» o lo retira A.

alter table public.cambios_turno drop constraint if exists cambios_turno_estado_check;
alter table public.cambios_turno add constraint cambios_turno_estado_check
  check (estado in ('pedido', 'por_aprobar', 'aceptado', 'rechazado', 'cancelado'));
alter table public.cambios_turno
  add column respondido_en timestamptz,
  add column resuelto_en timestamptz,
  add column rechazado_por uuid references public.personas (id);

insert into public.topes_limites (tipo, limite, descripcion) values ('cambios', 5, '5 pedidos de cambio de turno');

-- Reglas comunes: devuelve el motivo por el que no se pueden cambiar estos dos cobros, o null si se puede.
create function public.cambio_regla(p_fecha_de uuid, p_miembro_de uuid, p_fecha_con uuid, p_miembro_con uuid, p_cambio uuid)
returns text language plpgsql stable security definer set search_path = '' as $$
begin
  if exists (select 1 from public.fechas f where f.id in (p_fecha_de, p_fecha_con) and f.fecha <= public.hoy_rd()) then
    return 'Solo se cambian turnos de fechas que no han llegado';
  end if;
  if exists (select 1 from public.fechas f where f.id in (p_fecha_de, p_fecha_con) and f.entregada)
     or exists (select 1 from public.pagos p
                 where p.estado in ('enviado', 'confirmado')
                   and ((p.fecha_id = p_fecha_de and p.para_miembro_id = p_miembro_de)
                     or (p.fecha_id = p_fecha_con and p.para_miembro_id = p_miembro_con))) then
    return 'Ese turno ya tiene pagos: no se puede cambiar';
  end if;
  if (select c.numeros from public.cobros c where c.fecha_id = p_fecha_de and c.miembro_id = p_miembro_de)
     is distinct from
     (select c.numeros from public.cobros c where c.fecha_id = p_fecha_con and c.miembro_id = p_miembro_con) then
    return 'Solo se pueden cambiar turnos entre quienes llevan los mismos números';
  end if;
  if exists (select 1 from public.cambios_turno t
              where t.estado in ('pedido', 'por_aprobar') and t.id is distinct from p_cambio
                and ((t.fecha_de_id = p_fecha_de and t.de_miembro_id = p_miembro_de) or (t.fecha_con_id = p_fecha_de and t.con_miembro_id = p_miembro_de)
                  or (t.fecha_de_id = p_fecha_con and t.de_miembro_id = p_miembro_con) or (t.fecha_con_id = p_fecha_con and t.con_miembro_id = p_miembro_con))) then
    return 'Ya hay un cambio pendiente con ese turno';
  end if;
  return null;
end;
$$;
revoke all on function public.cambio_regla(uuid, uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- Hace el cambio: valida, intercambia los cobros, anota el movimiento y avisa a A y B.
create function public.cambio_cerrar(p_cambio uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  x public.cambios_turno;
  v_msg text;
  v_antes jsonb;
  v_fa date; v_fb date;
  v_san text;
  v_dato jsonb;
begin
  select * into x from public.cambios_turno where id = p_cambio for update;
  v_msg := public.cambio_regla(x.fecha_de_id, x.de_miembro_id, x.fecha_con_id, x.con_miembro_id, x.id);
  if v_msg is not null then raise exception '%', v_msg; end if;
  v_antes := public.cobros_de(x.san_id);
  perform set_config('misan.tipo_mov', 'cambio_aprobado', true);
  begin
    update public.cobros set fecha_id = x.fecha_con_id where fecha_id = x.fecha_de_id and miembro_id = x.de_miembro_id;
    update public.cobros set fecha_id = x.fecha_de_id where fecha_id = x.fecha_con_id and miembro_id = x.con_miembro_id;
  exception when unique_violation then
    raise exception 'No se puede cambiar: ya cobra en esa fecha';
  end;
  perform set_config('misan.tipo_mov', '', true);
  perform public.mover_registrado(x.san_id, v_antes);
  update public.cambios_turno set estado = 'aceptado', resuelto_en = now(), resuelto_por = auth.uid() where id = x.id;
  select f.fecha into v_fa from public.fechas f where f.id = x.fecha_de_id;
  select f.fecha into v_fb from public.fechas f where f.id = x.fecha_con_id;
  v_san := public.san_nombre(x.san_id);
  v_dato := jsonb_build_object('san_id', x.san_id, 'cambio_id', x.id);
  perform public.aviso((select m.persona_id from public.miembros m where m.id = x.de_miembro_id), 'cambio_aceptado',
    format('Se aprobó el cambio en %s: ahora cobras el %s (antes el %s).', v_san, public.dia_corto(v_fb), public.dia_corto(v_fa)), v_dato);
  perform public.aviso((select m.persona_id from public.miembros m where m.id = x.con_miembro_id), 'cambio_aceptado',
    format('Se aprobó el cambio en %s: ahora cobras el %s (antes el %s).', v_san, public.dia_corto(v_fa), public.dia_corto(v_fb)), v_dato);
end;
$$;
revoke all on function public.cambio_cerrar(uuid) from public, anon, authenticated;

-- Cierra un cambio como rechazado y avisa: a A, y a B si ya había respondido que sí.
create function public.cambio_rechazar(p_cambio uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  x public.cambios_turno;
  v_quien text := public.quien_corto(auth.uid());
  v_san text;
  v_dato jsonb;
begin
  select * into x from public.cambios_turno where id = p_cambio for update;
  update public.cambios_turno set estado = 'rechazado', rechazado_por = auth.uid(), resuelto_en = now(), resuelto_por = auth.uid() where id = x.id;
  v_san := public.san_nombre(x.san_id);
  v_dato := jsonb_build_object('san_id', x.san_id, 'cambio_id', x.id);
  perform public.aviso((select m.persona_id from public.miembros m where m.id = x.de_miembro_id), 'cambio_rechazado',
    format('%s no aceptó el cambio de turno en %s. Tu turno sigue el %s.', v_quien, v_san,
           public.dia_corto((select f.fecha from public.fechas f where f.id = x.fecha_de_id))), v_dato);
  if x.respondido_en is not null then
    perform public.aviso((select m.persona_id from public.miembros m where m.id = x.con_miembro_id), 'cambio_rechazado',
      format('%s no aceptó el cambio de turno en %s. Tu turno sigue el %s.', v_quien, v_san,
             public.dia_corto((select f.fecha from public.fechas f where f.id = x.fecha_con_id))), v_dato);
  end if;
end;
$$;
revoke all on function public.cambio_rechazar(uuid) from public, anon, authenticated;

-- Turnos con los que puedo cambiar el mío (ya filtrados por las reglas).
create function public.turnos_para_cambiar(p_fecha_mia uuid)
returns table (miembro_id uuid, nombre text, fecha_id uuid, fecha date, numeros numeric)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare v_san uuid; v_yo uuid;
begin
  perform public.quien();
  select f.san_id into v_san from public.fechas f where f.id = p_fecha_mia;
  select m.id into v_yo from public.miembros m
    where m.san_id = v_san and m.persona_id = auth.uid() and m.estado = 'activo'
      and exists (select 1 from public.cobros c where c.fecha_id = p_fecha_mia and c.miembro_id = m.id);
  if v_yo is null then return; end if;
  return query
    select m.id, public.nombre_corto(m.nombre), f.id, f.fecha, c.numeros
      from public.cobros c
      join public.fechas f on f.id = c.fecha_id
      join public.miembros m on m.id = c.miembro_id
     where f.san_id = v_san and c.miembro_id <> v_yo and f.id <> p_fecha_mia
       and public.cambio_regla(p_fecha_mia, v_yo, f.id, m.id, null) is null
     order by f.fecha, m.nombre;
end;
$$;
revoke all on function public.turnos_para_cambiar(uuid) from public, anon;
grant execute on function public.turnos_para_cambiar(uuid) to authenticated;

create or replace function public.pedir_cambio(p_fecha_mia uuid, p_con_miembro uuid, p_fecha_suya uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_san uuid; v_san2 uuid; v_yo uuid; v_id uuid; v_msg text;
  v_org uuid; v_b record; v_estado text; v_sanombre text; v_fa date; v_fb date; v_a text; v_dato jsonb;
begin
  perform public.quien();
  select f.san_id, f.fecha into v_san, v_fa from public.fechas f where f.id = p_fecha_mia;
  select f.san_id, f.fecha into v_san2, v_fb from public.fechas f where f.id = p_fecha_suya;
  if v_san is null or v_san is distinct from v_san2 then raise exception 'Las fechas tienen que ser del mismo san'; end if;
  select m.id, public.nombre_corto(m.nombre) into v_yo, v_a from public.miembros m
   where m.san_id = v_san and m.persona_id = auth.uid() and m.estado = 'activo';
  if v_yo is null then raise exception 'No eres miembro de este san'; end if;
  if p_con_miembro = v_yo then raise exception 'No puedes cambiar contigo mismo'; end if;
  if not exists (select 1 from public.cobros c where c.fecha_id = p_fecha_mia and c.miembro_id = v_yo) then
    raise exception 'Tú no cobras en esa fecha';
  end if;
  if not exists (select 1 from public.cobros c where c.fecha_id = p_fecha_suya and c.miembro_id = p_con_miembro) then
    raise exception 'Esa persona no cobra en esa fecha';
  end if;
  v_msg := public.cambio_regla(p_fecha_mia, v_yo, p_fecha_suya, p_con_miembro, null);
  if v_msg is not null then raise exception '%', v_msg; end if;
  perform public.usar_tope('cambios');
  select m.persona_id, m.sin_app into v_b from public.miembros m where m.id = p_con_miembro;
  select s.organizadora_id into v_org from public.sanes s where s.id = v_san;
  v_estado := case when v_b.sin_app or v_b.persona_id is null then 'por_aprobar' else 'pedido' end;
  insert into public.cambios_turno (san_id, de_miembro_id, con_miembro_id, fecha_de_id, fecha_con_id, estado)
  values (v_san, v_yo, p_con_miembro, p_fecha_mia, p_fecha_suya, v_estado)
  returning id into v_id;
  v_sanombre := public.san_nombre(v_san);
  v_dato := jsonb_build_object('san_id', v_san, 'cambio_id', v_id);
  if v_estado = 'pedido' then
    perform public.aviso(v_b.persona_id, 'cambio_pedido',
      format('%s quiere cambiar su turno del %s por el tuyo del %s en %s. Responde.', v_a, public.dia_corto(v_fa), public.dia_corto(v_fb), v_sanombre), v_dato);
  elsif v_org is distinct from auth.uid() then
    perform public.aviso(v_org, 'cambio_por_aprobar',
      format('%s y %s quieren cambiar sus turnos en %s (%s ↔ %s). Falta tu aprobación.',
             v_a, public.nombre_corto((select m.nombre from public.miembros m where m.id = p_con_miembro)), v_sanombre, public.dia_corto(v_fa), public.dia_corto(v_fb)), v_dato);
  end if;
  return v_id;
end;
$$;

create function public.responder_cambio(p_cambio uuid, p_acepta boolean)
returns text language plpgsql security definer set search_path = '' as $$
declare
  x public.cambios_turno;
  v_org uuid; v_a_persona uuid; v_b_persona uuid; v_msg text;
begin
  perform public.quien();
  select * into x from public.cambios_turno where id = p_cambio for update;
  if not found then raise exception 'Ese cambio no existe'; end if;
  select m.persona_id into v_b_persona from public.miembros m where m.id = x.con_miembro_id;
  if v_b_persona is distinct from auth.uid() then raise exception 'Solo responde quien recibe el pedido'; end if;
  if x.estado <> 'pedido' then raise exception 'Ese cambio ya no espera tu respuesta'; end if;
  if p_acepta is null then raise exception 'Falta la respuesta'; end if;
  if not p_acepta then
    perform public.cambio_rechazar(x.id);
    return 'rechazado';
  end if;
  v_msg := public.cambio_regla(x.fecha_de_id, x.de_miembro_id, x.fecha_con_id, x.con_miembro_id, x.id);
  if v_msg is not null then raise exception '%', v_msg; end if;
  select s.organizadora_id into v_org from public.sanes s where s.id = x.san_id;
  select m.persona_id into v_a_persona from public.miembros m where m.id = x.de_miembro_id;
  update public.cambios_turno set respondido_en = now() where id = x.id;
  if v_org = v_a_persona or v_org = v_b_persona then
    perform public.cambio_cerrar(x.id);
    return 'aceptado';
  end if;
  update public.cambios_turno set estado = 'por_aprobar' where id = x.id;
  perform public.aviso(v_org, 'cambio_por_aprobar',
    format('%s y %s quieren cambiar sus turnos en %s (%s ↔ %s). Falta tu aprobación.',
           (select public.nombre_corto(m.nombre) from public.miembros m where m.id = x.de_miembro_id),
           (select public.nombre_corto(m.nombre) from public.miembros m where m.id = x.con_miembro_id),
           public.san_nombre(x.san_id),
           public.dia_corto((select f.fecha from public.fechas f where f.id = x.fecha_de_id)),
           public.dia_corto((select f.fecha from public.fechas f where f.id = x.fecha_con_id))),
    jsonb_build_object('san_id', x.san_id, 'cambio_id', x.id));
  return 'por_aprobar';
end;
$$;
revoke all on function public.responder_cambio(uuid, boolean) from public, anon;
grant execute on function public.responder_cambio(uuid, boolean) to authenticated;

create function public.cancelar_cambio(p_cambio uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  x public.cambios_turno;
  v_org uuid; v_a uuid; v_b uuid; v_txt text; v_dato jsonb;
begin
  perform public.quien();
  select * into x from public.cambios_turno where id = p_cambio for update;
  if not found then raise exception 'Ese cambio no existe'; end if;
  select m.persona_id into v_a from public.miembros m where m.id = x.de_miembro_id;
  if v_a is distinct from auth.uid() then raise exception 'Solo quien pidió el cambio puede retirarlo'; end if;
  if x.estado not in ('pedido', 'por_aprobar') then raise exception 'Ese cambio ya se resolvió'; end if;
  update public.cambios_turno set estado = 'cancelado', resuelto_en = now(), resuelto_por = auth.uid() where id = x.id;
  select m.persona_id into v_b from public.miembros m where m.id = x.con_miembro_id;
  select s.organizadora_id into v_org from public.sanes s where s.id = x.san_id;
  v_txt := format('%s retiró el cambio de turno que había pedido en %s.', public.quien_corto(auth.uid()), public.san_nombre(x.san_id));
  v_dato := jsonb_build_object('san_id', x.san_id, 'cambio_id', x.id);
  perform public.aviso(v_b, 'cambio_cancelado', v_txt, v_dato);
  if x.estado = 'por_aprobar' and v_org is distinct from v_b and v_org is distinct from v_a then
    perform public.aviso(v_org, 'cambio_cancelado', v_txt, v_dato);
  end if;
end;
$$;
revoke all on function public.cancelar_cambio(uuid) from public, anon;
grant execute on function public.cancelar_cambio(uuid) to authenticated;

create or replace function public.resolver_cambio(p_cambio uuid, p_acepta boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare x public.cambios_turno;
begin
  perform public.quien();
  select * into x from public.cambios_turno where id = p_cambio for update;
  if not found then raise exception 'Ese cambio no existe'; end if;
  if not public.es_organizadora(x.san_id) then raise exception 'Solo quien organiza resuelve cambios'; end if;
  if x.estado = 'pedido' then raise exception 'Falta que la otra persona acepte el cambio'; end if;
  if x.estado <> 'por_aprobar' then raise exception 'Ese cambio ya se resolvió'; end if;
  if p_acepta is null then raise exception 'Falta la respuesta'; end if;
  if p_acepta then
    perform public.cambio_cerrar(x.id);
  else
    perform public.cambio_rechazar(x.id);
  end if;
end;
$$;

create function public.mis_cambios(p_san uuid default null)
returns table (id uuid, san_id uuid, san_nombre text, estado text,
  de_miembro_id uuid, de_nombre text, con_miembro_id uuid, con_nombre text,
  fecha_de_id uuid, fecha_de date, fecha_con_id uuid, fecha_con date,
  mi_papel text, puedo_responder boolean, puedo_aprobar boolean, puedo_cancelar boolean,
  creado timestamptz, resuelto timestamptz)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  perform public.quien();
  return query
    select t.id, t.san_id, public.san_nombre(t.san_id), t.estado,
           t.de_miembro_id, public.nombre_corto(ma.nombre), t.con_miembro_id, public.nombre_corto(mb.nombre),
           t.fecha_de_id, fa.fecha, t.fecha_con_id, fb.fecha,
           case when mb.persona_id = auth.uid() then 'me_piden' when ma.persona_id = auth.uid() then 'pido' else 'organizo' end,
           mb.persona_id = auth.uid() and t.estado = 'pedido',
           s.organizadora_id = auth.uid() and t.estado = 'por_aprobar',
           ma.persona_id = auth.uid() and t.estado in ('pedido', 'por_aprobar'),
           t.creado, t.resuelto_en
      from public.cambios_turno t
      join public.sanes s on s.id = t.san_id
      join public.miembros ma on ma.id = t.de_miembro_id
      join public.miembros mb on mb.id = t.con_miembro_id
      join public.fechas fa on fa.id = t.fecha_de_id
      join public.fechas fb on fb.id = t.fecha_con_id
     where (p_san is null or t.san_id = p_san)
       and (ma.persona_id = auth.uid() or mb.persona_id = auth.uid() or s.organizadora_id = auth.uid())
       and (t.estado in ('pedido', 'por_aprobar') or t.resuelto_en >= now() - interval '7 days')
     order by t.creado desc;
end;
$$;
revoke all on function public.mis_cambios(uuid) from public, anon;
grant execute on function public.mis_cambios(uuid) to authenticated;
