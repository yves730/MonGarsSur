begin;

create schema if not exists extensions;
create extension if not exists btree_gist with schema extensions;
set local search_path = public, extensions;

-- The HTTP API, not the browser's Supabase session, is the trust boundary.
revoke create on schema public from public, anon, authenticated;
grant usage on schema public to service_role;
alter default privileges in schema public revoke all on tables from public, anon, authenticated;
alter default privileges in schema public revoke all on sequences from public, anon, authenticated;
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;

create table public.cities (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 1 and 100),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  is_listed boolean not null default false,
  accepts_requests boolean not null default false,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.neighborhoods (
  id uuid primary key default gen_random_uuid(),
  city_id uuid not null references public.cities(id) on delete restrict,
  name text not null check (char_length(btrim(name)) between 1 and 100),
  slug text not null check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  is_active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (city_id, slug)
);

create table public.categories (
  id uuid primary key default gen_random_uuid(),
  label text not null check (char_length(btrim(label)) between 1 and 100),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  icon text check (icon is null or icon ~ '^[a-z0-9-]{1,50}$'),
  is_active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.subscription_plans (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  label text not null,
  amount_fcfa integer not null check (amount_fcfa > 0),
  duration_days integer not null check (duration_days > 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.service_settings (
  id uuid primary key default gen_random_uuid(),
  singleton boolean not null default true unique check (singleton),
  timezone text not null default 'Africa/Douala' check (timezone = 'Africa/Douala'),
  weekly_hours jsonb not null default '{}'::jsonb check (jsonb_typeof(weekly_hours) = 'object'),
  exceptional_closures jsonb not null default '[]'::jsonb check (jsonb_typeof(exceptional_closures) = 'array'),
  contact_whatsapp text check (contact_whatsapp ~ '^\+[1-9][0-9]{7,14}$'),
  contact_email text check (char_length(contact_email) <= 254),
  first_response_minutes integer not null default 120 check (first_response_minutes > 0),
  report_response_business_days integer not null default 1 check (report_response_business_days > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.artisans (
  id uuid primary key default gen_random_uuid(),
  public_reference text not null unique default ('ART-' || replace(gen_random_uuid()::text, '-', '')),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  public_name text not null check (char_length(btrim(public_name)) between 2 and 100),
  whatsapp_phone text not null check (whatsapp_phone ~ '^\+[1-9][0-9]{7,14}$'),
  bio text not null default '' check (char_length(bio) <= 2000),
  experience_years integer not null default 0 check (experience_years between 0 and 100),
  indicative_pricing text check (char_length(indicative_pricing) <= 1000),
  primary_category_id uuid not null references public.categories(id) on delete restrict,
  primary_neighborhood_id uuid not null references public.neighborhoods(id) on delete restrict,
  status text not null default 'PENDING' check (status in ('PENDING','NEEDS_INFORMATION','APPROVED','REJECTED','SUSPENDED','ARCHIVED')),
  is_active boolean not null default false,
  status_reason text check (char_length(status_reason) <= 2000),
  status_changed_by uuid references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.artisan_categories (
  artisan_id uuid not null references public.artisans(id) on delete restrict,
  category_id uuid not null references public.categories(id) on delete restrict,
  is_approved boolean not null default false,
  approved_by uuid references auth.users(id) on delete restrict,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (artisan_id, category_id),
  check (not is_approved or (approved_by is not null and approved_at is not null))
);

create table public.artisan_neighborhoods (
  artisan_id uuid not null references public.artisans(id) on delete restrict,
  neighborhood_id uuid not null references public.neighborhoods(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (artisan_id, neighborhood_id)
);

create table public.artisan_verifications (
  id uuid primary key default gen_random_uuid(),
  artisan_id uuid not null references public.artisans(id) on delete restrict,
  type text not null check (type in ('IDENTITY','PROFESSIONAL_DOCUMENT')),
  status text not null default 'PENDING' check (status in ('PENDING','APPROVED','REJECTED','REVOKED')),
  legal_name text check (char_length(btrim(legal_name)) between 2 and 150),
  confirmed_phone text check (confirmed_phone ~ '^\+[1-9][0-9]{7,14}$'),
  phone_confirmed_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  reason text check (char_length(reason) <= 2000),
  superseded_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, artisan_id),
  check (status = 'PENDING' or (reviewed_by is not null and reviewed_at is not null)),
  check (status <> 'APPROVED' or type <> 'IDENTITY' or
    (legal_name is not null and confirmed_phone is not null and phone_confirmed_at is not null)),
  check (status not in ('REJECTED','REVOKED') or nullif(btrim(reason), '') is not null)
);
create unique index artisan_verifications_current on public.artisan_verifications(artisan_id, type)
  where superseded_at is null;

create table public.artisan_documents (
  id uuid primary key default gen_random_uuid(),
  artisan_id uuid not null references public.artisans(id) on delete restrict,
  verification_id uuid not null,
  type text not null check (type in ('CNI_FRONT','CNI_BACK','SELFIE','PROFESSIONAL_DOCUMENT')),
  bucket text not null default 'artisan-documents' check (bucket = 'artisan-documents'),
  object_path text not null check (object_path <> '' and object_path !~ '(^/|\.\.|://)'),
  mime_type text not null check (mime_type in ('image/jpeg','image/png','image/webp')),
  size_bytes bigint not null check (size_bytes between 1 and 5242880),
  delete_after timestamptz,
  deleted_at timestamptz,
  deletion_status text not null default 'PENDING' check (deletion_status in ('PENDING','SCHEDULED','DELETED','FAILED','HELD')),
  deletion_attempts integer not null default 0 check (deletion_attempts >= 0),
  deletion_error text check (char_length(deletion_error) <= 500),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (verification_id, artisan_id) references public.artisan_verifications(id, artisan_id) on delete restrict,
  unique (bucket, object_path),
  check ((deletion_status = 'DELETED') = (deleted_at is not null))
);

create table public.artisan_media (
  id uuid primary key default gen_random_uuid(),
  artisan_id uuid not null references public.artisans(id) on delete restrict,
  type text not null check (type in ('PROFILE','WORK')),
  bucket text not null default 'pending-media',
  object_path text not null check (object_path <> '' and object_path !~ '(^/|\.\.|://)'),
  mime_type text not null check (mime_type in ('image/jpeg','image/png','image/webp')),
  size_bytes bigint not null check (size_bytes between 1 and 5242880),
  sort_order integer not null default 0,
  status text not null default 'PENDING' check (status in ('PENDING','PUBLISHED','REJECTED')),
  published_at timestamptz,
  moderated_by uuid references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (bucket, object_path),
  check ((status = 'PUBLISHED' and bucket = 'approved-media' and published_at is not null and moderated_by is not null)
    or (status <> 'PUBLISHED' and bucket = 'pending-media' and published_at is null))
);
create unique index artisan_media_profile on public.artisan_media(artisan_id) where type = 'PROFILE' and status = 'PUBLISHED';

create table public.requests (
  id uuid primary key default gen_random_uuid(),
  public_reference text not null unique default ('MGS-' || replace(gen_random_uuid()::text, '-', '')),
  client_name text not null check (char_length(btrim(client_name)) between 2 and 100),
  client_whatsapp text not null check (client_whatsapp ~ '^\+[1-9][0-9]{7,14}$'),
  category_id uuid not null references public.categories(id) on delete restrict,
  neighborhood_id uuid not null references public.neighborhoods(id) on delete restrict,
  description text not null check (char_length(btrim(description)) between 10 and 2000),
  photo_bucket text check (photo_bucket = 'request-photos'),
  photo_object_path text check (photo_object_path <> '' and photo_object_path !~ '(^/|\.\.|://)'),
  photo_delete_after timestamptz,
  photo_deleted_at timestamptz,
  status text not null default 'NEW' check (status in ('NEW','CONTACTING','ASSIGNED','COMPLETED','CANCELLED','UNFULFILLED')),
  assigned_artisan_id uuid references public.artisans(id) on delete restrict,
  source text not null default 'FORM' check (source in ('FORM','DIRECT_CONTACT')),
  assigned_at timestamptz,
  completed_at timestamptz,
  client_confirmed_at timestamptz,
  confirmation_method text check (confirmation_method in ('WHATSAPP','PHONE','IN_PERSON')),
  closure_reason text check (char_length(closure_reason) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, assigned_artisan_id),
  check ((photo_bucket is null) = (photo_object_path is null)),
  check (status not in ('ASSIGNED','COMPLETED') or (assigned_artisan_id is not null and assigned_at is not null)),
  check (status <> 'COMPLETED' or completed_at is not null),
  check (client_confirmed_at is null or (status = 'COMPLETED' and confirmation_method is not null)),
  check (status not in ('CANCELLED','UNFULFILLED') or nullif(btrim(closure_reason), '') is not null)
);

create table public.request_assignments (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.requests(id) on delete restrict,
  artisan_id uuid not null references public.artisans(id) on delete restrict,
  status text not null default 'CONTACTED' check (status in ('CONTACTED','DECLINED','ACCEPTED','REPLACED')),
  created_by uuid not null references auth.users(id) on delete restrict,
  contacted_at timestamptz not null default now(),
  answered_at timestamptz,
  note text check (char_length(note) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (status = 'CONTACTED' or answered_at is not null)
);
create unique index request_assignments_one_accepted on public.request_assignments(request_id) where status = 'ACCEPTED';

create table public.review_invitations (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique,
  artisan_id uuid not null references public.artisans(id) on delete restrict,
  token_hash text not null unique check (token_hash ~ '^[0-9a-f]{64}$'),
  expires_at timestamptz not null default (now() + interval '14 days'),
  used_at timestamptz,
  revoked_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (request_id, artisan_id) references public.requests(id, assigned_artisan_id) on delete restrict,
  unique (id, request_id, artisan_id),
  check (expires_at > created_at)
);

create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  invitation_id uuid not null unique,
  request_id uuid not null unique,
  artisan_id uuid not null references public.artisans(id) on delete restrict,
  display_name text not null check (char_length(btrim(display_name)) between 2 and 100),
  rating integer not null check (rating between 1 and 5),
  original_comment text not null check (char_length(original_comment) <= 2000),
  published_comment text check (char_length(published_comment) <= 2000),
  status text not null default 'PENDING' check (status in ('PENDING','PUBLISHED','REJECTED','REMOVED')),
  moderated_by uuid references auth.users(id) on delete restrict,
  moderated_at timestamptz,
  moderation_reason text check (char_length(moderation_reason) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (invitation_id, request_id, artisan_id) references public.review_invitations(id, request_id, artisan_id) on delete restrict,
  check (status = 'PENDING' or (moderated_by is not null and moderated_at is not null)),
  check (status <> 'PUBLISHED' or published_comment is not null),
  check (status not in ('REJECTED','REMOVED') or nullif(btrim(moderation_reason), '') is not null)
);

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  artisan_id uuid not null references public.artisans(id) on delete restrict,
  amount_fcfa integer not null check (amount_fcfa > 0),
  payment_method text not null check (payment_method in ('ORANGE_MONEY','MTN_MOMO')),
  receiving_account_code text not null check (char_length(btrim(receiving_account_code)) between 1 and 100),
  payment_ref text not null check (char_length(btrim(payment_ref)) between 1 and 150),
  status text not null default 'PENDING' check (status in ('PENDING','CONFIRMED','REJECTED','REFUNDED')),
  received_at timestamptz,
  validated_by uuid references auth.users(id) on delete restrict,
  validated_at timestamptz,
  refunded_at timestamptz,
  refund_reference text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (payment_method, receiving_account_code, payment_ref),
  unique (id, artisan_id),
  check (status not in ('CONFIRMED','REFUNDED') or (received_at is not null and validated_by is not null and validated_at is not null)),
  check (status <> 'REFUNDED' or (refunded_at is not null and nullif(btrim(refund_reference), '') is not null))
);

create table public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  artisan_id uuid not null references public.artisans(id) on delete restrict,
  plan_id uuid not null references public.subscription_plans(id) on delete restrict,
  payment_id uuid not null unique,
  sold_label text not null,
  sold_amount_fcfa integer not null check (sold_amount_fcfa > 0),
  sold_duration_days integer not null check (sold_duration_days > 0),
  activated_by uuid not null references auth.users(id) on delete restrict,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  cancelled_at timestamptz,
  cancellation_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (payment_id, artisan_id) references public.payments(id, artisan_id) on delete restrict,
  check (ends_at > starts_at),
  check (cancelled_at is null or nullif(btrim(cancellation_reason), '') is not null),
  exclude using gist (artisan_id with =, tstzrange(starts_at, ends_at, '[)') with &&) where (cancelled_at is null)
);

create table public.admin_memberships (
  user_id uuid primary key references auth.users(id) on delete restrict,
  role text not null check (role in ('OWNER','ADMIN')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  artisan_id uuid references public.artisans(id) on delete restrict,
  request_id uuid references public.requests(id) on delete restrict,
  reporter_contact text not null check (char_length(btrim(reporter_contact)) between 3 and 200),
  subject_type text not null default 'ARTISAN' check (subject_type in ('ARTISAN','INTERVENTION','CLIENT_BEHAVIOR')),
  reason text not null check (char_length(btrim(reason)) between 2 and 200),
  description text not null check (char_length(btrim(description)) between 10 and 4000),
  severity text not null default 'NORMAL' check (severity in ('LOW','NORMAL','HIGH','CRITICAL')),
  status text not null default 'NEW' check (status in ('NEW','INVESTIGATING','RESOLVED','DISMISSED')),
  assigned_admin_id uuid references auth.users(id) on delete restrict,
  decision text check (char_length(decision) <= 4000),
  resolved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((subject_type = 'ARTISAN' and artisan_id is not null and request_id is null)
    or (subject_type in ('INTERVENTION','CLIENT_BEHAVIOR') and request_id is not null)),
  check (status not in ('RESOLVED','DISMISSED') or (resolved_at is not null and nullif(btrim(decision), '') is not null))
);

create table public.report_attachments (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.reports(id) on delete restrict,
  bucket text not null default 'report-attachments' check (bucket = 'report-attachments'),
  object_path text not null check (object_path <> '' and object_path !~ '(^/|\.\.|://)'),
  mime_type text not null check (mime_type in ('image/jpeg','image/png','image/webp')),
  size_bytes bigint not null check (size_bytes between 1 and 5242880),
  delete_after timestamptz,
  deleted_at timestamptz,
  deletion_status text not null default 'PENDING' check (deletion_status in ('PENDING','SCHEDULED','DELETED','FAILED','HELD')),
  deletion_attempts integer not null default 0 check (deletion_attempts >= 0),
  deletion_error text check (char_length(deletion_error) <= 500),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (bucket, object_path),
  check ((deletion_status = 'DELETED') = (deleted_at is not null))
);

create table public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references auth.users(id) on delete restrict,
  action text not null check (char_length(action) between 1 and 100),
  target_type text not null check (char_length(target_type) between 1 and 100),
  target_id uuid,
  metadata jsonb not null default '{}'::jsonb check (jsonb_typeof(metadata) = 'object' and octet_length(metadata::text) <= 4096),
  created_at timestamptz not null default now()
);

create table public.contact_events (
  id uuid primary key default gen_random_uuid(),
  artisan_id uuid not null references public.artisans(id) on delete restrict,
  event_type text not null default 'WHATSAPP_CLICK' check (event_type = 'WHATSAPP_CLICK'),
  source text not null default 'PROFILE' check (source in ('PROFILE','DIRECTORY')),
  created_at timestamptz not null default now()
);

-- Foreign-key and operational indexes not already covered by a leading unique key.
create index artisans_primary_category on public.artisans(primary_category_id);
create index artisans_primary_neighborhood on public.artisans(primary_neighborhood_id);
create index artisans_publication on public.artisans(status, is_active);
create index artisan_categories_category on public.artisan_categories(category_id, artisan_id);
create index artisan_neighborhoods_neighborhood on public.artisan_neighborhoods(neighborhood_id, artisan_id);
create index artisan_documents_verification on public.artisan_documents(verification_id, artisan_id);
create index artisan_documents_retention on public.artisan_documents(delete_after) where deleted_at is null;
create index artisan_media_artisan on public.artisan_media(artisan_id, status, sort_order);
create index requests_queue on public.requests(status, created_at);
create index requests_category on public.requests(category_id);
create index requests_neighborhood on public.requests(neighborhood_id);
create index requests_artisan on public.requests(assigned_artisan_id);
create index request_assignments_artisan on public.request_assignments(artisan_id);
create index request_assignments_request on public.request_assignments(request_id, created_at);
create index review_invitations_artisan on public.review_invitations(artisan_id);
create index reviews_artisan_publication on public.reviews(artisan_id, status, created_at);
create index payments_artisan on public.payments(artisan_id, created_at);
create index payments_queue on public.payments(status, created_at);
create index subscriptions_plan on public.subscriptions(plan_id);
create index reports_artisan on public.reports(artisan_id);
create index reports_request on public.reports(request_id);
create index reports_queue on public.reports(status, severity, created_at);
create index report_attachments_report on public.report_attachments(report_id);
create index report_attachments_retention on public.report_attachments(delete_after) where deleted_at is null;
create index audit_logs_target on public.audit_logs(target_type, target_id, created_at);
create index audit_logs_created on public.audit_logs(created_at);
create index contact_events_artisan on public.contact_events(artisan_id, created_at);
create index contact_events_created on public.contact_events(created_at);

-- New business tables receive no client policies, even for an authenticated admin.
create function public.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

do $$
declare t text;
begin
  foreach t in array array['cities','neighborhoods','categories','subscription_plans','service_settings',
    'artisans','artisan_categories','artisan_neighborhoods','artisan_verifications','artisan_documents',
    'artisan_media','requests','request_assignments','review_invitations','reviews','payments',
    'subscriptions','admin_memberships','reports','report_attachments','audit_logs','contact_events']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from public, anon, authenticated', t);
    execute format('grant select, insert, update, delete on table public.%I to service_role', t);
    if t not in ('audit_logs','contact_events') then
      execute format('create trigger touch_updated_at before update on public.%I for each row execute function public.touch_updated_at()', t);
    end if;
  end loop;
end;
$$;

commit;
