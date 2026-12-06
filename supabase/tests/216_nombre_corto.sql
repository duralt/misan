begin;
create extension if not exists pgtap with schema extensions;
select plan(12);
select is(public.nombre_corto('Doña Tita'), 'Doña Tita', 'Doña Tita');
select is(public.nombre_corto('Doña Tita Pérez'), 'Doña Tita P.', 'Doña Tita Pérez');
select is(public.nombre_corto('Tía Prueba'), 'Tía Prueba', 'Tía Prueba');
select is(public.nombre_corto('Dr. Juan Mota'), 'Dr. Juan M.', 'Dr. con punto');
select is(public.nombre_corto('DON pedro lopez'), 'DON pedro L.', 'sin importar mayúsculas')
  ;
select is(public.nombre_corto('tio Beto'), 'tio Beto', 'sin tilde');
select is(public.nombre_corto('Alex Duran Alberto'), 'Alex D.', 'nombre normal');
select is(public.nombre_corto('Ana Rodríguez'), 'Ana R.', 'nombre y apellido');
select is(public.nombre_corto('Beto'), 'Beto', 'una palabra');
select is(public.nombre_corto('Doña'), 'Doña', 'solo el tratamiento');
select is(public.nombre_corto(null), 'Alguien', 'nulo');
select is(public.nombre_corto('Donato Pérez'), 'Donato P.', 'Donato no es tratamiento');
select * from finish();
rollback;
