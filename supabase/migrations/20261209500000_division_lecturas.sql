-- DB33: lo que le falta a la base para «Dividir mi número»: lectura mis_divisiones, tope de personas al dividir, avisos y rechazado_por_nombre en mis_cambios.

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
  insert into public.divisiones (san_id, miembro_id, nombre, telefono, numeros)
  values (p_san, m.id, trim(p_nombre), v_tel, p_numeros) returning id into v_id;
  perform public.aviso(v_persona, 'division_pedida', format('%s te invita a dividir un número en %s', public.nombre_corto(m.nombre), s.nombre), jsonb_build_object('division_id', v_id, 'san_id', p_san));
  perform public.aviso(s.organizadora_id, 'division_pedida', format('%s quiere dividir su número en %s con %s', public.nombre_corto(m.nombre), s.nombre, public.nombre_corto(trim(p_nombre))), jsonb_build_object('division_id', v_id, 'san_id', p_san));
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.aplicar_division(p_division uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d public.divisiones;
  s public.sanes;
  m public.miembros;
  k public.cobros;
  v_nuevo uuid;
  v_dividio uuid;
begin
  select * into d from public.divisiones where id = p_division for update;
  select * into s from public.sanes where id = d.san_id for update;
  select * into m from public.miembros where id = d.miembro_id;
  select persona_id into v_dividio from public.miembros where id = d.miembro_id;
  if s.estado <> 'formando' then
    perform public.iniciar_division_activa(d.id);
    return;
  end if;
  if m.numeros - d.numeros <= 0 then raise exception 'Tu parte ya no alcanza para dividirla'; end if;
  if exists (select 1 from public.miembros o where o.san_id = s.id and o.persona_id = d.persona_id) then
    raise exception 'Esa persona ya está en este san.';
  end if;
  perform public.revisar_tope_personas(s.id);
  update public.miembros set numeros = numeros - d.numeros where id = m.id;
  insert into public.miembros (san_id, persona_id, nombre, numeros, estado, unido)
  values (s.id, d.persona_id, d.nombre, d.numeros, 'activo', now())
  returning id into v_nuevo;
  insert into public.miembros_contacto (miembro_id, telefono) values (v_nuevo, d.telefono);
  select * into k from public.cobros where miembro_id = m.id;
  if found then
    if k.numeros - d.numeros <= 0 then raise exception 'Tu parte ya no alcanza para dividirla'; end if;
    update public.cobros set numeros = numeros - d.numeros where id = k.id;
    insert into public.cobros (fecha_id, miembro_id, numeros, via, pedido, pedido_por)
    values (k.fecha_id, v_nuevo, d.numeros, k.via, k.pedido, k.pedido_por);
  end if;
  update public.divisiones
     set estado = 'aceptada', nuevo_miembro_id = v_nuevo, actualizada = now(), resuelta = now()
   where id = d.id;
  perform public.aviso(v_dividio, 'division_aceptada', format('Listo: dividiste tu número en %s', s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(d.persona_id, 'division_aceptada', format('Ya estás en %s con %s número(s)', s.nombre, public.num_txt(d.numeros)), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(s.organizadora_id, 'division_aceptada', format('%s entró a %s al dividir un número', public.nombre_corto(d.nombre), s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
end;
$function$;

CREATE OR REPLACE FUNCTION public.iniciar_division_activa(p_division uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare d public.divisiones; s public.sanes; m public.miembros; v_nuevo uuid;
begin
  select * into d from public.divisiones where id = p_division for update;
  select * into s from public.sanes where id = d.san_id for update;
  select * into m from public.miembros where id = d.miembro_id;
  if m.numeros - d.numeros <= 0 then raise exception 'Tu parte ya no alcanza para dividirla'; end if;
  if exists (select 1 from public.miembros o where o.san_id = s.id and o.persona_id = d.persona_id) then
    raise exception 'Esa persona ya está en este san.';
  end if;
  perform public.revisar_tope_personas(s.id);
  perform 1 from public.partes_division(p_division);   -- falla si la cuenta no da pesos enteros
  v_nuevo := public.agregar_invitado(s.id, d.nombre, d.telefono, d.numeros, d.persona_id);
  update public.divisiones set estado = 'por_devolver', nuevo_miembro_id = v_nuevo, actualizada = now() where id = d.id;
  perform public.aviso(m.persona_id, 'division_por_devolver', format('La división en %s sigue · %s tiene que pagarte su parte de lo ya pagado', s.nombre, public.nombre_corto(d.nombre)), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(d.persona_id, 'division_por_devolver', format('Para entrar a %s tienes que pagar tu parte de lo ya pagado', s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.evaluar_division(d.id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.pagar_devolucion_division(p_division uuid, p_monto integer, p_captura_path text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare d public.divisiones; v_falta integer; v_pago uuid;
begin
  perform public.quien();
  select * into d from public.divisiones where id = p_division;
  if found then perform public.bloquear_miembros(array_remove(array[d.miembro_id, d.nuevo_miembro_id], null)); end if;
  select * into d from public.divisiones where id = p_division for update;
  if not found then raise exception 'Esa división no existe'; end if;
  if d.estado <> 'por_devolver' then raise exception 'Esa división no está esperando un pago'; end if;
  if d.persona_id is distinct from auth.uid() then raise exception 'Solo quien entra por la división paga su parte'; end if;
  if p_monto is null or p_monto <= 0 then raise exception 'El monto tiene que ser mayor que cero'; end if;
  if p_captura_path is not null and (
    left(p_captura_path, length(auth.uid()::text) + 1) <> auth.uid()::text || '/'
    or not exists (select 1 from storage.objects o where o.bucket_id = 'capturas' and o.name = p_captura_path)
  ) then
    raise exception 'Esa captura no es tuya';
  end if;
  select c.falta into v_falta from public.cuenta_de_division(p_division) c;
  v_falta := v_falta - coalesce((select sum(g.monto) from public.pagos g where g.division_id = p_division and g.estado = 'enviado'), 0)::integer;
  if v_falta <= 0 then raise exception 'Ya no falta pagar nada'; end if;
  if p_monto > v_falta then raise exception 'El monto pasa lo que falta pagar (RD$%)', v_falta; end if;
  insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, captura_path, division_id)
  values (public.fecha_de_cobro(d.miembro_id), d.nuevo_miembro_id, d.miembro_id, 'devolucion', p_monto, 'enviado', p_captura_path, p_division)
  returning id into v_pago;
  perform public.aviso((select persona_id from public.miembros where id = d.miembro_id), 'pago_enviado', format('%s te envió %s por la división de tu número en %s', public.nombre_corto(d.nombre), public.rd(p_monto), public.san_nombre(d.san_id)), jsonb_build_object('pago_id', v_pago, 'san_id', d.san_id, 'division_id', p_division, 'fecha_id', (select pg.fecha_id from public.pagos pg where pg.id = v_pago)));
  return v_pago;
end;
$function$;

create function public.mis_divisiones(p_san uuid default null)
returns table (id uuid, san_id uuid, san_nombre text, san_empezado boolean, estado text,
  de_miembro_id uuid, de_nombre text, para_nombre text, para_telefono text,
  numeros numeric, numeros_quedan numeric, cuota_a integer, cuota_b integer, llega_a integer, llega_b integer,
  fecha_cobro date, monto integer, devuelto integer, falta integer,
  acepta_persona boolean, acepta_organiza boolean, mi_papel text,
  puedo_responder boolean, puedo_aprobar boolean, puedo_cancelar boolean, puedo_pagar boolean,
  creada timestamptz, resuelta timestamptz)
language plpgsql stable security definer set search_path = '' as $$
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
           dv.creada as dcreada, dv.resuelta as dresuelta,
           s.nombre as snombre, s.estado as sestado, s.cuota as scuota, s.cupo as scupo, s.numeros_por_fecha as snpf,
           s.ganancia_pct as spct, s.organizadora_id as sorg,
           ma.nombre as anombre, ma.numeros as anum, ma.persona_id as apersona
      from public.divisiones dv
      join public.sanes s on s.id = dv.san_id
      join public.miembros ma on ma.id = dv.miembro_id
     where (p_san is null or dv.san_id = p_san)
       and (ma.persona_id = auth.uid() or s.organizadora_id = auth.uid() or dv.persona_id = auth.uid()
            or (dv.persona_id is null and v_tel is not null and dv.telefono = v_tel))
       and (dv.estado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre', 'por_devolver') or dv.resuelta >= now() - interval '7 days')
     order by dv.creada desc
  loop
    v_es_a := r.apersona = auth.uid();
    v_es_o := r.sorg = auth.uid();
    v_es_b := not v_es_a and not v_es_o and (r.dpersona = auth.uid() or (r.dpersona is null and r.dtel = v_tel));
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
    puedo_responder := v_es_b and r.destado = 'esperando' and r.dap is null and r.dtel is not distinct from v_tel;
    puedo_aprobar := v_es_o and r.destado in ('esperando', 'aceptada_por_persona') and r.dao is null;
    puedo_cancelar := v_es_a and r.destado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre', 'por_devolver') and coalesce(v_dev, 0) = 0;
    puedo_pagar := v_es_b and r.destado = 'por_devolver' and r.dpersona = auth.uid() and coalesce(v_falta, 0) - v_env > 0;
    creada := r.dcreada; resuelta := r.dresuelta;
    return next;
  end loop;
end;
$$;
revoke all on function public.mis_divisiones(uuid) from public, anon;
grant execute on function public.mis_divisiones(uuid) to authenticated;

drop function public.mis_cambios(uuid);
CREATE OR REPLACE FUNCTION public.mis_cambios(p_san uuid DEFAULT NULL::uuid)
 RETURNS TABLE(id uuid, san_id uuid, san_nombre text, estado text, de_miembro_id uuid, de_nombre text, con_miembro_id uuid, con_nombre text, fecha_de_id uuid, fecha_de date, fecha_con_id uuid, fecha_con date, mi_papel text, puedo_responder boolean, puedo_aprobar boolean, puedo_cancelar boolean, creado timestamp with time zone, resuelto timestamp with time zone, rechazado_por_nombre text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
           t.creado, t.resuelto_en,
           case when t.estado = 'rechazado' then public.quien_corto(t.rechazado_por) end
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
$function$;
revoke all on function public.mis_cambios(uuid) from public, anon;
grant execute on function public.mis_cambios(uuid) to authenticated;
