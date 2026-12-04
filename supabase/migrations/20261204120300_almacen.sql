-- MiSan · almacén de archivos: capturas de pago y fotos de perfil.
-- Los dos buckets son privados, de hasta 300 KB y solo jpeg (la app comprime antes de subir).

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('capturas', 'capturas', false, 307200, array['image/jpeg']),
       ('fotos', 'fotos', false, 307200, array['image/jpeg'])
on conflict (id) do update
  set public = false, file_size_limit = 307200, allowed_mime_types = array['image/jpeg'];

-- capturas/<persona>/<archivo>.jpg: la sube quien paga; la ve quien paga y quien recibe.
create policy capturas_subir on storage.objects for insert to authenticated
  with check (bucket_id = 'capturas' and (storage.foldername(name))[1] = auth.uid()::text);

create policy capturas_ver on storage.objects for select to authenticated
  using (
    bucket_id = 'capturas' and (
      (storage.foldername(name))[1] = auth.uid()::text
      or exists (
        select 1 from public.pagos p
        join public.miembros m on m.id = p.para_miembro_id
        where p.captura_path = storage.objects.name and m.persona_id = auth.uid()
      )
    )
  );

-- fotos/<persona>/<archivo>.jpg: la cambia su dueña; la ven quienes comparten un san con ella.
create policy fotos_subir on storage.objects for insert to authenticated
  with check (bucket_id = 'fotos' and (storage.foldername(name))[1] = auth.uid()::text);

create policy fotos_cambiar on storage.objects for update to authenticated
  using (bucket_id = 'fotos' and (storage.foldername(name))[1] = auth.uid()::text);

create policy fotos_borrar on storage.objects for delete to authenticated
  using (bucket_id = 'fotos' and (storage.foldername(name))[1] = auth.uid()::text);

create policy fotos_ver on storage.objects for select to authenticated
  using (
    bucket_id = 'fotos' and (
      (storage.foldername(name))[1] = auth.uid()::text
      or ((storage.foldername(name))[1] ~ '^[0-9a-f-]{36}$'
          and public.comparte_san(((storage.foldername(name))[1])::uuid))
    )
  );
