-- DB34: la persona invitada a una división entra con un ENLACE (clave de la división), porque mi_telefono() solo
-- devuelve celulares validados y hoy ninguno lo está. Clave: la de gen_clave(), 12 caracteres de un alfabeto de 32
-- (60 bits, formato XXXX-XXXX-XXXX): no se puede adivinar, no hace falta tope de intentos.

alter table public.divisiones add column clave text;
update public.divisiones set clave = public.gen_clave() where clave is null;
create unique index divisiones_clave_idx on public.divisiones (clave);

CREATE OR REPLACE FUNCTION public.pedir_division(p_san uuid, p_nombre text, p_telefono text, p_numeros numeric)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.sanes;
  m public.miembros;
  v_tel text;
  v_resto numeric;
  v_persona uuid;
  v_id uuid;
  v_clave text;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san;
  if not found then raise exception 'Ese san no existe'; end if;
  select * into m from public.miembros x
   where x.san_id = p_san and x.persona_id = auth.uid() and x.estado = 'activo' and x.rol = 'miembro';
  if not found then
    raise exception 'Solo quien participa en el san puede dividir su número; quien organiza reparte al armar';
  end if;
  if s.estado not in ('formando', 'activo') then raise exception 'El san ya terminó'; end if;
  if s.orden = 'rifa_cada_entrega' then
    raise exception 'En un san que se rifa no se puede dividir un número.';
  end if;
  if p_nombre is null or trim(p_nombre) = '' then raise exception 'Ponle un nombre a quien invitas'; end if;
  if p_telefono is null or trim(p_telefono) = '' then raise exception 'Falta el teléfono'; end if;
  v_tel := public.telefono_o_error(p_telefono);
  if exists (select 1 from public.miembros_contacto c join public.miembros o on o.id = c.miembro_id
              where o.san_id = p_san and o.sin_app and c.telefono = v_tel) then
    raise exception 'Para dividir, esa persona necesita la app.';
  end if;
  if exists (select 1 from public.divisiones d where d.miembro_id = m.id
             and d.estado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre')) then
    raise exception 'Ya tienes una división abierta';
  end if;
  perform public.revisar_numeros(s.medios, p_numeros, s.numeros_por_fecha);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
  end if;
  v_resto := m.numeros - p_numeros;
  if v_resto <= 0 then raise exception 'Tienes que quedarte con una parte'; end if;
  perform public.revisar_numeros(s.medios, v_resto, null);
  if (p_numeros = 0.5 or v_resto = 0.5) and s.cuota % 2 <> 0 then
    raise exception 'La mitad de la cuota no da pesos enteros';
  end if;
  if v_tel = public.mi_telefono() then raise exception 'Ese número es el tuyo'; end if;
  v_persona := public.persona_por_telefono(v_tel);
  if exists (
    select 1 from public.miembros_contacto c join public.miembros o on o.id = c.miembro_id
    where o.san_id = p_san and c.telefono = v_tel and o.estado in ('invitado', 'activo')
  ) or (v_persona is not null and exists (
    select 1 from public.miembros o where o.san_id = p_san and o.persona_id = v_persona
      and o.estado in ('invitado', 'activo')
  )) then
    raise exception 'Esa persona ya está en este san.';
  end if;
  perform public.revisar_tope_personas(p_san);
  loop
    v_clave := public.gen_clave();
    exit when not exists (select 1 from public.divisiones x where x.clave = v_clave);
  end loop;
  insert into public.divisiones (san_id, miembro_id, nombre, telefono, numeros, clave)
  values (p_san, m.id, trim(p_nombre), v_tel, p_numeros, v_clave) returning id into v_id;
  perform public.aviso(v_persona, 'division_pedida', format('%s te invita a dividir un número en %s', public.nombre_corto(m.nombre), s.nombre), jsonb_build_object('division_id', v_id, 'san_id', p_san));
  perform public.aviso(s.organizadora_id, 'division_pedida', format('%s quiere dividir su número en %s con %s', public.nombre_corto(m.nombre), s.nombre, public.nombre_corto(trim(p_nombre))), jsonb_build_object('division_id', v_id, 'san_id', p_san));
  return v_id;
end;
$function$;

-- Lo común de responder como la persona invitada (por teléfono validado o por clave). Interna.
create function public.division_responder_persona(p_division uuid, p_acepta boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  d public.divisiones;
  s public.sanes;
  m public.miembros;
begin
  select * into d from public.divisiones where id = p_division for update;
  select * into m from public.miembros where id = d.miembro_id;
  if d.estado <> 'esperando' or d.acepta_persona is not null then
    raise exception 'Esa división ya no espera tu respuesta';
  end if;
  if p_acepta is null then raise exception 'Falta tu respuesta'; end if;
  select * into s from public.sanes where id = d.san_id;
  if not p_acepta then
    update public.divisiones set estado = 'rechazada', acepta_persona = false, persona_id = auth.uid(),
           actualizada = now(), resuelta = now() where id = d.id;
    perform public.aviso(m.persona_id, 'division_rechazada', format('%s no aceptó dividir el número en %s', public.nombre_corto(d.nombre), s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
    return;
  end if;
  if exists (select 1 from public.miembros o where o.san_id = d.san_id and o.persona_id = auth.uid()) then
    raise exception 'Esa persona ya está en este san.';
  end if;
  update public.divisiones set acepta_persona = true, persona_id = auth.uid(),
         estado = 'aceptada_por_persona', actualizada = now() where id = d.id;
  if d.acepta_organiza then
    perform public.aplicar_division(d.id);
  else
    perform public.aviso(s.organizadora_id, 'division_por_aprobar', format('%s aceptó dividir un número en %s · falta tu aprobación', public.nombre_corto(d.nombre), s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
    perform public.aviso(m.persona_id, 'division_aceptada_persona', format('%s aceptó dividir tu número en %s · falta que quien organiza lo apruebe', public.nombre_corto(d.nombre), s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  end if;
end;
$$;
revoke all on function public.division_responder_persona(uuid, boolean) from public, anon, authenticated;

create or replace function public.responder_division_persona(p_division uuid, p_acepta boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  d public.divisiones;
  m public.miembros;
begin
  perform public.quien();
  select * into d from public.divisiones where id = p_division for update;
  if not found then raise exception 'Esa división no existe'; end if;
  select * into m from public.miembros where id = d.miembro_id;
  if m.persona_id = auth.uid() then raise exception 'No puedes responder tu propia división'; end if;
  if d.telefono is distinct from public.mi_telefono() then raise exception 'Esa división no es para ti'; end if;
  perform public.division_responder_persona(p_division, p_acepta);
end;
$$;

create function public.responder_division_con_clave(p_clave text, p_acepta boolean)
returns text language plpgsql security definer set search_path = '' as $$
declare
  d public.divisiones;
  m public.miembros;
begin
  perform public.quien();
  select * into d from public.divisiones where clave = upper(trim(coalesce(p_clave, ''))) for update;
  if not found then raise exception 'Esa invitación no existe'; end if;
  select * into m from public.miembros where id = d.miembro_id;
  if m.persona_id = auth.uid() then raise exception 'Esa división la pediste tú'; end if;
  if d.persona_id is not null and d.persona_id <> auth.uid() then raise exception 'Esa invitación ya la respondió otra persona'; end if;
  perform public.division_responder_persona(d.id, p_acepta);
  return (select x.estado from public.divisiones x where x.id = d.id);
end;
$$;
revoke all on function public.responder_division_con_clave(text, boolean) from public, anon;
grant execute on function public.responder_division_con_clave(text, boolean) to authenticated;

CREATE OR REPLACE FUNCTION public.divisiones_vista(p_san uuid, p_division uuid)
 RETURNS TABLE(id uuid, san_id uuid, san_nombre text, san_empezado boolean, estado text, de_miembro_id uuid, de_nombre text, para_nombre text, para_telefono text, numeros numeric, numeros_quedan numeric, cuota_a integer, cuota_b integer, llega_a integer, llega_b integer, fecha_cobro date, monto integer, devuelto integer, falta integer, acepta_persona boolean, acepta_organiza boolean, mi_papel text, puedo_responder boolean, puedo_aprobar boolean, puedo_cancelar boolean, puedo_pagar boolean, creada timestamp with time zone, resuelta timestamp with time zone, clave text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare
  r record;
  v_tel text := public.mi_telefono();
  v_es_a boolean; v_es_o boolean; v_es_b boolean;
  v_kf uuid; v_k numeric; v_via text; v_ka numeric; v_kb numeric;
  v_unidad numeric; v_quedan numeric;
  v_cuota_a integer; v_cuota_b integer; v_llega_a integer; v_llega_b integer; v_fecha date;
  v_monto integer; v_dev integer; v_falta integer; v_env integer;
  v_abierta boolean;
begin
  perform public.quien();
  for r in
    select dv.id as did, dv.san_id as dsan, dv.estado as destado, dv.miembro_id as dmiembro, dv.nombre as dnombre, dv.telefono as dtel,
           dv.numeros as dnum, dv.acepta_persona as dap, dv.acepta_organiza as dao, dv.persona_id as dpersona,
           dv.creada as dcreada, dv.resuelta as dresuelta, dv.clave as dclave,
           s.nombre as snombre, s.estado as sestado, s.cuota as scuota, s.cupo as scupo, s.numeros_por_fecha as snpf,
           s.ganancia_pct as spct, s.organizadora_id as sorg,
           ma.nombre as anombre, ma.numeros as anum, ma.persona_id as apersona
      from public.divisiones dv
      join public.sanes s on s.id = dv.san_id
      join public.miembros ma on ma.id = dv.miembro_id
     where (p_san is null or dv.san_id = p_san)
       and (p_division is null or dv.id = p_division)
       and (p_division is not null
            or (ma.persona_id = auth.uid() or s.organizadora_id = auth.uid() or dv.persona_id = auth.uid()
                or (dv.persona_id is null and v_tel is not null and dv.telefono = v_tel)))
       and (p_division is not null or dv.estado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre', 'por_devolver') or dv.resuelta >= now() - interval '7 days')
     order by dv.creada desc
  loop
    v_es_a := r.apersona = auth.uid();
    v_es_o := r.sorg = auth.uid();
    v_es_b := not v_es_a and not v_es_o and (p_division is not null or r.dpersona = auth.uid() or (r.dpersona is null and r.dtel = v_tel));
    v_abierta := r.destado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre', 'por_devolver');
    v_quedan := case when r.destado = 'aceptada' then r.anum else r.anum - r.dnum end;
    select c.fecha_id, c.numeros, c.via::text into v_kf, v_k, v_via
      from public.cobros c where c.miembro_id = r.dmiembro and c.tomado_de is null limit 1;
    v_cuota_a := (r.scuota::numeric * v_quedan)::integer;
    v_cuota_b := (r.scuota::numeric * r.dnum)::integer;
    v_llega_a := null; v_llega_b := null; v_fecha := null;
    if v_kf is not null then
      select f.fecha into v_fecha from public.fechas f where f.id = v_kf;
      v_ka := case when r.destado = 'aceptada' then v_k else v_k - r.dnum end;
      v_kb := r.dnum;
      v_unidad := ((r.scupo * r.scuota) / r.snpf)::numeric;  -- igual que estado_cuotas.bruto
      -- igual que estado_cuotas.neto: (bruto - cuota propia, sin bajar de 0) - comisión
      v_llega_a := (case when (v_ka * v_unidad)::integer > 0 then greatest((v_ka * v_unidad)::integer - v_cuota_a, 0) else 0 end)
                   - (case when v_via is distinct from 'directo' then 0 else floor(v_ka * ((r.scupo::numeric * r.scuota) / r.snpf) * r.spct / 100)::integer end);
      v_llega_b := (case when (v_kb * v_unidad)::integer > 0 then greatest((v_kb * v_unidad)::integer - v_cuota_b, 0) else 0 end)
                   - (case when v_via is distinct from 'directo' then 0 else floor(v_kb * ((r.scupo::numeric * r.scuota) / r.snpf) * r.spct / 100)::integer end);
    end if;
    v_monto := null; v_dev := null; v_falta := null; v_env := 0;
    if r.sestado <> 'formando' then
      select coalesce(sum(g.monto), 0)::integer into v_dev from public.pagos g where g.division_id = r.did and g.estado = 'confirmado';
      select coalesce(sum(g.monto), 0)::integer into v_env from public.pagos g where g.division_id = r.did and g.estado = 'enviado';
      if r.destado = 'aceptada' then
        v_monto := v_dev; v_falta := 0;
      elsif v_abierta then
        begin
          select coalesce(sum(p.parte), 0)::integer into v_monto from public.partes_division(r.did) p;
          v_falta := greatest(v_monto - v_dev, 0);
        exception when others then
          v_monto := null; v_dev := null; v_falta := null;   -- la cuenta no da pesos enteros: se vería al aprobar
        end;
      else
        v_dev := null;
      end if;
    end if;
    id := r.did; san_id := r.dsan; san_nombre := r.snombre; san_empezado := r.sestado <> 'formando'; estado := r.destado;
    de_miembro_id := case when v_es_b then null else r.dmiembro end;
    de_nombre := public.nombre_corto(r.anombre);
    para_nombre := case when v_es_b then null else public.nombre_corto(r.dnombre) end;
    para_telefono := case when v_es_b then null else r.dtel end;
    numeros := r.dnum;
    numeros_quedan := case when v_es_b then null else v_quedan end;
    cuota_a := case when v_es_b then null else v_cuota_a end;
    cuota_b := v_cuota_b;
    llega_a := case when v_es_b then null else v_llega_a end;
    llega_b := v_llega_b;
    fecha_cobro := v_fecha;
    monto := v_monto; devuelto := v_dev; falta := v_falta;
    acepta_persona := r.dap; acepta_organiza := r.dao;
    mi_papel := case when v_es_a then 'divido' when v_es_b then 'me_invitan' else 'organizo' end;
    puedo_responder := v_es_b and r.destado = 'esperando' and r.dap is null
                       and ((p_division is null and r.dtel is not distinct from v_tel) or (p_division is not null and (r.dpersona is null or r.dpersona = auth.uid())));
    puedo_aprobar := v_es_o and r.destado in ('esperando', 'aceptada_por_persona') and r.dao is null;
    puedo_cancelar := v_es_a and r.destado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre', 'por_devolver') and coalesce(v_dev, 0) = 0;
    puedo_pagar := v_es_b and r.destado = 'por_devolver' and r.dpersona = auth.uid() and coalesce(v_falta, 0) - v_env > 0;
    creada := r.dcreada; resuelta := r.dresuelta;
    clave := case when v_es_b then null else r.dclave end;
    return next;
  end loop;
end;
$function$;
revoke all on function public.divisiones_vista(uuid, uuid) from public, anon, authenticated;

drop function public.mis_divisiones(uuid);
create function public.mis_divisiones(p_san uuid default null)
returns table (id uuid, san_id uuid, san_nombre text, san_empezado boolean, estado text,
  de_miembro_id uuid, de_nombre text, para_nombre text, para_telefono text,
  numeros numeric, numeros_quedan numeric, cuota_a integer, cuota_b integer, llega_a integer, llega_b integer,
  fecha_cobro date, monto integer, devuelto integer, falta integer,
  acepta_persona boolean, acepta_organiza boolean, mi_papel text,
  puedo_responder boolean, puedo_aprobar boolean, puedo_cancelar boolean, puedo_pagar boolean,
  creada timestamptz, resuelta timestamptz, clave text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  return query select * from public.divisiones_vista(p_san, null);
end;
$$;
revoke all on function public.mis_divisiones(uuid) from public, anon;
grant execute on function public.mis_divisiones(uuid) to authenticated;

create function public.ver_division(p_clave text)
returns table (id uuid, san_id uuid, san_nombre text, san_empezado boolean, estado text,
  de_miembro_id uuid, de_nombre text, para_nombre text, para_telefono text,
  numeros numeric, numeros_quedan numeric, cuota_a integer, cuota_b integer, llega_a integer, llega_b integer,
  fecha_cobro date, monto integer, devuelto integer, falta integer,
  acepta_persona boolean, acepta_organiza boolean, mi_papel text,
  puedo_responder boolean, puedo_aprobar boolean, puedo_cancelar boolean, puedo_pagar boolean,
  creada timestamptz, resuelta timestamptz, clave text)
language plpgsql stable security definer set search_path = '' as $$
declare v_id uuid;
begin
  perform public.quien();
  select x.id into v_id from public.divisiones x where x.clave = upper(trim(coalesce(p_clave, '')));
  if v_id is null then return; end if;
  return query select * from public.divisiones_vista(null, v_id);
end;
$$;
revoke all on function public.ver_division(text) from public, anon;
grant execute on function public.ver_division(text) to authenticated;
