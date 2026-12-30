begin;

create function public.guard_service_settings() returns trigger
language plpgsql set search_path = '' as $$
declare day_name text; periods jsonb; period jsonb; closure jsonb; closure_date date;
begin
  for day_name, periods in select * from jsonb_each(new.weekly_hours) loop
    if day_name not in ('mon','tue','wed','thu','fri','sat','sun') or jsonb_typeof(periods) <> 'array' then
      raise exception 'Weekly hours require weekday keys and arrays' using errcode = '23514';
    end if;
    for period in select * from jsonb_array_elements(periods) loop
      if jsonb_typeof(period) <> 'object' or
        coalesce(period->>'opens', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' or
        coalesce(period->>'closes', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' or
        (period->>'opens') >= (period->>'closes') then
        raise exception 'Hours require opens/closes HH:MM with closing after opening' using errcode = '23514';
      end if;
    end loop;
  end loop;
  for closure in select * from jsonb_array_elements(new.exceptional_closures) loop
    if jsonb_typeof(closure) <> 'object' or coalesce(closure->>'date', '') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
      or char_length(coalesce(closure->>'reason','')) not between 1 and 200 then
      raise exception 'Closures require ISO date and short reason' using errcode = '23514';
    end if;
    begin
      closure_date := (closure->>'date')::date;
    exception when datetime_field_overflow or invalid_datetime_format then
      raise exception 'Invalid closure date' using errcode = '23514';
    end;
  end loop;
  return new;
end;
$$;
create trigger service_settings_shape before insert or update on public.service_settings
for each row execute function public.guard_service_settings();

create function public.guard_neighborhood_city() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.city_id is distinct from old.city_id then
    raise exception 'Neighborhood city is immutable; create a new neighborhood' using errcode = '23514';
  end if;
  return new;
end;
$$;
create trigger immutable_city before update on public.neighborhoods
for each row execute function public.guard_neighborhood_city();

create function public.guard_artisan() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    if new.status <> old.status and not (
      (old.status = 'PENDING' and new.status in ('NEEDS_INFORMATION','APPROVED','REJECTED','ARCHIVED')) or
      (old.status = 'NEEDS_INFORMATION' and new.status in ('PENDING','APPROVED','REJECTED','ARCHIVED')) or
      (old.status = 'APPROVED' and new.status in ('NEEDS_INFORMATION','SUSPENDED','ARCHIVED')) or
      (old.status = 'SUSPENDED' and new.status in ('NEEDS_INFORMATION','APPROVED','ARCHIVED')) or
      (old.status in ('REJECTED','ARCHIVED') and new.status = 'PENDING')
    ) then
      raise exception 'Invalid artisan status transition' using errcode = '23514';
    end if;
    if new.whatsapp_phone <> old.whatsapp_phone and new.status = 'APPROVED' then
      new.status := 'NEEDS_INFORMATION';
    end if;
    if new.primary_category_id <> old.primary_category_id then
      delete from public.artisan_categories where artisan_id = new.id and category_id = new.primary_category_id;
    end if;
  end if;
  if new.status = 'APPROVED' and not exists (
    select 1 from public.artisan_verifications v where v.artisan_id = new.id and v.type = 'IDENTITY'
      and v.status = 'APPROVED' and v.superseded_at is null
      and v.confirmed_phone = new.whatsapp_phone and v.phone_confirmed_at is not null
  ) then
    raise exception 'Current identity and phone verification required' using errcode = '23514';
  end if;
  if new.status in ('REJECTED','SUSPENDED') and nullif(btrim(new.status_reason), '') is null then
    raise exception 'A rejection or suspension requires a reason' using errcode = '23514';
  end if;
  return new;
end;
$$;
create trigger guard_artisan before insert or update on public.artisans
for each row execute function public.guard_artisan();

create function public.sync_artisan_primary_zone() returns trigger
language plpgsql set search_path = '' as $$
begin
  insert into public.artisan_neighborhoods(artisan_id, neighborhood_id)
  values (new.id, new.primary_neighborhood_id) on conflict do nothing;
  if tg_op = 'UPDATE' then
    if new.whatsapp_phone <> old.whatsapp_phone or
      (old.status in ('REJECTED','ARCHIVED') and new.status = 'PENDING') then
      update public.artisan_verifications set superseded_at = now()
        where artisan_id = new.id and superseded_at is null
          and (type = 'IDENTITY' or old.status in ('REJECTED','ARCHIVED'));
    end if;
  end if;
  return new;
end;
$$;
create trigger sync_primary_zone after insert or update on public.artisans
for each row execute function public.sync_artisan_primary_zone();

create function public.guard_artisan_category() returns trigger
language plpgsql set search_path = '' as $$
declare primary_id uuid;
begin
  select primary_category_id into primary_id from public.artisans where id = new.artisan_id for update;
  if new.category_id = primary_id then
    raise exception 'Secondary category duplicates primary category' using errcode = '23514';
  end if;
  return new;
end;
$$;
create trigger secondary_category before insert or update on public.artisan_categories
for each row execute function public.guard_artisan_category();

create function public.guard_primary_coverage() returns trigger
language plpgsql set search_path = '' as $$
begin
  perform 1 from public.artisans where id = old.artisan_id for update;
  if (tg_op = 'DELETE' or (new.artisan_id, new.neighborhood_id) is distinct from (old.artisan_id, old.neighborhood_id))
    and exists (select 1 from public.artisans where id = old.artisan_id and primary_neighborhood_id = old.neighborhood_id) then
    raise exception 'Primary neighborhood must remain in coverage' using errcode = '23514';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;
create trigger retain_primary_coverage before update or delete on public.artisan_neighborhoods
for each row execute function public.guard_primary_coverage();

create function public.guard_verification() returns trigger
language plpgsql set search_path = '' as $$
declare current_phone text;
begin
  select whatsapp_phone into current_phone from public.artisans where id = new.artisan_id for update;
  if tg_op = 'UPDATE' then
    if (new.artisan_id, new.type) is distinct from (old.artisan_id, old.type) or
      (old.superseded_at is not null and new is distinct from old) then
      raise exception 'Verification history is immutable' using errcode = '23514';
    end if;
    if old.status = 'APPROVED' and
      (new.legal_name, new.confirmed_phone, new.phone_confirmed_at, new.reviewed_by, new.reviewed_at)
        is distinct from (old.legal_name, old.confirmed_phone, old.phone_confirmed_at, old.reviewed_by, old.reviewed_at) then
      raise exception 'Supersede approved verification before changing identity' using errcode = '23514';
    end if;
    if old.status in ('REJECTED','REVOKED') and new.status <> old.status then
      raise exception 'Create a new verification instead of reviving a decision' using errcode = '23514';
    end if;
  end if;
  if new.status = 'APPROVED' and (tg_op = 'INSERT' or old.status <> 'APPROVED') then
    if new.type = 'IDENTITY' then
      if new.confirmed_phone is distinct from current_phone or new.phone_confirmed_at is null or
        (select count(distinct d.type) from public.artisan_documents d where d.verification_id = new.id
          and d.type in ('CNI_FRONT','CNI_BACK','SELFIE') and d.deleted_at is null) <> 3 then
        raise exception 'Identity approval requires current phone, CNI front/back and selfie' using errcode = '23514';
      end if;
    elsif not exists (select 1 from public.artisan_documents d where d.verification_id = new.id
      and d.type = 'PROFESSIONAL_DOCUMENT' and d.deleted_at is null) then
      raise exception 'Professional approval requires a document' using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;
create trigger guard_verification before insert or update on public.artisan_verifications
for each row execute function public.guard_verification();

create function public.invalidate_identity() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.type = 'IDENTITY' and (new.status <> 'APPROVED' or new.superseded_at is not null) then
    update public.artisans set status = 'NEEDS_INFORMATION'
      where id = new.artisan_id and status = 'APPROVED';
  end if;
  return new;
end;
$$;
create trigger invalidate_identity after insert or update on public.artisan_verifications
for each row execute function public.invalidate_identity();

create function public.guard_document_kind() returns trigger
language plpgsql set search_path = '' as $$
declare verification_type text;
begin
  select type into verification_type from public.artisan_verifications where id = new.verification_id;
  if (new.type = 'PROFESSIONAL_DOCUMENT') <> (verification_type = 'PROFESSIONAL_DOCUMENT') then
    raise exception 'Document type does not match verification' using errcode = '23514';
  end if;
  return new;
end;
$$;
create trigger document_kind before insert or update on public.artisan_documents
for each row execute function public.guard_document_kind();

create function public.guard_media_publication() returns trigger
language plpgsql set search_path = '' as $$
begin
  perform 1 from public.artisans where id = new.artisan_id for update;
  if new.status = 'PUBLISHED' then
    if not exists (select 1 from public.artisans where id = new.artisan_id and status = 'APPROVED' and is_active) then
      raise exception 'Only active approved artisans may publish media' using errcode = '23514';
    end if;
    if new.type = 'WORK' and (select count(*) from public.artisan_media where artisan_id = new.artisan_id
      and type = 'WORK' and status = 'PUBLISHED' and id <> new.id) >= 5 then
      raise exception 'At most five published work images' using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;
create trigger media_publication before insert or update on public.artisan_media
for each row execute function public.guard_media_publication();

create function public.guard_request() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    perform 1 from public.categories where id = new.category_id and is_active for share;
    if not found then raise exception 'Category unavailable' using errcode = '23514'; end if;
    perform 1 from public.neighborhoods n join public.cities c on c.id = n.city_id
      where n.id = new.neighborhood_id and n.is_active and c.is_listed and c.accepts_requests for share of n, c;
    if not found then raise exception 'Zone not accepting requests' using errcode = '23514'; end if;
  else
    if (new.category_id, new.neighborhood_id, new.source) is distinct from (old.category_id, old.neighborhood_id, old.source) then
      raise exception 'Request classification is historical and immutable' using errcode = '23514';
    end if;
    if new.status <> old.status and not (
      (old.status = 'NEW' and new.status in ('CONTACTING','ASSIGNED','CANCELLED','UNFULFILLED')) or
      (old.status = 'CONTACTING' and new.status in ('ASSIGNED','CANCELLED','UNFULFILLED')) or
      (old.status = 'ASSIGNED' and new.status in ('CONTACTING','COMPLETED','CANCELLED','UNFULFILLED'))
    ) then
      raise exception 'Invalid request status transition' using errcode = '23514';
    end if;
    if exists (select 1 from public.review_invitations where request_id = new.id) and
      (new.status, new.assigned_artisan_id, new.completed_at, new.client_confirmed_at, new.confirmation_method)
        is distinct from (old.status, old.assigned_artisan_id, old.completed_at, old.client_confirmed_at, old.confirmation_method) then
      raise exception 'Invited intervention confirmation is immutable' using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;
create trigger guard_request before insert or update on public.requests
for each row execute function public.guard_request();

create function public.guard_assignment() returns trigger
language plpgsql set search_path = '' as $$
declare r public.requests%rowtype;
begin
  if tg_op = 'DELETE' then
    raise exception 'Assignment history must be retained' using errcode = '23514';
  end if;
  select * into r from public.requests where id = new.request_id for update;
  if tg_op = 'UPDATE' then
    if (new.request_id, new.artisan_id, new.created_by, new.contacted_at) is distinct from
      (old.request_id, old.artisan_id, old.created_by, old.contacted_at) or
      (new.status <> old.status and not ((old.status = 'CONTACTED' and new.status in ('DECLINED','ACCEPTED'))
        or (old.status = 'ACCEPTED' and new.status = 'REPLACED'))) then
      raise exception 'Invalid assignment history change' using errcode = '23514';
    end if;
  end if;
  if new.status = 'ACCEPTED' and (tg_op = 'INSERT' or old.status <> 'ACCEPTED') then
    perform 1 from public.artisans a where a.id = new.artisan_id and a.status = 'APPROVED' and a.is_active
      and (a.primary_category_id = r.category_id or exists (select 1 from public.artisan_categories ac
        where ac.artisan_id = a.id and ac.category_id = r.category_id and ac.is_approved))
      and exists (select 1 from public.artisan_neighborhoods z where z.artisan_id = a.id and z.neighborhood_id = r.neighborhood_id)
      for share;
    if not found then raise exception 'Artisan not eligible for assignment' using errcode = '23514'; end if;
  end if;
  return new;
end;
$$;
create trigger guard_assignment before insert or update or delete on public.request_assignments
for each row execute function public.guard_assignment();

-- Deferred so assignment replacement and request update can share one transaction.
create function public.check_current_assignment() returns trigger
language plpgsql set search_path = '' as $$
declare r public.requests%rowtype; request_key uuid; accepted_id uuid;
begin
  if tg_table_name = 'requests' then request_key := new.id; else request_key := new.request_id; end if;
  select * into r from public.requests where id = request_key;
  select artisan_id into accepted_id from public.request_assignments where request_id = request_key and status = 'ACCEPTED';
  if r.assigned_artisan_id is distinct from accepted_id then
    raise exception 'Request artisan must match its accepted assignment' using errcode = '23514';
  end if;
  return null;
end;
$$;
create constraint trigger current_assignment after insert or update on public.requests
deferrable initially deferred for each row execute function public.check_current_assignment();
create constraint trigger current_assignment after insert or update on public.request_assignments
deferrable initially deferred for each row execute function public.check_current_assignment();

create function public.guard_review_invitation() returns trigger
language plpgsql set search_path = '' as $$
declare r public.requests%rowtype;
begin
  select * into r from public.requests where id = new.request_id for update;
  if r.status <> 'COMPLETED' or r.client_confirmed_at is null or r.confirmation_method is null
    or r.assigned_artisan_id is distinct from new.artisan_id then
    raise exception 'Invitation requires completed, client-confirmed matching intervention' using errcode = '23514';
  end if;
  if tg_op = 'UPDATE' then
    if (new.id, new.request_id, new.artisan_id, new.created_at) is distinct from
      (old.id, old.request_id, old.artisan_id, old.created_at) then
      raise exception 'Invitation intervention is immutable' using errcode = '23514';
    end if;
    if old.used_at is not null and new is distinct from old then
      raise exception 'Used invitation is immutable' using errcode = '23514';
    end if;
    if new.token_hash <> old.token_hash then
      if old.used_at is not null or (old.revoked_at is null and old.expires_at > now())
        or new.used_at is not null or new.revoked_at is not null then
        raise exception 'Only an unused expired/revoked invitation can be rotated' using errcode = '23514';
      end if;
    elsif old.revoked_at is not null and new.revoked_at is null then
      raise exception 'Revoked token cannot be restored' using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;
create trigger guard_review_invitation before insert or update on public.review_invitations
for each row execute function public.guard_review_invitation();

create function public.guard_review() returns trigger
language plpgsql set search_path = '' as $$
declare inv public.review_invitations%rowtype;
begin
  if tg_op = 'UPDATE' then
    if (new.invitation_id, new.request_id, new.artisan_id, new.rating, new.original_comment, new.created_at)
      is distinct from (old.invitation_id, old.request_id, old.artisan_id, old.rating, old.original_comment, old.created_at) then
      raise exception 'Original review and intervention are immutable' using errcode = '23514';
    end if;
  else
    select * into inv from public.review_invitations where id = new.invitation_id for update;
    if not found or inv.used_at is not null or inv.revoked_at is not null or inv.expires_at <= now() then
      raise exception 'Invalid review invitation' using errcode = '23514';
    end if;
    -- Direct service-role inserts also consume the invitation within this transaction.
    update public.review_invitations set used_at = now() where id = inv.id;
  end if;
  return new;
end;
$$;
create trigger guard_review before insert or update on public.reviews
for each row execute function public.guard_review();

create function public.guard_payment() returns trigger
language plpgsql set search_path = '' as $$
begin
  if (new.artisan_id, new.amount_fcfa, new.payment_method, new.receiving_account_code, new.payment_ref)
    is distinct from (old.artisan_id, old.amount_fcfa, old.payment_method, old.receiving_account_code, old.payment_ref) then
    raise exception 'Payment identity and amount are immutable' using errcode = '23514';
  end if;
  if new.status <> old.status and not (
    (old.status = 'PENDING' and new.status in ('CONFIRMED','REJECTED')) or
    (old.status = 'CONFIRMED' and new.status = 'REFUNDED')
  ) then raise exception 'Invalid payment status transition' using errcode = '23514'; end if;
  return new;
end;
$$;
create trigger guard_payment before update on public.payments
for each row execute function public.guard_payment();

create function public.guard_subscription() returns trigger
language plpgsql set search_path = '' as $$
declare p public.payments%rowtype; plan public.subscription_plans%rowtype; previous_end timestamptz;
begin
  if tg_op = 'UPDATE' then
    if (new.artisan_id, new.plan_id, new.payment_id, new.sold_label, new.sold_amount_fcfa,
      new.sold_duration_days, new.activated_by, new.starts_at, new.ends_at, new.created_at)
      is distinct from (old.artisan_id, old.plan_id, old.payment_id, old.sold_label, old.sold_amount_fcfa,
        old.sold_duration_days, old.activated_by, old.starts_at, old.ends_at, old.created_at)
      or (old.cancelled_at is not null and (new.cancelled_at, new.cancellation_reason)
        is distinct from (old.cancelled_at, old.cancellation_reason)) then
      raise exception 'Sold subscription conditions are immutable; cancel and record adjustment' using errcode = '23514';
    end if;
    return new;
  end if;
  perform 1 from public.artisans where id = new.artisan_id and status = 'APPROVED' and is_active for update;
  if not found then raise exception 'Active approved artisan required' using errcode = '23514'; end if;
  select * into p from public.payments where id = new.payment_id for update;
  select * into plan from public.subscription_plans where id = new.plan_id for share;
  if p.status is distinct from 'CONFIRMED' or p.artisan_id is distinct from new.artisan_id
    or plan.id is null or not plan.is_active or p.amount_fcfa <> plan.amount_fcfa then
    raise exception 'Confirmed matching payment and active plan required' using errcode = '23514';
  end if;
  new.sold_label := plan.label;
  new.sold_amount_fcfa := plan.amount_fcfa;
  new.sold_duration_days := plan.duration_days;
  select max(ends_at) into previous_end from public.subscriptions where artisan_id = new.artisan_id and cancelled_at is null;
  new.starts_at := greatest(now(), coalesce(previous_end, now()));
  new.ends_at := new.starts_at + (plan.duration_days * interval '24 hours');
  return new;
end;
$$;
create trigger guard_subscription before insert or update on public.subscriptions
for each row execute function public.guard_subscription();

create function public.cancel_refunded_subscription() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.status = 'REFUNDED' and old.status <> 'REFUNDED' then
    update public.subscriptions set cancelled_at = now(), cancellation_reason = 'PAYMENT_REFUNDED'
      where payment_id = new.id and cancelled_at is null;
  end if;
  return new;
end;
$$;
create trigger refund_cancels_subscription after update on public.payments
for each row execute function public.cancel_refunded_subscription();

create function public.guard_report_target() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.request_id is not null and new.artisan_id is not null and not exists (
    select 1 from public.requests where id = new.request_id and assigned_artisan_id = new.artisan_id
  ) then raise exception 'Report artisan does not match intervention' using errcode = '23514'; end if;
  return new;
end;
$$;
create trigger report_target before insert or update on public.reports
for each row execute function public.guard_report_target();

create function public.create_public_request(
  p_client_name text, p_client_whatsapp text, p_category_id uuid,
  p_neighborhood_id uuid, p_description text
) returns json
language plpgsql security invoker set search_path = '' as $$
declare ref text;
begin
  insert into public.requests(client_name, client_whatsapp, category_id, neighborhood_id, description)
  values (btrim(p_client_name), p_client_whatsapp, p_category_id, p_neighborhood_id, btrim(p_description))
  returning public_reference into ref;
  return json_build_object('reference', ref);
end;
$$;

create function public.submit_review(
  p_token_hash text, p_rating integer, p_display_name text, p_comment text
) returns json
language plpgsql security invoker set search_path = '' as $$
declare inv public.review_invitations%rowtype; r public.requests%rowtype;
begin
  -- Lock request before invitation, matching the order used by invitation updates.
  select r0.* into r from public.requests r0 join public.review_invitations i on i.request_id = r0.id
    where i.token_hash = p_token_hash for update of r0;
  if not found then raise exception 'Invalid review invitation' using errcode = '22023'; end if;
  select * into inv from public.review_invitations where token_hash = p_token_hash for update;
  if not found or inv.used_at is not null or inv.revoked_at is not null or inv.expires_at <= now()
    or r.status <> 'COMPLETED' or r.client_confirmed_at is null or r.confirmation_method is null
    or r.assigned_artisan_id is distinct from inv.artisan_id then
    raise exception 'Invalid review invitation' using errcode = '22023';
  end if;
  insert into public.reviews(invitation_id, request_id, artisan_id, display_name, rating, original_comment)
  values (inv.id, inv.request_id, inv.artisan_id, btrim(p_display_name), p_rating, btrim(p_comment));
  return json_build_object('received', true);
end;
$$;

-- Triggers are not callable public APIs. RPCs are invoker functions for service_role only.
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function public.create_public_request(text,text,uuid,uuid,text) to service_role;
grant execute on function public.submit_review(text,integer,text,text) to service_role;
grant execute on all functions in schema public to service_role;

-- Keep ordinary server mutations from erasing historical evidence. Retention is a
-- separate privileged, reviewed operation, not an unrestricted HTTP table delete.
revoke update, delete on public.audit_logs, public.contact_events from service_role;
revoke delete on public.artisan_verifications, public.artisan_documents, public.requests,
  public.request_assignments, public.review_invitations, public.reviews, public.payments,
  public.subscriptions, public.reports, public.report_attachments from service_role;

commit;
