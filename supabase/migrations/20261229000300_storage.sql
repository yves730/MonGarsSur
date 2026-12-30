begin;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('artisan-documents','artisan-documents',false,5242880,array['image/jpeg','image/png','image/webp']),
  ('request-photos','request-photos',false,1048576,array['image/jpeg','image/png','image/webp']),
  ('report-attachments','report-attachments',false,5242880,array['image/jpeg','image/png','image/webp']),
  ('pending-media','pending-media',false,5242880,array['image/jpeg','image/png','image/webp']),
  ('approved-media','approved-media',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = excluded.public,
  file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

-- No browser upload, listing, or private read policies. Public bucket delivery is
-- intentionally world-readable via Storage's public object URL, not SQL SELECT.
revoke all on storage.objects, storage.buckets from public, anon, authenticated;
grant select, insert, update, delete on storage.objects, storage.buckets to service_role;

commit;
