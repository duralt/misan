-- MiSan · seguridad: funciones de ayuda, RLS en todas las tablas y el trigger de auth.users.

-- ---------- ayudas ----------
create function public.es_organizadora(p_san uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.sanes s
    where s.id = p_san and s.organizadora_id = auth.uid()
  );
$$;

create function public.es_miembro(p_san uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.es_organizadora(p_san) or exists (
    select 1 from public.miembros m
    where m.san_id = p_san and m.persona_id = auth.uid() and m.estado = 'activo'
  );
$$;

create function public.mi_miembro(p_san uuid)
returns uuid language sql stable security definer set search_path = '' as $$
  select m.id from public.miembros m
  where m.san_id = p_san and m.persona_id = auth.uid()
  limit 1;
$$;

create function public.comparte_san(p_persona uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1
    from public.miembros a
    join public.miembros b on b.san_id = a.san_id
    where a.persona_id = auth.uid() and a.estado = 'activo'
      and b.persona_id = p_persona and b.estado = 'activo'
  );
$$;

-- ---------- RLS ----------
do $$
declare r record;
begin
  for r in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table public.%I enable row level security', r.tablename);
  end loop;
end $$;

-- Nada para anon ni, por defecto, para authenticated: solo lo que se concede abajo.
revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon;
grant execute on function public.es_organizadora(uuid), public.es_miembro(uuid),
  public.mi_miembro(uuid), public.comparte_san(uuid) to authenticated;

-- personas
grant select on public.personas to authenticated;
grant update (nombre, apellido, foto_path, encontrable) on public.personas to authenticated;
create policy personas_ver on public.personas for select to authenticated
  using (id = auth.uid() or public.comparte_san(id));
create policy personas_editar on public.personas for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- personas_privado
grant select on public.personas_privado to authenticated;
grant update (correo) on public.personas_privado to authenticated;
create policy privado_ver on public.personas_privado for select to authenticated
  using (persona_id = auth.uid());
create policy privado_editar on public.personas_privado for update to authenticated
  using (persona_id = auth.uid()) with check (persona_id = auth.uid());

-- cuentas_cobro
grant select, insert, update on public.cuentas_cobro to authenticated;
create policy cuenta_ver on public.cuentas_cobro for select to authenticated
  using (persona_id = auth.uid());
create policy cuenta_crear on public.cuentas_cobro for insert to authenticated
  with check (persona_id = auth.uid());
create policy cuenta_editar on public.cuentas_cobro for update to authenticated
  using (persona_id = auth.uid()) with check (persona_id = auth.uid());

-- sanes
grant select on public.sanes to authenticated;
create policy sanes_ver on public.sanes for select to authenticated
  using (public.es_miembro(id));

-- miembros (también ves tu propia fila, para tus invitaciones pendientes)
grant select on public.miembros to authenticated;
create policy miembros_ver on public.miembros for select to authenticated
  using (public.es_miembro(san_id) or persona_id = auth.uid());

-- miembros_contacto
grant select on public.miembros_contacto to authenticated;
create policy contacto_ver on public.miembros_contacto for select to authenticated
  using (exists (
    select 1 from public.miembros m
    where m.id = miembro_id
      and (public.es_organizadora(m.san_id) or m.persona_id = auth.uid())
  ));

-- fechas, cobros, pagos, sorteos, cambios_turno
grant select on public.fechas, public.cobros, public.pagos, public.sorteos,
  public.cambios_turno to authenticated;
create policy fechas_ver on public.fechas for select to authenticated
  using (public.es_miembro(san_id));
create policy cobros_ver on public.cobros for select to authenticated
  using (exists (select 1 from public.fechas f where f.id = fecha_id and public.es_miembro(f.san_id)));
create policy pagos_ver on public.pagos for select to authenticated
  using (exists (select 1 from public.fechas f where f.id = fecha_id and public.es_miembro(f.san_id)));
create policy sorteos_ver on public.sorteos for select to authenticated
  using (public.es_miembro(san_id));
create policy cambios_ver on public.cambios_turno for select to authenticated
  using (public.es_miembro(san_id));

-- planes_plus, ajustes_recordatorios, renovaciones: solo la organizadora
grant select on public.planes_plus, public.ajustes_recordatorios, public.renovaciones to authenticated;
create policy plus_ver on public.planes_plus for select to authenticated
  using (public.es_organizadora(san_id));
create policy recordatorios_ver on public.ajustes_recordatorios for select to authenticated
  using (public.es_organizadora(san_id));
create policy renovaciones_ver on public.renovaciones for select to authenticated
  using (public.es_organizadora(san_id));

-- respuestas_renovacion: la organizadora del san o la tuya
grant select on public.respuestas_renovacion to authenticated;
create policy respuestas_ver on public.respuestas_renovacion for select to authenticated
  using (
    exists (select 1 from public.renovaciones r
            where r.id = renovacion_id and public.es_organizadora(r.san_id))
    or exists (select 1 from public.miembros m
               where m.id = miembro_id and m.persona_id = auth.uid())
  );

-- ajustes_avisos y notificaciones: las tuyas
grant select on public.ajustes_avisos, public.notificaciones to authenticated;
create policy avisos_ver on public.ajustes_avisos for select to authenticated
  using (persona_id = auth.uid());
create policy notificaciones_ver on public.notificaciones for select to authenticated
  using (persona_id = auth.uid());

-- plantillas y plantilla_miembros: todo lo tuyo, directo
grant select, insert, update, delete on public.plantillas, public.plantilla_miembros to authenticated;
create policy plantillas_todo on public.plantillas for all to authenticated
  using (organizadora_id = auth.uid()) with check (organizadora_id = auth.uid());
create policy plantilla_miembros_todo on public.plantilla_miembros for all to authenticated
  using (exists (select 1 from public.plantillas p
                 where p.id = plantilla_id and p.organizadora_id = auth.uid()))
  with check (exists (select 1 from public.plantillas p
                      where p.id = plantilla_id and p.organizadora_id = auth.uid()));

-- mensajes: nadie (solo el servidor, con la llave de servicio)

-- ---------- al crearse una cuenta ----------
create function public.nueva_persona()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_tel text;
begin
  v_tel := case
    when coalesce(new.phone, '') = '' then null
    when left(new.phone, 1) = '+' then new.phone
    else '+' || new.phone
  end;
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

create trigger nueva_persona after insert on auth.users
  for each row execute function public.nueva_persona();
