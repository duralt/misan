-- MiSan · esquema. Montos en pesos dominicanos enteros; fechas `date`; momentos `timestamptz`.
create extension if not exists pgcrypto with schema extensions;

-- ---------- tipos ----------
create type public.modalidad_san as enum ('igual', 'por_numeros');
create type public.frecuencia_san as enum ('semanal', 'quincenal', 'mensual');
create type public.orden_san as enum ('sorteo_app', 'a_mano', 'rifa_cada_entrega');
create type public.via_pago as enum ('directo', 'organizadora');
create type public.estado_san as enum ('formando', 'activo', 'terminado', 'cancelado');
create type public.rol_miembro as enum ('organizadora', 'miembro');
create type public.estado_miembro as enum ('invitado', 'activo', 'rechazo', 'salio');
create type public.estado_pago as enum ('pendiente', 'enviado', 'confirmado', 'rechazado', 'no_llego');
create type public.tipo_pago as enum ('cuota', 'traspaso');
create type public.canal as enum ('notificacion', 'correo', 'whatsapp', 'sms');
create type public.estado_mensaje as enum ('pendiente', 'enviado', 'fallo', 'omitido');
create type public.respuesta_renovacion as enum ('si', 'si_otra', 'no');

-- ---------- personas ----------
create table public.personas (
  id uuid primary key references auth.users (id) on delete cascade,
  nombre text not null default '' check (char_length(nombre) <= 60),
  apellido text not null default '' check (char_length(apellido) <= 60),
  foto_path text,
  encontrable boolean not null default true,
  creada timestamptz not null default now()
);

create table public.personas_privado (
  persona_id uuid primary key references public.personas (id) on delete cascade,
  telefono text unique,
  correo text
);

create table public.cuentas_cobro (
  persona_id uuid primary key references public.personas (id) on delete cascade,
  banco text not null,
  tipo text not null check (tipo in ('ahorro', 'corriente')),
  numero text not null,
  titular text not null,
  documento text,
  actualizada timestamptz not null default now()
);

-- ---------- sanes ----------
create table public.sanes (
  id uuid primary key default gen_random_uuid(),
  nombre text not null check (char_length(nombre) between 1 and 60),
  modalidad public.modalidad_san not null,
  frecuencia public.frecuencia_san not null,
  dias smallint[] not null check (cardinality(dias) >= 1),
  cuota integer not null check (cuota > 0),
  cupo integer not null check (cupo between 2 and 1000),
  numeros_por_fecha integer not null default 1 check (numeros_por_fecha > 0),
  tope_por_persona integer check (tope_por_persona is null or tope_por_persona > 0),
  ganancia integer not null default 0,
  pago_via public.via_pago not null default 'directo',
  gracia_dias smallint not null default 1,
  orden public.orden_san not null default 'sorteo_app',
  primer_pago date not null,
  estado public.estado_san not null default 'formando',
  clave text not null unique check (clave ~ '^[A-Z0-9]{4}-[A-Z0-9]{4}$'),
  organizadora_id uuid not null references public.personas (id),
  plantilla_id uuid,
  creado timestamptz not null default now(),
  check (cupo % numeros_por_fecha = 0)
);
create index sanes_organizadora_idx on public.sanes (organizadora_id);

create table public.miembros (
  id uuid primary key default gen_random_uuid(),
  san_id uuid not null references public.sanes (id) on delete cascade,
  persona_id uuid references public.personas (id),
  nombre text not null,
  numeros integer not null default 1 check (numeros > 0),
  rol public.rol_miembro not null default 'miembro',
  estado public.estado_miembro not null default 'invitado',
  unido timestamptz,
  unique (san_id, persona_id)
);
create index miembros_san_idx on public.miembros (san_id);
create index miembros_persona_idx on public.miembros (persona_id);

create table public.miembros_contacto (
  miembro_id uuid primary key references public.miembros (id) on delete cascade,
  telefono text not null,
  acepta_mensajes boolean not null default false
);
create index miembros_contacto_telefono_idx on public.miembros_contacto (telefono);

create table public.fechas (
  id uuid primary key default gen_random_uuid(),
  san_id uuid not null references public.sanes (id) on delete cascade,
  n smallint not null,
  fecha date not null,
  entregada boolean not null default false,
  unique (san_id, n)
);
create index fechas_san_idx on public.fechas (san_id);

create table public.cobros (
  id uuid primary key default gen_random_uuid(),
  fecha_id uuid not null references public.fechas (id) on delete cascade,
  miembro_id uuid not null references public.miembros (id),
  numeros integer not null check (numeros > 0),
  via public.via_pago not null,
  unique (fecha_id, miembro_id)
);
create index cobros_fecha_idx on public.cobros (fecha_id);
create index cobros_miembro_idx on public.cobros (miembro_id);

create table public.pagos (
  id uuid primary key default gen_random_uuid(),
  fecha_id uuid not null references public.fechas (id),
  de_miembro_id uuid not null references public.miembros (id),
  para_miembro_id uuid not null references public.miembros (id),
  tipo public.tipo_pago not null default 'cuota',
  monto integer not null check (monto > 0),
  estado public.estado_pago not null default 'enviado',
  captura_path text,
  enviado timestamptz default now(),
  revisado_por uuid references public.personas (id),
  revisado timestamptz,
  nota text,
  check (de_miembro_id <> para_miembro_id)
);
create index pagos_fecha_idx on public.pagos (fecha_id);
create index pagos_de_idx on public.pagos (de_miembro_id);
create index pagos_para_idx on public.pagos (para_miembro_id);
create index pagos_revisado_por_idx on public.pagos (revisado_por);

create table public.sorteos (
  id uuid primary key default gen_random_uuid(),
  san_id uuid not null references public.sanes (id) on delete cascade,
  fecha_id uuid references public.fechas (id) on delete cascade,
  clave text not null,
  hecho_por uuid references public.personas (id),
  hecho timestamptz not null default now(),
  resultado jsonb not null
);
create index sorteos_san_idx on public.sorteos (san_id);
create index sorteos_fecha_idx on public.sorteos (fecha_id);
create index sorteos_hecho_por_idx on public.sorteos (hecho_por);

create table public.cambios_turno (
  id uuid primary key default gen_random_uuid(),
  san_id uuid not null references public.sanes (id) on delete cascade,
  de_miembro_id uuid not null references public.miembros (id),
  con_miembro_id uuid not null references public.miembros (id),
  fecha_de_id uuid not null references public.fechas (id),
  fecha_con_id uuid not null references public.fechas (id),
  estado text not null default 'pedido' check (estado in ('pedido', 'aceptado', 'rechazado')),
  creado timestamptz not null default now(),
  resuelto_por uuid references public.personas (id)
);
create index cambios_turno_san_idx on public.cambios_turno (san_id);
create index cambios_turno_de_idx on public.cambios_turno (de_miembro_id);
create index cambios_turno_con_idx on public.cambios_turno (con_miembro_id);
create index cambios_turno_fecha_de_idx on public.cambios_turno (fecha_de_id);
create index cambios_turno_fecha_con_idx on public.cambios_turno (fecha_con_id);
create index cambios_turno_resuelto_idx on public.cambios_turno (resuelto_por);

create table public.planes_plus (
  san_id uuid primary key references public.sanes (id) on delete cascade,
  activo boolean not null default true,
  desde date not null default current_date,
  hasta date,
  proveedor text,
  referencia text
);

create table public.ajustes_avisos (
  persona_id uuid primary key references public.personas (id) on delete cascade,
  canales public.canal[] not null default '{notificacion}',
  confirman_pago boolean not null default true,
  te_envian_cuota boolean not null default true,
  alguien_se_atrasa boolean not null default true,
  dia_antes boolean not null default true
);

create table public.ajustes_recordatorios (
  san_id uuid primary key references public.sanes (id) on delete cascade,
  canales public.canal[] not null default '{notificacion}',
  dos_dias_antes boolean not null default false,
  dia_del_pago boolean not null default false,
  grupo_cuando_paga boolean not null default false,
  a_quien_recibe boolean not null default false,
  atrasado_dia_siguiente boolean not null default false
);

create table public.notificaciones (
  id uuid primary key default gen_random_uuid(),
  persona_id uuid not null references public.personas (id) on delete cascade,
  tipo text not null,
  texto text not null,
  datos jsonb not null default '{}',
  leida boolean not null default false,
  creada timestamptz not null default now()
);
create index notificaciones_persona_idx on public.notificaciones (persona_id, creada desc);

create table public.mensajes (
  id bigint generated always as identity primary key,
  persona_id uuid references public.personas (id) on delete set null,
  destino text not null,
  canal public.canal not null,
  plantilla text not null,
  datos jsonb,
  san_id uuid references public.sanes (id) on delete set null,
  estado public.estado_mensaje not null default 'pendiente',
  intentos smallint not null default 0,
  error text,
  creado timestamptz not null default now(),
  enviado timestamptz
);
create index mensajes_persona_idx on public.mensajes (persona_id);
create index mensajes_san_idx on public.mensajes (san_id);

create table public.plantillas (
  id uuid primary key default gen_random_uuid(),
  organizadora_id uuid not null references public.personas (id) on delete cascade,
  nombre text not null,
  modalidad public.modalidad_san not null,
  frecuencia public.frecuencia_san not null,
  dias smallint[] not null,
  cuota integer not null check (cuota > 0),
  cupo integer not null check (cupo > 0),
  numeros_por_fecha integer not null default 1,
  tope_por_persona integer,
  pago_via public.via_pago not null default 'directo',
  creada timestamptz not null default now()
);
create index plantillas_organizadora_idx on public.plantillas (organizadora_id);

create table public.plantilla_miembros (
  id uuid primary key default gen_random_uuid(),
  plantilla_id uuid not null references public.plantillas (id) on delete cascade,
  nombre text not null,
  telefono text,
  numeros integer not null default 1
);
create index plantilla_miembros_plantilla_idx on public.plantilla_miembros (plantilla_id);

create table public.renovaciones (
  id uuid primary key default gen_random_uuid(),
  san_id uuid not null unique references public.sanes (id) on delete cascade,
  preguntar_el date not null,
  canales public.canal[] not null default '{notificacion}',
  estado text not null default 'programada' check (estado in ('programada', 'enviada'))
);

create table public.respuestas_renovacion (
  id uuid primary key default gen_random_uuid(),
  renovacion_id uuid not null references public.renovaciones (id) on delete cascade,
  miembro_id uuid not null references public.miembros (id),
  respuesta public.respuesta_renovacion not null,
  numeros integer,
  respondida timestamptz not null default now(),
  unique (renovacion_id, miembro_id)
);
create index respuestas_renovacion_miembro_idx on public.respuestas_renovacion (miembro_id);
