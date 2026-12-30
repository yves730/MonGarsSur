-- Pilot catalog proposals only. Opening request intake is an explicit admin decision.
insert into public.cities (id, name, slug, is_listed, accepts_requests, sort_order) values
  ('10000000-0000-4000-8000-000000000001','Yaounde','yaounde',true,false,10),
  ('10000000-0000-4000-8000-000000000002','Douala','douala',true,false,20)
on conflict (id) do nothing;

insert into public.neighborhoods (id, city_id, name, slug, sort_order) values
  ('20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','Bastos','bastos',10),
  ('20000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001','Biyem-Assi','biyem-assi',20),
  ('20000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000001','Mvan','mvan',30),
  ('20000000-0000-4000-8000-000000000004','10000000-0000-4000-8000-000000000002','Akwa','akwa',10),
  ('20000000-0000-4000-8000-000000000005','10000000-0000-4000-8000-000000000002','Bonamoussadi','bonamoussadi',20),
  ('20000000-0000-4000-8000-000000000006','10000000-0000-4000-8000-000000000002','Deido','deido',30)
on conflict (id) do nothing;

insert into public.categories (id, label, slug, icon, sort_order) values
  ('30000000-0000-4000-8000-000000000001','Plomberie','plomberie','wrench',10),
  ('30000000-0000-4000-8000-000000000002','Electricite','electricite','zap',20),
  ('30000000-0000-4000-8000-000000000003','Menuiserie','menuiserie','hammer',30),
  ('30000000-0000-4000-8000-000000000004','Maconnerie','maconnerie','brick-wall',40),
  ('30000000-0000-4000-8000-000000000005','Peinture','peinture','paintbrush',50),
  ('30000000-0000-4000-8000-000000000006','Climatisation','climatisation','snowflake',60)
on conflict (id) do nothing;

insert into public.subscription_plans (id, code, label, amount_fcfa, duration_days, is_active) values
  ('40000000-0000-4000-8000-000000000001','TOP_PROFIL','Top Profil',3000,30,false)
on conflict (id) do nothing;
