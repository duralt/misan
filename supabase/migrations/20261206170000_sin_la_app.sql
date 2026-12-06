-- DB12 · personas «sin la app» que lleva quien organiza.

alter table public.miembros add column sin_app boolean not null default false;
alter table public.miembros add constraint miembros_sin_app_check check (not sin_app or (persona_id is null and rol <> 'organizadora'));
alter table public.movimientos_sorteo drop constraint movimientos_sorteo_tipo_check;
alter table public.movimientos_sorteo add constraint movimientos_sorteo_tipo_check
  check (tipo in ('fecha', 'numeros', 'turno_fijo', 'entra', 'sale', 'cambio_aprobado', 'pedido_por', 'salida', 'sin_app'));
alter table public.pagos add column anotado_por uuid references public.personas (id) on delete set null;
create index pagos_anotado_por_idx on public.pagos (anotado_por);
alter table public.borradores add column san_id uuid references public.sanes (id) on delete set null;
create index borradores_san_idx on public.borradores (san_id);

-- Su cobro es siempre por quien organiza
create function public.cobro_sin_app_trigger() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.miembros m where m.id = new.miembro_id and m.sin_app) then
    new.via := 'organizadora';
  end if;
  return new;
end;
$$;
create trigger cobros_sin_app before insert or update of miembro_id, via on public.cobros
  for each row execute function public.cobro_sin_app_trigger();

-- El código personal: lo tienen las filas `invitado`; las `sin_app` solo cuando se pide con invitar_a_la_app
create or replace function public.invitacion_codigo_trigger() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.sin_app then
    return null;
  elsif new.estado = 'invitado' then
    insert into public.miembros_invitacion (miembro_id, codigo) values (new.id, public.gen_codigo_invitacion())
    on conflict (miembro_id) do nothing;
  else
    delete from public.miembros_invitacion where miembro_id = new.id;
  end if;
  return null;
end;
$$;
drop trigger miembros_invitacion_codigo on public.miembros;
create trigger miembros_invitacion_codigo after insert or update of estado, sin_app on public.miembros
  for each row execute function public.invitacion_codigo_trigger();

-- Un celular que ya es de una cuenta validada no se agrega «sin la app»; cada consulta cuenta contra el tope diario
-- de búsquedas de teléfonos (consultas_telefono). Nota: al negarse, la transacción se deshace y esa consulta no se guarda.
create function public.sin_app_celular_libre(p_tel text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_hoy integer;
begin
  if p_tel is null then return; end if;
  select c.cantidad into v_hoy from public.consultas_telefono c where c.persona_id = auth.uid() and c.dia = current_date;
  if coalesce(v_hoy, 0) + 1 > 1000 then raise exception 'Ya buscaste muchos números hoy; prueba mañana'; end if;
  insert into public.consultas_telefono as c (persona_id, dia, cantidad) values (auth.uid(), current_date, 1)
  on conflict (persona_id, dia) do update set cantidad = c.cantidad + 1;
  if public.persona_por_telefono(p_tel) is not null then
    raise exception 'Ese celular ya tiene cuenta en MiSan: invítala con la app.';
  end if;
end;
$$;

create function public.agregar_sin_app(p_san uuid, p_nombre text, p_tel text, p_numeros numeric) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  perform public.sin_app_celular_libre(p_tel);
  insert into public.miembros (san_id, persona_id, nombre, numeros, estado, sin_app, unido)
  values (p_san, null, trim(p_nombre), p_numeros, 'activo', true, now()) returning id into v_id;
  if p_tel is not null then
    insert into public.miembros_contacto (miembro_id, telefono) values (v_id, p_tel);
  end if;
  return v_id;
end;
$$;

-- invitar con un dato más
drop function public.invitar(uuid, text, text, numeric);
create function public.invitar(p_san uuid, p_nombre text, p_telefono text, p_numeros numeric default 1, p_sin_app boolean default false)
returns uuid
language plpgsql security definer set search_path = '' as $$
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
$$;

create or replace function public.armar_san(p_san uuid, p_fechas jsonb, p_gente jsonb)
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
        if public.persona_por_telefono(v_tel) = auth.uid() then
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

create or replace function public.unirse_con_clave(p_clave text, p_numeros numeric DEFAULT 1)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_yo uuid := public.quien();
  s public.sanes;
  v_tel text;
  v_m public.miembros;
  v_id uuid;
  v_nombre text;
begin
  select * into s from public.sanes where clave = upper(trim(p_clave)) and estado = 'formando' for update;
  if not found then raise exception 'Esa clave no existe o el san ya empezó'; end if;
  select pp.telefono into v_tel from public.personas_privado pp
   where pp.persona_id = v_yo and pp.telefono_validado_en is not null;
  select * into v_m from public.miembros m where m.san_id = s.id and m.persona_id = v_yo;
  if v_m.id is null and v_tel is not null then
    select m.* into v_m from public.miembros m
      join public.miembros_contacto c on c.miembro_id = m.id
     where m.san_id = s.id and m.persona_id is null and not m.sin_app and c.telefono = v_tel
     limit 1;
  end if;
  if v_m.id is not null then
    if v_m.estado = 'activo' then raise exception 'Ya estás en este san'; end if;
    if v_m.estado in ('rechazo', 'salio')
       and v_m.numeros > s.cupo - public.numeros_ocupados(s.id) then
      raise exception 'Solo quedan % números', public.num_txt(s.cupo - public.numeros_ocupados(s.id));
    end if;
    update public.miembros set persona_id = v_yo, estado = 'activo', unido = now() where id = v_m.id;
    return v_m.id;
  end if;
  if not s.entran_solos then
    raise exception 'Este san es por invitación: pídele tu enlace a quien organiza.';
  end if;
  perform public.revisar_numeros(s.medios, p_numeros, s.numeros_por_fecha);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
  end if;
  if p_numeros > s.cupo - public.numeros_ocupados(s.id) then
    raise exception 'Solo quedan % números', public.num_txt(s.cupo - public.numeros_ocupados(s.id));
  end if;
  select coalesce(nullif(trim(pe.nombre || ' ' || pe.apellido), ''), 'Sin nombre') into v_nombre
    from public.personas pe where pe.id = v_yo;
  insert into public.miembros (san_id, persona_id, nombre, numeros, estado, unido)
  values (s.id, v_yo, v_nombre, p_numeros, 'activo', now())
  returning id into v_id;
  if v_tel is not null then
    insert into public.miembros_contacto (miembro_id, telefono) values (v_id, v_tel);
  end if;
  return v_id;
end;
$function$;

create or replace function public.fijar_telefono_validado(p_persona uuid, p_tel text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_ya boolean;
begin
  select exists (select 1 from public.personas_privado pp where pp.persona_id = p_persona and pp.telefono = p_tel and pp.telefono_validado_en is not null) into v_ya;
  if p_tel is null then raise exception 'Ese teléfono no es válido'; end if;
  if exists (select 1 from public.personas_privado pp
              where pp.telefono = p_tel and pp.persona_id <> p_persona and pp.telefono_validado_en is not null) then
    raise exception 'Ese teléfono ya está validado en otra cuenta';
  end if;
  update public.personas_privado set telefono = null
   where telefono = p_tel and persona_id <> p_persona and telefono_validado_en is null;
  update public.personas_privado
     set telefono = p_tel,
         telefono_validado_en = case when telefono = p_tel and telefono_validado_en is not null
                                     then telefono_validado_en else now() end
   where persona_id = p_persona;
  update public.miembros m
     set persona_id = p_persona
    from public.miembros_contacto c
   where c.miembro_id = m.id and m.persona_id is null and not m.sin_app and c.telefono = p_tel
     and not exists (select 1 from public.miembros o where o.san_id = m.san_id and o.persona_id = p_persona);
  -- una persona que lleva quien organiza NO se engancha sola: se avisa a quien organiza para que le pase su lugar
  if not v_ya then
    perform public.aviso(s.organizadora_id, 'sin_app_ya_tiene_app', format('%s ya tiene la app: pásale su lugar.', m.nombre),
                         jsonb_build_object('san_id', s.id, 'miembro_id', m.id))
      from public.miembros m
      join public.miembros_contacto c on c.miembro_id = m.id
      join public.sanes s on s.id = m.san_id
     where m.sin_app and c.telefono = p_tel and s.estado in ('formando', 'activo');
  end if;
end;
$function$;

create or replace function public.poner_telefono(p_miembro uuid, p_telefono text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  m public.miembros;
  s public.sanes;
  v_tel text := public.normalizar_telefono(p_telefono);
  v_persona uuid;
begin
  perform public.quien();
  select * into m from public.miembros where id = p_miembro;
  if not found then raise exception 'Ese miembro no existe'; end if;
  select * into s from public.sanes where id = m.san_id;
  if not public.es_organizadora(s.id) then
    raise exception 'Solo quien organiza cambia teléfonos';
  end if;
  if v_tel is null then raise exception 'Ese número necesita el código del país.'; end if;
  if exists (
    select 1 from public.miembros_contacto c join public.miembros o on o.id = c.miembro_id
    where o.san_id = s.id and o.id <> m.id and c.telefono = v_tel and o.estado in ('invitado', 'activo')
  ) then
    raise exception 'Ese teléfono ya está en este san';
  end if;
  insert into public.miembros_contacto (miembro_id, telefono) values (m.id, v_tel)
  on conflict (miembro_id) do update set telefono = excluded.telefono;
  if m.persona_id is null and not m.sin_app then
    v_persona := public.persona_por_telefono(v_tel);
    if v_persona is not null and v_persona <> auth.uid()
       and not exists (select 1 from public.miembros o where o.san_id = s.id and o.persona_id = v_persona) then
      update public.miembros set persona_id = v_persona where id = m.id;
      if m.estado = 'invitado' then
        perform public.aviso(v_persona, 'invitacion',
          format('Te invitaron a %s', s.nombre), jsonb_build_object('san_id', s.id, 'miembro_id', m.id));
      end if;
    end if;
  end if;
end;
$function$;

create or replace function public.pedir_division(p_san uuid, p_nombre text, p_telefono text, p_numeros numeric)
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
  insert into public.divisiones (san_id, miembro_id, nombre, telefono, numeros)
  values (p_san, m.id, trim(p_nombre), v_tel, p_numeros) returning id into v_id;
  perform public.aviso(v_persona, 'division_pedida',
    format('%s te invita a dividir un número en %s', m.nombre, s.nombre),
    jsonb_build_object('division_id', v_id, 'san_id', p_san));
  perform public.aviso(s.organizadora_id, 'division_pedida',
    format('%s quiere dividir su número en %s con %s', m.nombre, s.nombre, trim(p_nombre)),
    jsonb_build_object('division_id', v_id, 'san_id', p_san));
  return v_id;
end;
$function$;

create or replace function public.revisar_pago(p_pago uuid, p_estado estado_pago)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  g public.pagos;
  v_san uuid;
  v_para_persona uuid;
  v_de_persona uuid;
begin
  perform public.quien();
  if p_estado not in ('confirmado', 'rechazado', 'no_llego') then
    raise exception 'Estado de pago no válido';
  end if;
  select * into g from public.pagos where id = p_pago;
  if not found then raise exception 'Ese pago no existe'; end if;
  perform public.bloquear_miembros(array[g.de_miembro_id, g.para_miembro_id]);
  select f.san_id into v_san from public.fechas f where f.id = g.fecha_id;
  -- Revisa quien recibe: el que cobra (directo) o la organizadora (cuando cobra por ella).
  select m.persona_id into v_para_persona from public.miembros m where m.id = g.para_miembro_id;
  if v_para_persona is distinct from auth.uid()
     and not (v_para_persona is null and public.es_organizadora(v_san)
              and exists (select 1 from public.miembros ms where ms.id = g.para_miembro_id and ms.sin_app)) then
    raise exception 'Solo quien recibe el pago lo puede revisar';
  end if;
  if g.estado = 'confirmado' then raise exception 'Ese pago ya está confirmado'; end if;
  update public.pagos
     set estado = p_estado, revisado_por = auth.uid(), revisado = now(),
         anotado_por = case when v_para_persona is null and exists (select 1 from public.miembros ms where ms.id = g.para_miembro_id and ms.sin_app) then auth.uid() else anotado_por end
   where id = p_pago;
  select m.persona_id into v_de_persona from public.miembros m where m.id = g.de_miembro_id;
  perform public.aviso(v_de_persona, 'pago_revisado',
    case p_estado
      when 'confirmado' then format('Confirmaron tu pago de RD$%s', g.monto)
      when 'rechazado' then format('Rechazaron tu pago de RD$%s', g.monto)
      else format('No les llegó tu pago de RD$%s', g.monto)
    end,
    jsonb_build_object('pago_id', p_pago, 'san_id', v_san, 'estado', p_estado));
  perform public.evaluar_pagos_san(v_san);
end;
$function$;


-- Lo que el código personal ve y lista
create or replace function public.invitaciones_del_san(p_san uuid)
returns table(miembro_id uuid, nombre text, numeros numeric, codigo text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  if not public.es_organizadora(p_san) then raise exception 'Solo quien organiza ve las invitaciones'; end if;
  return query
    select m.id, m.nombre, m.numeros, c.codigo
      from public.miembros m join public.miembros_invitacion c on c.miembro_id = m.id
     where m.san_id = p_san and (m.estado = 'invitado' or m.sin_app)
       and not exists (select 1 from public.salidas x where x.toma_miembro_id = m.id)
       and not exists (select 1 from public.divisiones d where d.nuevo_miembro_id = m.id)
     order by m.nombre, m.id;
end;
$$;

create or replace function public.ver_invitacion(p_clave text)
returns table(nombre text, modalidad public.modalidad_san, frecuencia public.frecuencia_san, cuota integer, cupo integer,
              organizadora text, lugares_libres numeric, medios boolean, ganancia_pct smallint, ganancia_por_numero integer,
              orden public.orden_san, dias smallint[], primera_fecha date, numeros_por_fecha integer,
              tope_por_persona numeric, entran_solos boolean, para_nombre text, numeros numeric, personal boolean)
language sql stable security definer set search_path = '' as $$
  select s.nombre, s.modalidad, s.frecuencia, s.cuota, s.cupo,
         pe.nombre || coalesce(' ' || left(nullif(trim(pe.apellido), ''), 1) || '.', ''),
         greatest(s.cupo - public.numeros_ocupados(s.id), 0),
         s.medios, s.ganancia_pct,
         floor((s.cupo::numeric * s.cuota / s.numeros_por_fecha) * s.ganancia_pct / 100)::integer,
         s.orden, s.dias,
         coalesce((select min(f.fecha) from public.fechas f where f.san_id = s.id), s.primer_pago),
         s.numeros_por_fecha, s.tope_por_persona, s.entran_solos,
         per.nombre, per.numeros, per.nombre is not null
  from public.sanes s
  join public.personas pe on pe.id = s.organizadora_id
  left join lateral (
    select m.nombre, m.numeros from public.miembros_invitacion c join public.miembros m on m.id = c.miembro_id
     where c.codigo = trim(coalesce(p_clave, '')) and m.san_id = s.id
       and ((m.estado = 'invitado' and s.estado = 'formando') or m.sin_app)
  ) per on true
  where (s.estado = 'formando' and s.clave = upper(trim(coalesce(p_clave, '')))) or per.nombre is not null;
$$;

create or replace function public.aceptar_invitacion(p_codigo text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); v_cod text := trim(coalesce(p_codigo, '')); v_san uuid; m public.miembros; s public.sanes;
begin
  select mm.san_id into v_san from public.miembros mm join public.miembros_invitacion c on c.miembro_id = mm.id where c.codigo = v_cod;
  if v_san is null then raise exception 'Esa invitación no existe o ya se usó.'; end if;
  -- Orden de bloqueos, el mismo de armar_san y sortear_reparto: primero el san, luego sus miembros.
  select * into s from public.sanes where id = v_san for update;
  perform 1 from public.miembros where san_id = v_san order by id for update;
  select mm.* into m from public.miembros mm join public.miembros_invitacion c on c.miembro_id = mm.id where c.codigo = v_cod;
  if not found or (m.estado <> 'invitado' and not m.sin_app) or (m.persona_id is not null and m.persona_id <> v_yo) then
    raise exception 'Esa invitación no existe o ya se usó.';
  end if;
  if exists (select 1 from public.miembros o where o.san_id = m.san_id and o.persona_id = v_yo and o.id <> m.id) then
    raise exception 'Ya estás en este san.';
  end if;
  -- una persona que llevaba quien organiza puede pasarse a la app con el san ya andando
  if s.estado <> 'formando' and not m.sin_app then raise exception 'El san ya empezó'; end if;
  begin
    update public.miembros set persona_id = v_yo, estado = 'activo', sin_app = false, unido = coalesce(unido, now()) where id = m.id;
  exception when unique_violation then
    raise exception 'Ya estás en este san.';
  end;
  -- Cobros de quien llevaba quien organiza: con el san formando vuelven al camino del san (como llevar_sin_app(false));
  -- con el san activo siguen por quien organiza (no se cambia el camino del dinero a mitad).
  if m.sin_app and s.estado = 'formando' then
    update public.cobros set via = s.pago_via where miembro_id = m.id;
  end if;
  delete from public.miembros_invitacion where miembro_id = m.id;
  perform public.aviso(s.organizadora_id, 'invitacion_respondida',
    format('%s aceptó la invitación a %s', m.nombre, s.nombre),
    jsonb_build_object('san_id', s.id, 'miembro_id', m.id));
  return m.id;
end;
$$;

create or replace function public.rechazar_invitacion(p_codigo text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); v_cod text := trim(coalesce(p_codigo, '')); v_san uuid; m public.miembros; s public.sanes;
begin
  select mm.san_id into v_san from public.miembros mm join public.miembros_invitacion c on c.miembro_id = mm.id where c.codigo = v_cod;
  if v_san is null then raise exception 'Esa invitación no existe o ya se usó.'; end if;
  select * into s from public.sanes where id = v_san for update;
  perform 1 from public.miembros where san_id = v_san order by id for update;
  select mm.* into m from public.miembros mm join public.miembros_invitacion c on c.miembro_id = mm.id where c.codigo = v_cod;
  if not found or (m.estado <> 'invitado' and not m.sin_app) or (m.persona_id is not null and m.persona_id <> v_yo) then
    raise exception 'Esa invitación no existe o ya se usó.';
  end if;
  if m.sin_app then
    -- no quiere la app: sigue siendo una persona que lleva quien organiza
    delete from public.miembros_invitacion where miembro_id = m.id;
    return;
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó'; end if;
  update public.miembros set estado = 'rechazo', unido = null where id = m.id;
  perform public.aviso(s.organizadora_id, 'invitacion_respondida',
    format('%s rechazó la invitación a %s', m.nombre, s.nombre),
    jsonb_build_object('san_id', s.id, 'miembro_id', m.id));
end;
$$;

create function public.llevar_sin_app(p_miembro uuid, p_si boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare m public.miembros; s public.sanes; v_pers text;
begin
  perform public.quien();
  select * into m from public.miembros where id = p_miembro;
  if not found then raise exception 'Esa persona no existe'; end if;
  select * into s from public.sanes where id = m.san_id for update;
  if not public.es_organizadora(s.id) then raise exception 'Solo quien organiza lleva a una persona sin la app'; end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó'; end if;
  if m.rol = 'organizadora' then raise exception 'Quien organiza no puede ser una persona sin la app'; end if;
  if p_si is null then raise exception 'Falta decir si la lleva quien organiza'; end if;
  if p_si then
    if m.sin_app then return; end if;
    if m.persona_id is not null then raise exception 'Esa persona ya tiene cuenta en MiSan: tiene que aceptar ella.'; end if;
    if m.estado <> 'invitado' then raise exception 'Solo se puede llevar a quien todavía no aceptó'; end if;
    update public.miembros set sin_app = true, estado = 'activo', unido = now() where id = m.id;
    delete from public.miembros_invitacion where miembro_id = m.id;
    update public.cobros set via = 'organizadora' where miembro_id = m.id;
  else
    -- Al volver queda `invitado`: es una invitación normal, así que el enganche por celular validado es el de siempre.
    if not m.sin_app then return; end if;
    if exists (select 1 from public.pagos g where g.de_miembro_id = m.id or g.para_miembro_id = m.id) then
      raise exception 'Ya tiene pagos anotados: no se puede volver a invitar';
    end if;
    select c.telefono into v_pers from public.miembros_contacto c where c.miembro_id = m.id;
    update public.miembros set sin_app = false, estado = 'invitado', unido = null,
           persona_id = case when v_pers is null then null else public.persona_por_telefono(v_pers) end
     where id = m.id;
    update public.cobros set via = s.pago_via where miembro_id = m.id;
  end if;
  -- con el sorteo ya hecho, el cambio queda apuntado (en los dos sentidos) y lo ve ver_sorteo
  if s.foto_anotada is not null then
    insert into public.movimientos_sorteo (san_id, miembro_id, tipo, nombre, detalle, por)
    values (s.id, m.id, 'sin_app', m.nombre, jsonb_build_object('sin_app', p_si), auth.uid());
  end if;
end;
$$;

create function public.invitar_a_la_app(p_miembro uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare m public.miembros; s public.sanes; v_cod text;
begin
  perform public.quien();
  select * into m from public.miembros where id = p_miembro;
  if not found then raise exception 'Esa persona no existe'; end if;
  select * into s from public.sanes where id = m.san_id for update;
  if not public.es_organizadora(s.id) then raise exception 'Solo quien organiza invita a una persona a la app'; end if;
  if not m.sin_app then raise exception 'Esa persona ya usa la app'; end if;
  if s.estado not in ('formando', 'activo') then raise exception 'El san ya terminó'; end if;
  delete from public.miembros_invitacion where miembro_id = m.id;
  v_cod := public.gen_codigo_invitacion();
  insert into public.miembros_invitacion (miembro_id, codigo) values (m.id, v_cod);
  return v_cod;
end;
$$;

-- Anotar por ella el pago de su cuota
create function public.anotar_pago_por(p_fecha uuid, p_miembro uuid, p_captura_path text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  f public.fechas; s public.sanes; m public.miembros; e record; c record;
  v_org uuid; v_k numeric; v_parte numeric; v_resto integer; v_pago uuid; v_primero uuid := null;
  v_estado public.estado_pago; v_para_m public.miembros; v_id uuid;
begin
  perform public.quien();
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  if not public.es_organizadora(f.san_id) then raise exception 'Solo quien organiza anota pagos por otra persona'; end if;
  select * into s from public.sanes where id = f.san_id for update;
  if s.estado <> 'activo' then raise exception 'El san todavía no está activo'; end if;
  select * into m from public.miembros where id = p_miembro and san_id = f.san_id and estado = 'activo';
  if m.id is null then raise exception 'Esa persona no está en este san'; end if;
  if not m.sin_app then raise exception 'Esa persona usa la app: su pago lo envía ella'; end if;
  if p_captura_path is not null and (
    left(p_captura_path, length(auth.uid()::text) + 1) <> auth.uid()::text || '/'
    or not exists (select 1 from storage.objects o where o.bucket_id = 'capturas' and o.name = p_captura_path)
  ) then
    raise exception 'Esa captura no es tuya';
  end if;
  v_org := public.org_miembro(f.san_id);
  perform public.bloquear_miembros((select array_agg(x.id) from public.miembros x where x.san_id = f.san_id and x.estado = 'activo'));
  select * into e from public.estado_cuotas x where x.fecha_id = p_fecha and x.miembro_id = p_miembro;
  if e.debe is null or e.debe <= 0 then raise exception 'Esa persona no debe nada en esa fecha'; end if;
  if exists (select 1 from public.cubiertas u where u.fecha_id = p_fecha and u.deudor_miembro_id = p_miembro) then
    raise exception 'Esa cuota ya está cubierta';
  end if;
  if e.enviado + e.confirmado >= e.debe then raise exception 'Ya no le falta nada por pagar en esa fecha'; end if;
  if e.enviado + e.confirmado > 0 then raise exception 'Esa cuota ya tiene un pago enviado o confirmado'; end if;
  select sum(k.numeros) into v_k from public.cobros k where k.fecha_id = p_fecha;
  if v_k is null then raise exception 'Nadie cobra en esa fecha'; end if;
  for c in
    select case when k.via = 'directo' then k.miembro_id else v_org end as para, sum(k.numeros) as numeros
      from public.cobros k where k.fecha_id = p_fecha group by 1 order by 1
  loop
    v_parte := e.debe * c.numeros / v_k;
    if v_parte <> trunc(v_parte) then raise exception 'La cuenta no da pesos enteros.'; end if;
    if c.para = p_miembro then continue; end if;
    select * into v_para_m from public.miembros where id = c.para;
    if exists (select 1 from public.salidas sx where sx.miembro_id = c.para and sx.estado in ('buscando', 'esperando_persona', 'por_devolver')) then
      raise exception '% está saliendo del san: espera a que se resuelva.', v_para_m.nombre;
    end if;
    -- quien organiza recibe el dinero (o también es una persona sin la app): queda confirmado en el acto
    v_estado := case when c.para = v_org or v_para_m.sin_app then 'confirmado' else 'enviado' end;
    select g.id into v_id from public.pagos g
     where g.fecha_id = p_fecha and g.de_miembro_id = p_miembro and g.para_miembro_id = c.para and g.tipo = 'cuota' and g.cubierta_id is null;
    if v_id is not null then
      update public.pagos set monto = v_parte::integer, estado = v_estado, enviado = now(), captura_path = coalesce(p_captura_path, captura_path),
             revisado_por = case when v_estado = 'confirmado' then auth.uid() end, revisado = case when v_estado = 'confirmado' then now() end,
             anotado_por = auth.uid()
       where id = v_id returning id into v_pago;
    else
      insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, captura_path, revisado_por, revisado, anotado_por)
      values (p_fecha, p_miembro, c.para, 'cuota', v_parte::integer, v_estado, p_captura_path,
              case when v_estado = 'confirmado' then auth.uid() end, case when v_estado = 'confirmado' then now() end, auth.uid())
      returning id into v_pago;
    end if;
    v_primero := coalesce(v_primero, v_pago);
    if v_estado = 'enviado' then
      perform public.aviso(v_para_m.persona_id, 'pago_enviado',
        format('%s anotó que %s te pagó RD$%s', (select nombre from public.miembros where id = v_org), m.nombre, v_parte::integer),
        jsonb_build_object('pago_id', v_pago, 'san_id', f.san_id));
    end if;
  end loop;
  if v_primero is null then raise exception 'No hay a quién pagarle esa cuota'; end if;
  return v_primero;
end;
$$;

-- Borradores: ligados al san cuando ya se creó
drop function public.mis_borradores();
create function public.mis_borradores()
returns table(id uuid, nombre text, tocado timestamptz, se_borra date, san_id uuid)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  return query
    select b.id, b.nombre, b.tocado, (b.tocado + interval '30 days')::date, b.san_id
      from public.borradores b
     where b.persona_id = auth.uid()
     order by b.tocado desc;
end;
$$;

create function public.vincular_borrador(p_borrador uuid, p_san uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.quien();
  if p_san is not null and not public.es_organizadora(p_san) then raise exception 'Ese san no es tuyo'; end if;
  update public.borradores set san_id = p_san where id = p_borrador and persona_id = auth.uid();
  if not found then raise exception 'Ese san sin terminar no es tuyo'; end if;
end;
$$;

revoke execute on function
  public.cobro_sin_app_trigger(), public.agregar_sin_app(uuid, text, text, numeric),
  public.invitar(uuid, text, text, numeric, boolean), public.llevar_sin_app(uuid, boolean), public.invitar_a_la_app(uuid),
  public.anotar_pago_por(uuid, uuid, text), public.mis_borradores(), public.vincular_borrador(uuid, uuid),
  public.invitaciones_del_san(uuid), public.ver_invitacion(text), public.aceptar_invitacion(text), public.rechazar_invitacion(text),
  public.unirse_con_clave(text, numeric), public.fijar_telefono_validado(uuid, text), public.poner_telefono(uuid, text),
  public.pedir_division(uuid, text, text, numeric), public.revisar_pago(uuid, public.estado_pago), public.armar_san(uuid, jsonb, jsonb),
  public.invitacion_codigo_trigger()
  from public, anon, authenticated;
grant execute on function
  public.invitar(uuid, text, text, numeric, boolean), public.llevar_sin_app(uuid, boolean), public.invitar_a_la_app(uuid),
  public.anotar_pago_por(uuid, uuid, text), public.mis_borradores(), public.vincular_borrador(uuid, uuid),
  public.invitaciones_del_san(uuid), public.aceptar_invitacion(text), public.rechazar_invitacion(text),
  public.unirse_con_clave(text, numeric), public.poner_telefono(uuid, text),
  public.pedir_division(uuid, text, text, numeric), public.revisar_pago(uuid, public.estado_pago), public.armar_san(uuid, jsonb, jsonb)
  to authenticated;
grant execute on function public.ver_invitacion(text) to anon, authenticated;

create function public.cambiar_entran_solos(p_san uuid, p_si boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare s public.sanes;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then raise exception 'Solo quien organiza cambia cómo se entra al san.'; end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: ya no se cambia cómo se entra.'; end if;
  if p_si is null then raise exception 'Falta decir si entran solos'; end if;
  update public.sanes set entran_solos = p_si where id = p_san;
end;
$$;
revoke execute on function public.cambiar_entran_solos(uuid, boolean) from public, anon, authenticated;
grant execute on function public.cambiar_entran_solos(uuid, boolean) to authenticated;
