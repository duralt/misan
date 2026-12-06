-- DB19.3 · topes diarios por persona (día de Santo Domingo): 60 personas nuevas, 10 sanes, 5 cambios de celular, 20 reportes.
-- topes_limites tiene los límites; topes_personas permite subirle uno a una cuenta concreta (solo con la llave de servicio: lo usan las pruebas).

create table public.topes_limites (tipo text primary key, limite integer not null check (limite > 0), descripcion text not null);
insert into public.topes_limites values
  ('personas', 60, '60 personas nuevas'), ('sanes', 10, '10 sanes nuevos'), ('celular', 5, '5 cambios de celular'), ('reportes', 20, '20 reportes');
create table public.topes_personas (persona_id uuid not null references public.personas (id) on delete cascade,
  tipo text not null references public.topes_limites (tipo), limite integer not null check (limite > 0), primary key (persona_id, tipo));
create table public.topes_diarios (persona_id uuid not null references public.personas (id) on delete cascade, dia date not null,
  tipo text not null references public.topes_limites (tipo), n integer not null default 0, primary key (persona_id, dia, tipo));
alter table public.topes_limites enable row level security;
alter table public.topes_personas enable row level security;
alter table public.topes_diarios enable row level security;
revoke all on public.topes_limites, public.topes_personas, public.topes_diarios from public, anon, authenticated;

create function public.usar_tope(p_tipo text, p_cuantos integer default 1)
returns void language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); v_dia date := (now() at time zone 'America/Santo_Domingo')::date; v_lim integer; v_desc text; v_n integer;
begin
  if coalesce(p_cuantos, 0) <= 0 then return; end if;
  select coalesce(tp.limite, tl.limite), tl.descripcion into v_lim, v_desc
    from public.topes_limites tl left join public.topes_personas tp on tp.tipo = tl.tipo and tp.persona_id = v_yo where tl.tipo = p_tipo;
  if v_lim is null then raise exception 'Tope desconocido'; end if;
  insert into public.topes_diarios (persona_id, dia, tipo, n) values (v_yo, v_dia, p_tipo, p_cuantos)
  on conflict (persona_id, dia, tipo) do update set n = public.topes_diarios.n + p_cuantos returning n into v_n;
  if v_n > v_lim then
    raise exception 'Llegaste al tope de hoy (%). Mañana puedes seguir.', v_desc;
  end if;
end;
$$;
revoke execute on function public.usar_tope(text, integer) from public, anon, authenticated;

create or replace function public.crear_san(p jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_yo uuid := public.quien();
  v_nombre text;
  v_modalidad public.modalidad_san;
  v_frecuencia public.frecuencia_san;
  v_dias smallint[];
  v_cuota integer;
  v_cupo integer;
  v_npf integer;
  v_tope numeric;
  v_entran boolean;
  v_ganancia integer;
  v_via public.via_pago;
  v_gracia smallint;
  v_orden public.orden_san;
  v_primer date;
  v_mis numeric;
  v_medios boolean;
  v_pct smallint;
  v_clave text;
  v_id uuid;
  v_mi_nombre text;
  v_tel text;
  d smallint;
begin
  begin
    v_nombre := trim(p ->> 'nombre');
    v_modalidad := (p ->> 'modalidad')::public.modalidad_san;
    v_frecuencia := (p ->> 'frecuencia')::public.frecuencia_san;
    v_dias := array(select x::smallint from jsonb_array_elements_text(p -> 'dias') x);
    v_cuota := (p ->> 'cuota')::integer;
    v_cupo := (p ->> 'cupo')::integer;
    v_npf := coalesce((p ->> 'numeros_por_fecha')::integer, 1);
    v_tope := (p ->> 'tope_por_persona')::numeric;
    v_entran := coalesce((p ->> 'entran_solos')::boolean, false);
    v_ganancia := coalesce((p ->> 'ganancia')::integer, 0);
    v_via := coalesce((p ->> 'pago_via')::public.via_pago, 'directo');
    v_gracia := coalesce((p ->> 'gracia_dias')::smallint, 1);
    v_orden := coalesce((p ->> 'orden')::public.orden_san, 'sorteo_app');
    v_primer := (p ->> 'primer_pago')::date;
    v_mis := coalesce((p ->> 'mis_numeros')::numeric, 1);
    v_medios := coalesce((p ->> 'medios')::boolean, false);
    v_pct := coalesce((p ->> 'ganancia_pct')::smallint, 0);
  exception when others then
    raise exception 'Revisa los datos del san';
  end;
  if v_nombre is null or char_length(v_nombre) not between 1 and 60 then
    raise exception 'Ponle un nombre al san (hasta 60 letras)';
  end if;
  if v_modalidad is null or v_frecuencia is null then raise exception 'Revisa los datos del san'; end if;
  if v_cuota is null or v_cuota <= 0 then raise exception 'La cuota tiene que ser mayor que cero'; end if;
  if v_cupo is null or v_cupo not between 2 and 1000 then
    raise exception 'El cupo va de 2 a 1000 números';
  end if;
  if v_npf <= 0 or v_cupo % v_npf <> 0 then
    raise exception 'El cupo tiene que ser múltiplo de los números por fecha';
  end if;
  if v_primer is null then raise exception 'Falta la fecha del primer pago'; end if;
  if cardinality(v_dias) < 1 then raise exception 'Faltan los días de pago'; end if;
  foreach d in array v_dias loop
    if d < 1 or d > (case when v_frecuencia = 'semanal' then 7 else 31 end) then
      raise exception 'Los días de pago no son válidos';
    end if;
  end loop;
  if v_frecuencia = 'quincenal' and cardinality(v_dias) <> 2 then
    raise exception 'Un san quincenal necesita dos días del mes';
  end if;
  if v_tope is not null and v_tope <= 0 then raise exception 'El tope tiene que ser mayor que cero'; end if;
  if v_tope is not null and not (v_tope = 0.5 or (v_tope >= 1 and v_tope = trunc(v_tope))) then
    raise exception 'El tope va de medio o enteros: ½, 1, 2, 3…';
  end if;
  if v_tope = 0.5 and not v_medios then raise exception 'El tope de medio número solo vale en un san con medios'; end if;
  if v_mis <= 0 or v_mis > v_cupo or (v_tope is not null and v_mis > v_tope) then
    raise exception 'Tus números no valen para este san';
  end if;
  if v_medios and v_orden = 'rifa_cada_entrega' then
    raise exception 'En un san que se rifa no se admite medio número.';
  end if;
  if v_pct not between 0 and 10 then raise exception 'La ganancia va de 0 %% a 10 %%'; end if;
  perform public.revisar_numeros(v_medios, v_mis, v_npf);
  if v_medios and (v_cuota % 2 <> 0 or (v_cupo * v_cuota) % v_npf <> 0
                   or ((v_cupo * v_cuota) / v_npf) % 2 <> 0) then
    raise exception 'Con medio número, lo que paga cada número tiene que ser par';
  end if;

  loop
    v_clave := public.gen_clave();
    exit when not exists (select 1 from public.sanes where clave = v_clave);
  end loop;

  perform public.usar_tope('sanes');
  insert into public.sanes (nombre, modalidad, frecuencia, dias, cuota, cupo, numeros_por_fecha,
                            tope_por_persona, ganancia, pago_via, gracia_dias, orden, primer_pago,
                            clave, organizadora_id, medios, ganancia_pct, entran_solos)
  values (v_nombre, v_modalidad, v_frecuencia, v_dias, v_cuota, v_cupo, v_npf,
          v_tope, v_ganancia, v_via, v_gracia, v_orden, v_primer, v_clave, v_yo, v_medios, v_pct, v_entran)
  returning id into v_id;

  select coalesce(nullif(trim(pe.nombre || ' ' || pe.apellido), ''), 'Quien organiza'), pp.telefono
    into v_mi_nombre, v_tel
    from public.personas pe left join public.personas_privado pp on pp.persona_id = pe.id
   where pe.id = v_yo;

  declare v_m uuid;
  begin
    insert into public.miembros (san_id, persona_id, nombre, numeros, rol, estado, unido)
    values (v_id, v_yo, v_mi_nombre, v_mis, 'organizadora', 'activo', now())
    returning id into v_m;
    if v_tel is not null then
      insert into public.miembros_contacto (miembro_id, telefono, acepta_mensajes)
      values (v_m, v_tel, true);
    end if;
  end;

  insert into public.ajustes_recordatorios (san_id) values (v_id);
  return v_id;
end;
$function$;

create or replace function public.invitar(p_san uuid, p_nombre text, p_telefono text, p_numeros numeric DEFAULT 1, p_sin_app boolean DEFAULT false)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.sanes;
  v_tel text;
  v_persona uuid;
  v_id uuid;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede invitar';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede invitar'; end if;
  if p_nombre is null or trim(p_nombre) = '' then raise exception 'Ponle un nombre a quien invitas'; end if;
  if nullif(trim(coalesce(p_telefono, '')), '') is null then
    if not coalesce(p_sin_app, false) then raise exception 'Falta el teléfono'; end if;
    v_tel := null;
  else
    v_tel := public.telefono_o_error(p_telefono);
    if exists (select 1 from public.personas_privado pp where pp.persona_id = auth.uid() and pp.telefono = v_tel) then raise exception 'Ese número es el tuyo'; end if;
  end if;
  perform public.revisar_numeros(s.medios, p_numeros, s.numeros_por_fecha);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
  end if;
  if v_tel is not null and exists (
    select 1 from public.miembros_contacto c join public.miembros m on m.id = c.miembro_id
    where m.san_id = p_san and c.telefono = v_tel and m.estado in ('invitado', 'activo')
  ) then
    raise exception 'Ya invitaste a ese número';
  end if;
  if p_numeros > s.cupo - public.numeros_ocupados(p_san) then
    raise exception 'Solo quedan % números', public.num_txt(s.cupo - public.numeros_ocupados(p_san));
  end if;
  perform public.usar_tope('personas');
  if coalesce(p_sin_app, false) then
    return public.agregar_sin_app(p_san, p_nombre, v_tel, p_numeros);
  end if;
  v_persona := public.persona_por_telefono(v_tel);
  if v_persona = auth.uid() then raise exception 'Ese número es el tuyo'; end if;
  if v_persona is not null and exists (
    select 1 from public.miembros m where m.san_id = p_san and m.persona_id = v_persona
  ) then
    raise exception 'Esa persona ya está en el san';
  end if;
  v_id := public.agregar_invitado(p_san, p_nombre, v_tel, p_numeros, v_persona);
  if v_persona is not null then
    perform public.aviso(v_persona, 'invitacion',
      format('Te invitaron a %s', s.nombre), jsonb_build_object('san_id', p_san, 'miembro_id', v_id));
  end if;
  return v_id;
end;
$function$;

create or replace function public.armar_san(p_san uuid, p_fechas jsonb, p_gente jsonb, p_cupo numeric DEFAULT NULL::numeric)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.sanes;
  v_org public.miembros;
  v_n integer;
  v_orgs integer;
  v_total numeric;
  v_tels text[] := '{}';
  v_sin_tel integer := 0;
  v_tel text;
  v_persona uuid;
  v_m uuid;
  v_fecha uuid;
  v_nombre text;
  v_numeros numeric;
  v_sorteo boolean;
  v_yo boolean;
  e jsonb;
  c jsonb;
  r record;
begin
  perform set_config('misan.sin_anotar', 'on', true);
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede armar el san';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede armar'; end if;
  if s.orden = 'rifa_cada_entrega' then raise exception 'En un san que se rifa no se arman turnos.'; end if;
  v_sorteo := s.orden = 'sorteo_app';
  perform 1 from public.miembros m where m.san_id = p_san for update;
  if exists (select 1 from public.miembros m where m.san_id = p_san and m.rol = 'miembro' and m.estado = 'activo' and not m.sin_app) then
    raise exception 'Ya hay gente que entró a este san: cambia los números y las fechas uno por uno';
  end if;
  select * into v_org from public.miembros where san_id = p_san and rol = 'organizadora';
  -- DB16: el cambio de cupo va en la misma transacción: si el armado falla, el cupo no cambia
  if p_cupo is not null then
    perform public.cambiar_cupo(p_san, p_cupo);
    select * into s from public.sanes where id = p_san;
  end if;
  if p_fechas is null or jsonb_typeof(p_fechas) <> 'array' or p_gente is null or jsonb_typeof(p_gente) <> 'array' then
    raise exception 'El armado no tiene el formato correcto';
  end if;

  -- Fechas: de 1 a N, sin huecos y crecientes.
  v_n := s.cupo / s.numeros_por_fecha;
  if jsonb_array_length(p_fechas) <> v_n then
    raise exception 'El san necesita % fechas y vienen %', v_n, jsonb_array_length(p_fechas);
  end if;
  if exists (select 1 from jsonb_array_elements(p_fechas) x where (x ->> 'n') is null or (x ->> 'fecha') is null) then
    raise exception 'Falta el número o la fecha de una de las entregas';
  end if;
  if (select array_agg((x ->> 'n')::int order by (x ->> 'n')::int) from jsonb_array_elements(p_fechas) x)
     is distinct from (select array_agg(i) from generate_series(1, v_n) i) then
    raise exception 'Las fechas tienen que numerarse del 1 al %, sin huecos', v_n;
  end if;
  if exists (
    select 1 from (
      select (x ->> 'fecha')::date as f,
             lag((x ->> 'fecha')::date) over (order by (x ->> 'n')::int) as antes
      from jsonb_array_elements(p_fechas) x
    ) y where y.antes is not null and y.f <= y.antes
  ) then
    raise exception 'Las fechas tienen que ir de la más cercana a la más lejana';
  end if;

  -- Gente: cada persona cuadra por sí sola.
  select count(*) into v_orgs from jsonb_array_elements(p_gente) x where coalesce((x ->> 'yo')::boolean, false);
  if v_orgs > 1 then raise exception 'Solo una persona puede ser quien organiza'; end if;
  v_total := case when v_orgs = 0 then v_org.numeros else 0 end;
  for e in select x from jsonb_array_elements(p_gente) x loop
    v_nombre := trim(coalesce(e ->> 'nombre', ''));
    v_numeros := (e ->> 'numeros')::numeric;
    v_yo := coalesce((e ->> 'yo')::boolean, false);
    if v_yo and coalesce((e ->> 'sin_app')::boolean, false) then
      raise exception 'Quien organiza no puede ser una persona sin la app';
    end if;
    if v_nombre = '' then raise exception 'Falta el nombre de una persona'; end if;
    if v_numeros is null or v_numeros <= 0 then
      raise exception '% tiene que llevar más de cero números', v_nombre;
    end if;
    if s.tope_por_persona is not null and v_numeros > s.tope_por_persona then
      raise exception '% pasa el tope de % por persona', v_nombre, public.num_txt(s.tope_por_persona);
    end if;
    perform public.revisar_numeros(s.medios, v_numeros, s.numeros_por_fecha);
    if jsonb_typeof(coalesce(e -> 'cobros', '[]'::jsonb)) <> 'array' then
      raise exception 'Los cobros de % no tienen el formato correcto', v_nombre;
    end if;
    if exists (
      select 1 from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k
      where (k ->> 'n') is null or (k ->> 'n')::int not between 1 and v_n
         or coalesce((k ->> 'numeros')::numeric, 0) <= 0
    ) then
      raise exception 'Un cobro de % tiene fecha o números que no valen', v_nombre;
    end if;
    perform public.revisar_numeros(s.medios, (k ->> 'numeros')::numeric, s.numeros_por_fecha)
      from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k;
    if exists (
      select 1 from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k
      group by (k ->> 'n')::int having count(*) > 1
    ) then
      raise exception '% aparece dos veces en la misma fecha', v_nombre;
    end if;
    if jsonb_array_length(coalesce(e -> 'cobros', '[]'::jsonb)) > 1 then
      raise exception 'Cada persona cobra en una sola fecha.';
    end if;
    if v_sorteo and exists (select 1 from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k
                             where not coalesce((k ->> 'pedido')::boolean, false)) then
      raise exception 'En un san que se sortea en la app solo se colocan a mano los turnos pedidos';
    end if;
    if not (v_sorteo and jsonb_array_length(coalesce(e -> 'cobros', '[]'::jsonb)) = 0)
       and (select coalesce(sum((k ->> 'numeros')::numeric), 0)
          from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k) <> v_numeros then
      raise exception '% lleva % números pero sus cobros suman %', v_nombre, public.num_txt(v_numeros),
        public.num_txt((select coalesce(sum((k ->> 'numeros')::numeric), 0)
           from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k));
    end if;
    if not v_yo then
      if nullif(trim(coalesce(e ->> 'telefono', '')), '') is null then
        if not coalesce((e ->> 'sin_app')::boolean, false) then v_sin_tel := v_sin_tel + 1; end if;
      else
        v_tel := public.normalizar_telefono(e ->> 'telefono');
        if v_tel is null then raise exception 'El teléfono de % necesita el código del país.', v_nombre; end if;
        if v_tel = any (v_tels) then raise exception 'Hay un teléfono repetido'; end if;
        v_tels := v_tels || v_tel;
        if public.persona_por_telefono(v_tel) = auth.uid()
           or exists (select 1 from public.personas_privado pp where pp.persona_id = auth.uid() and pp.telefono = v_tel) then
          raise exception 'El teléfono de % es el tuyo', v_nombre;
        end if;
      end if;
    end if;
    v_total := v_total + v_numeros;
  end loop;

  if v_sin_tel > 0 then
    raise exception '%', case when v_sin_tel = 1 then 'Falta 1 teléfono' else format('Faltan %s teléfonos', v_sin_tel) end;
  end if;

  -- El total y cada fecha.
  if v_total < s.cupo then
    raise exception '%', case when s.cupo - v_total = 1 then 'Falta 1 número por repartir'
                              else format('Faltan %s números por repartir', public.num_txt(s.cupo - v_total)) end;
  end if;
  if v_total > s.cupo then
    raise exception 'Sobran % números: el cupo es %', public.num_txt(v_total - s.cupo), s.cupo;
  end if;
  for r in
    select (x ->> 'n')::int as n,
           coalesce((select sum((k ->> 'numeros')::numeric)
                       from jsonb_array_elements(p_gente) g,
                            jsonb_array_elements(coalesce(g -> 'cobros', '[]'::jsonb)) k
                      where (k ->> 'n')::int = (x ->> 'n')::int), 0) as suma
    from jsonb_array_elements(p_fechas) x
    order by 1
  loop
    if (not v_sorteo and r.suma <> s.numeros_por_fecha) or (v_sorteo and r.suma > s.numeros_por_fecha) then
      raise exception 'La fecha % suma % de %', r.n, public.num_txt(r.suma), s.numeros_por_fecha;
    end if;
  end loop;

  perform public.usar_tope('personas', (select count(*)::int from jsonb_array_elements(p_gente) x where not coalesce((x ->> 'yo')::boolean, false)));
  -- Todo cuadra: se guarda en esta misma transacción.
  delete from public.fechas where san_id = p_san;
  delete from public.miembros where san_id = p_san and rol = 'miembro' and (estado <> 'activo' or sin_app);
  for e in select x from jsonb_array_elements(p_fechas) x order by (x ->> 'n')::int loop
    insert into public.fechas (san_id, n, fecha)
    values (p_san, (e ->> 'n')::smallint, (e ->> 'fecha')::date);
  end loop;
  for e in select x from jsonb_array_elements(p_gente) x loop
    v_numeros := (e ->> 'numeros')::numeric;
    if coalesce((e ->> 'yo')::boolean, false) then
      v_m := v_org.id;
      update public.miembros set numeros = v_numeros where id = v_m;
    else
      v_tel := public.normalizar_telefono(nullif(trim(coalesce(e ->> 'telefono', '')), ''));
      if coalesce((e ->> 'sin_app')::boolean, false) then
        v_m := public.agregar_sin_app(p_san, e ->> 'nombre', v_tel, v_numeros);
      else
        v_m := public.agregar_invitado(p_san, e ->> 'nombre', v_tel, v_numeros,
                                       public.persona_por_telefono(v_tel));
      end if;
    end if;
    for c in select k from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k loop
      select f.id into v_fecha from public.fechas f where f.san_id = p_san and f.n = (c ->> 'n')::int;
      insert into public.cobros (fecha_id, miembro_id, numeros, via, pedido)
      values (v_fecha, v_m, (c ->> 'numeros')::numeric, s.pago_via, coalesce((c ->> 'pedido')::boolean, false));
    end loop;
  end loop;
  perform set_config('misan.sin_anotar', '', true);
  perform public.anotar_cambios(p_san);
exception
  when invalid_text_representation or invalid_datetime_format or datetime_field_overflow
       or invalid_parameter_value or numeric_value_out_of_range or null_value_not_allowed then
    raise exception 'El armado no tiene el formato correcto';
end;
$function$;

create or replace function public.guardar_mi_telefono(p_telefono text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_yo uuid := public.quien();
  v_fila public.personas_privado;
  v_tel text;
begin
  select * into v_fila from public.personas_privado pp where pp.persona_id = v_yo for update;
  if nullif(btrim(coalesce(p_telefono, '')), '') is null then
    if v_fila.telefono is not null and v_fila.telefono_validado_en is not null then
      raise exception 'Tu celular ya está validado; todavía no se puede cambiar.';
    end if;
    update public.personas_privado set telefono = null, telefono_validado_en = null where persona_id = v_yo;
    return null;
  end if;
  v_tel := public.normalizar_telefono_cuenta(p_telefono);
  if v_tel is null then raise exception 'Ese número necesita el código del país.'; end if;
  if v_fila.telefono_validado_en is not null then
    if v_fila.telefono = v_tel then return v_tel; end if;
    raise exception 'Tu celular ya está validado; todavía no se puede cambiar.';
  end if;
  if exists (select 1 from public.personas_privado pp where pp.telefono = v_tel and pp.persona_id <> v_yo) then
    raise exception 'Ese número ya está en otra cuenta.';
  end if;
  if v_fila.telefono is distinct from v_tel then perform public.usar_tope('celular'); end if;
  insert into public.personas_privado (persona_id, telefono, telefono_validado_en) values (v_yo, v_tel, null)
  on conflict (persona_id) do update set telefono = excluded.telefono, telefono_validado_en = null;
  return v_tel;
end;
$function$;

grant execute on function public.crear_san(jsonb), public.invitar(uuid, text, text, numeric, boolean), public.armar_san(uuid, jsonb, jsonb, numeric),
  public.guardar_mi_telefono(text) to authenticated;
