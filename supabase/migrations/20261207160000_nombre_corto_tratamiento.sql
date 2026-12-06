-- DB24: nombre_corto respeta tratamientos y parentescos («Doña Tita» → «Doña Tita», «Doña Tita Pérez» → «Doña Tita P.»).
create or replace function public.nombre_corto(p_nombre text) returns text language sql immutable set search_path = '' as $$
  select case
    when coalesce(w[1], '') = '' then 'Alguien'
    when w[2] is null then w[1]
    when translate(lower(rtrim(w[1], '.')), 'áéíóúüñ', 'aeiouun') = any (array['don', 'dona', 'sr', 'sra', 'srta', 'senor', 'senora', 'dr', 'dra', 'lic',
           'ing', 'prof', 'tio', 'tia', 'abuela', 'abuelo', 'mama', 'papa', 'primo', 'prima', 'compadre', 'comadre'])
      then w[1] || ' ' || w[2] || case when w[3] is null then '' else ' ' || upper(left(w[3], 1)) || '.' end
    else w[1] || ' ' || upper(left(w[2], 1)) || '.' end
    from (select regexp_split_to_array(btrim(coalesce(p_nombre, '')), '\s+') as w) x;
$$;
