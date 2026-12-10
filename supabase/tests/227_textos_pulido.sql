begin;
create extension if not exists pgtap with schema extensions;
select plan(5);

select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.prokind = 'f' and pg_get_functiondef(p.oid) like '%↔%'), 0, 'Ningún texto vigente usa «↔»');
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.prokind = 'f' and pg_get_functiondef(p.oid) like '%págale a %.'', v_nom, v_nom%'), 0, 'Ninguna frase de cuota cubierta termina en un nombre');
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.prokind = 'f' and pg_get_functiondef(p.oid) like '%Ya le recordaste hoy a %'), 0, 'El texto viejo de recordar ya no está');
select is((select count(*)::int from information_schema.routines r where r.specific_schema = 'public' and r.routine_name = 'ver_invitacion'), 1, 'ver_invitacion existe');
select is((select count(*)::int from pg_proc p, unnest(p.proargnames) a where p.proname = 'ver_invitacion' and a in ('orden', 'ganancia_pct')), 2, 'y devuelve orden y ganancia_pct');

select * from finish();
rollback;
