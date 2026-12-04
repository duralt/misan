-- MiSan · seguridad 2 (revisión de la fase A): capturas propias, sorteo con semilla secreta,
-- tope diario al buscar teléfonos, teléfonos normalizados igual en todas partes y vista sin anon.

-- 1. Una captura solo puede ser tuya y existir en el bucket.
create or replace function public.enviar_pago(p_fecha uuid, p_para_miembro uuid, p_monto integer,
                                   p_captura_path text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_yo uuid;
  v_san uuid;
  s public.sanes;
  m public.miembros;
  v_debe integer;
  v_ya integer;
  v_falta integer;
  v_pago uuid;
  v_estado public.estado_pago;
  v_para_persona uuid;
begin
  perform public.quien();
  v_yo := public.pagar_a(p_fecha, p_para_miembro);
  if p_captura_path is not null and (
    left(p_captura_path, length(auth.uid()::text) + 1) <> auth.uid()::text || '/'
    or not exists (select 1 from storage.objects o
                    where o.bucket_id = 'capturas' and o.name = p_captura_path)
  ) then
    raise exception 'Esa captura no es tuya';
  end if;
  select f.san_id into v_san from public.fechas f where f.id = p_fecha;
  select * into s from public.sanes where id = v_san;
  if s.estado <> 'activo' then raise exception 'El san todavía no está activo'; end if;
  select * into m from public.miembros where id = v_yo;
  if p_monto is null or p_monto <= 0 then raise exception 'El monto tiene que ser mayor que cero'; end if;
  -- Debe sus números por la cuota, menos lo que cobra en esa fecha (cobro por número = cupo × cuota / números por fecha).
  v_debe := greatest(
    s.cuota * m.numeros
      - coalesce((select sum(c.numeros) from public.cobros c
                   where c.fecha_id = p_fecha and c.miembro_id = v_yo), 0)
        * (s.cupo * s.cuota / s.numeros_por_fecha),
    0);
  v_ya := coalesce((
    select sum(p.monto) from public.pagos p
    where p.fecha_id = p_fecha and p.de_miembro_id = v_yo and p.tipo = 'cuota'
      and p.estado in ('pendiente', 'enviado', 'confirmado') and p.para_miembro_id <> p_para_miembro
  ), 0);
  v_falta := v_debe - v_ya;
  if v_falta <= 0 then raise exception 'Ya no te falta nada por pagar en esa fecha'; end if;
  if p_monto > v_falta then
    raise exception 'El monto pasa lo que te falta por pagar (RD$%)', v_falta;
  end if;
  select p.id, p.estado into v_pago, v_estado from public.pagos p
   where p.fecha_id = p_fecha and p.de_miembro_id = v_yo and p.para_miembro_id = p_para_miembro
     and p.tipo = 'cuota';
  if v_pago is not null then
    if v_estado = 'confirmado' then raise exception 'Ese pago ya está confirmado'; end if;
    update public.pagos
       set monto = p_monto, estado = 'enviado', enviado = now(),
           captura_path = coalesce(p_captura_path, captura_path),
           revisado_por = null, revisado = null
     where id = v_pago;
  else
    insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, captura_path)
    values (p_fecha, v_yo, p_para_miembro, 'cuota', p_monto, 'enviado', p_captura_path)
    returning id into v_pago;
  end if;
  select pe.persona_id into v_para_persona from public.miembros pe where pe.id = p_para_miembro;
  perform public.aviso(v_para_persona, 'pago_enviado',
    format('%s te envió RD$%s', m.nombre, p_monto),
    jsonb_build_object('pago_id', v_pago, 'san_id', v_san));
  return v_pago;
end;
$$;

-- 2. La organizadora también lee las capturas de los pagos de su san.
drop policy capturas_ver on storage.objects;
create policy capturas_ver on storage.objects for select to authenticated
  using (
    bucket_id = 'capturas' and (
      (storage.foldername(name))[1] = auth.uid()::text
      or exists (
        select 1 from public.pagos p
        join public.miembros m on m.id = p.para_miembro_id
        where p.captura_path = storage.objects.name and m.persona_id = auth.uid()
      )
      or exists (
        select 1 from public.pagos p
        join public.fechas f on f.id = p.fecha_id
        join public.sanes s on s.id = f.san_id
        where p.captura_path = storage.objects.name and s.organizadora_id = auth.uid()
      )
    )
  );

-- 3. Sorteo con semilla que nadie conoce de antemano; se guarda para poder comprobarlo después.
alter table public.sorteos add column semilla text not null default '';
alter table public.sorteos alter column semilla drop default;

create or replace function public.sortear(p_san uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  s public.sanes;
  v_miembros uuid[];
  v_n integer;
  v_fechas date[];
  v_fecha uuid;
  v_semilla text;
  v_res jsonb := '[]'::jsonb;
  i integer;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo la organizadora puede sortear';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede sortear'; end if;
  if s.modalidad <> 'igual' or s.orden <> 'sorteo_app' or s.numeros_por_fecha <> 1 then
    raise exception 'Este san no se sortea en la app';
  end if;
  if exists (select 1 from public.sorteos o where o.san_id = p_san)
     or exists (select 1 from public.fechas f where f.san_id = p_san) then
    raise exception 'Este san ya se sorteó';
  end if;
  v_semilla := encode(extensions.gen_random_bytes(16), 'hex');
  select array_agg(m.id order by encode(extensions.digest(v_semilla || ':' || m.id::text, 'sha256'), 'hex'))
    into v_miembros
    from public.miembros m where m.san_id = p_san and m.estado = 'activo';
  v_n := coalesce(cardinality(v_miembros), 0);
  if v_n <> s.cupo then
    raise exception 'Faltan miembros: hay % y el cupo es %', v_n, s.cupo;
  end if;
  if exists (select 1 from public.miembros m where m.san_id = p_san and m.estado = 'activo' and m.numeros <> 1) then
    raise exception 'En este san cada quien lleva un solo número';
  end if;
  v_fechas := public.calcular_fechas(s.primer_pago, s.frecuencia, s.dias, s.cupo);
  for i in 1 .. v_n loop
    insert into public.fechas (san_id, n, fecha) values (p_san, i, v_fechas[i]) returning id into v_fecha;
    insert into public.cobros (fecha_id, miembro_id, numeros, via)
    values (v_fecha, v_miembros[i], 1, s.pago_via);
    v_res := v_res || jsonb_build_object(
      'n', i,
      'miembro', v_miembros[i],
      'fecha', v_fechas[i],
      'hash', encode(extensions.digest(v_semilla || ':' || v_miembros[i]::text, 'sha256'), 'hex'));
  end loop;
  insert into public.sorteos (san_id, clave, semilla, hecho_por, resultado)
  values (p_san, s.clave, v_semilla, auth.uid(), v_res);
  return v_res;
end;
$$;

create or replace function public.rifar_entrega(p_fecha uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  f public.fechas;
  s public.sanes;
  v_gana uuid;
  v_res jsonb;
  v_id uuid;
  v_semilla text;
begin
  perform public.quien();
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  select * into s from public.sanes where id = f.san_id for update;
  if not public.es_organizadora(s.id) then raise exception 'Solo la organizadora puede rifar'; end if;
  if s.orden <> 'rifa_cada_entrega' then raise exception 'Este san no se rifa en cada entrega'; end if;
  if s.estado not in ('formando', 'activo') then raise exception 'El san ya terminó'; end if;
  if exists (select 1 from public.cobros c where c.fecha_id = p_fecha) then
    raise exception 'Esta entrega ya se rifó';
  end if;
  v_semilla := encode(extensions.gen_random_bytes(16), 'hex');
  select jsonb_agg(jsonb_build_object('miembro', x.id, 'hash', x.h) order by x.h),
         (array_agg(x.id order by x.h))[1]
    into v_res, v_gana
  from (
    select m.id,
           encode(extensions.digest(v_semilla || ':' || f.n::text || ':' || m.id::text, 'sha256'), 'hex') as h
    from public.miembros m
    where m.san_id = s.id and m.estado = 'activo'
      and not exists (
        select 1 from public.cobros c join public.fechas ff on ff.id = c.fecha_id
        where ff.san_id = s.id and c.miembro_id = m.id
      )
  ) x;
  if v_gana is null then raise exception 'Ya todos recibieron'; end if;
  insert into public.cobros (fecha_id, miembro_id, numeros, via)
  values (p_fecha, v_gana, s.numeros_por_fecha, s.pago_via);
  insert into public.sorteos (san_id, fecha_id, clave, semilla, hecho_por, resultado)
  values (s.id, p_fecha, s.clave || ':' || f.n::text, v_semilla, auth.uid(), v_res)
  returning id into v_id;
  return v_id;
end;
$$;

-- 4. Tope diario al buscar teléfonos (contra el sondeo de la agenda de otras personas).
create table public.consultas_telefono (
  persona_id uuid not null references public.personas (id) on delete cascade,
  dia date not null default current_date,
  cantidad integer not null default 0,
  primary key (persona_id, dia)
);
alter table public.consultas_telefono enable row level security;
revoke all on public.consultas_telefono from anon, authenticated;

create or replace function public.buscar_por_telefono(p_telefonos text[]) returns setof text
language plpgsql security definer set search_path = '' as $$
declare
  v_n integer := coalesce(cardinality(p_telefonos), 0);
  v_hoy integer;
begin
  perform public.quien();
  if v_n > 500 then
    raise exception 'Máximo 500 teléfonos por vez';
  end if;
  select c.cantidad into v_hoy from public.consultas_telefono c
   where c.persona_id = auth.uid() and c.dia = current_date;
  if coalesce(v_hoy, 0) + v_n > 1000 then
    raise exception 'Ya buscaste muchos números hoy; prueba mañana';
  end if;
  insert into public.consultas_telefono as c (persona_id, dia, cantidad)
  values (auth.uid(), current_date, v_n)
  on conflict (persona_id, dia) do update set cantidad = c.cantidad + excluded.cantidad;
  return query
    select pp.telefono from public.personas_privado pp
    join public.personas pe on pe.id = pp.persona_id
    where pe.encontrable and pp.telefono = any (p_telefonos);
end;
$$;

-- 5. El teléfono de una cuenta nueva se normaliza igual que al invitar.
create or replace function public.nueva_persona()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_tel text;
begin
  v_tel := public.normalizar_telefono(new.phone);
  insert into public.personas (id, nombre, apellido)
  values (
    new.id,
    left(coalesce(new.raw_user_meta_data ->> 'nombre', ''), 60),
    left(coalesce(new.raw_user_meta_data ->> 'apellido', ''), 60)
  );
  insert into public.personas_privado (persona_id, telefono, correo)
  values (new.id, v_tel, new.email);
  insert into public.ajustes_avisos (persona_id) values (new.id);
  -- Las invitaciones hechas a ese teléfono pasan a ser de esta persona.
  if v_tel is not null then
    update public.miembros m
       set persona_id = new.id
      from public.miembros_contacto c
     where c.miembro_id = m.id and m.persona_id is null and c.telefono = v_tel
       and not exists (select 1 from public.miembros o
                       where o.san_id = m.san_id and o.persona_id = new.id);
  end if;
  return new;
end;
$$;

-- 6. La vista no es para quien no entró.
revoke all on public.estado_cuotas from anon, public;
