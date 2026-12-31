-- =====================================================================
-- Kingco super app: skema database, hak akses, dan fungsi
-- Jalankan SATU KALI di Supabase > SQL Editor pada project yang kosong.
-- Peran: pemilik (semua toko), manajer (1 toko), kasir (1 toko, hanya kasir)
-- =====================================================================
begin;

create schema if not exists app;          -- fungsi internal, tidak terbuka lewat API

-- ---------- tabel ----------
create table public.outlets (
  id text primary key check (id ~ '^[a-z0-9_]{2,20}$'),
  name text not null,
  address text not null default '',
  phone text not null default '',
  receipt_note text not null default 'Terima kasih',
  tz text not null default 'Asia/Jakarta',              -- WIB. WITA: Asia/Makassar, WIT: Asia/Jayapura
  max_disc_pct numeric not null default 10 check (max_disc_pct between 0 and 100),
  sort int not null default 0
);

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null,
  email text not null,
  role text not null check (role in ('pemilik','manajer','kasir')),
  outlet_id text references public.outlets(id),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  check (role = 'pemilik' or outlet_id is not null)
);

create table public.invitations (
  id uuid primary key default gen_random_uuid(),
  email text not null,
  name text not null,
  role text not null check (role in ('pemilik','manajer','kasir')),
  outlet_id text references public.outlets(id),
  code text not null,
  expires_at timestamptz not null default now() + interval '7 days',
  used_at timestamptz,
  check (role = 'pemilik' or outlet_id is not null)
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 1 and 120),
  code text not null default '',
  unit text not null default 'pcs' check (unit in ('pcs','kg')),
  sell numeric(14,2) not null default 0 check (sell >= 0),
  lead_days int not null default 2 check (lead_days between 1 and 365),
  cover_days int not null default 7 check (cover_days between 1 and 365),
  active boolean not null default true,
  updated_at timestamptz not null default now()
);
create unique index products_name_uq on public.products (lower(name)) where active;
create unique index products_code_uq on public.products (code) where active and code <> '';

-- harga beli dipisah supaya kasir tidak bisa membacanya
create table public.product_costs (
  product_id uuid primary key references public.products(id) on delete cascade,
  buy numeric(14,2) not null default 0 check (buy >= 0),
  updated_at timestamptz not null default now()
);

create table public.shifts (
  id uuid primary key,
  outlet_id text not null references public.outlets(id),
  cashier_id uuid not null references public.profiles(id),
  cashier_name text not null,
  opened_at timestamptz not null default now(),
  opening_cash numeric(14,2) not null check (opening_cash >= 0),
  closed_at timestamptz,
  counted_cash numeric(14,2) check (counted_cash >= 0),
  expected_cash numeric(14,2)
);
create unique index shifts_open_uq on public.shifts (outlet_id) where closed_at is null;
create index shifts_outlet_idx on public.shifts (outlet_id, opened_at desc);

create table public.sales (
  id uuid primary key,                                   -- dibuat di perangkat kasir, mencegah transaksi dobel
  shift_id uuid not null references public.shifts(id),
  outlet_id text not null references public.outlets(id),
  cashier_id uuid not null references public.profiles(id),
  no text not null,
  sold_at timestamptz not null,
  business_date date not null,
  discount numeric(14,2) not null default 0 check (discount >= 0),
  total numeric(14,2) not null check (total >= 0),
  pay_method text not null check (pay_method in ('Tunai','QRIS','Transfer','Kartu')),
  cash_received numeric(14,2) not null default 0,
  flags text[] not null default '{}',                    -- hal yang perlu diperiksa pemilik
  void_reason text, voided_at timestamptz, voided_by uuid references public.profiles(id),
  received_at timestamptz not null default now()
);
create index sales_day_idx on public.sales (outlet_id, business_date);
create index sales_shift_idx on public.sales (shift_id);

create table public.sale_items (
  id uuid primary key default gen_random_uuid(),
  sale_id uuid not null references public.sales(id) on delete cascade,
  outlet_id text not null references public.outlets(id),
  product_id uuid not null references public.products(id),
  qty numeric(12,3) not null check (qty > 0),
  price numeric(14,2) not null check (price >= 0),
  total numeric(14,2) not null check (total >= 0),
  net numeric(14,2) not null                             -- total setelah bagian diskon
);
create index sale_items_sale_idx on public.sale_items (sale_id);
create index sale_items_stock_idx on public.sale_items (outlet_id, product_id);

create table public.sale_item_costs (                    -- harga beli saat terjual, tersembunyi dari kasir
  item_id uuid primary key references public.sale_items(id) on delete cascade,
  outlet_id text not null references public.outlets(id),
  cost numeric(14,2) not null
);

-- rekap per hari, diisi otomatis oleh fungsi kasir supaya laporan tetap cepat walau transaksi sudah ratusan ribu
create table public.daily_sales (
  outlet_id text not null references public.outlets(id),
  day date not null,
  product_id uuid not null references public.products(id),
  qty numeric(14,3) not null default 0,
  net numeric(16,2) not null default 0,
  cost numeric(16,2) not null default 0,
  qty_nocost numeric(14,3) not null default 0,           -- terjual saat harga beli belum diisi
  primary key (outlet_id, day, product_id)
);

create table public.imported_sales (                     -- riwayat dari aplikasi kasir lama
  outlet_id text not null references public.outlets(id),
  day date not null,
  product_id uuid not null references public.products(id),
  qty numeric(12,3) not null,
  total numeric(14,2) not null,
  cost numeric(14,2) not null default 0,
  primary key (outlet_id, day, product_id)
);

create table public.stock_moves (
  id uuid primary key default gen_random_uuid(),
  type text not null check (type in ('masuk','opname','susut','pindah')),
  outlet_id text not null references public.outlets(id),
  to_outlet text references public.outlets(id),
  product_id uuid not null references public.products(id),
  qty numeric(12,3) not null check (qty >= 0),
  buy numeric(14,2),
  moved_on date not null,
  expires_on date,
  created_at timestamptz not null default now(),
  created_by uuid not null default auth.uid() references public.profiles(id),
  check (type = 'opname' or qty > 0),
  check ((type = 'pindah') = (to_outlet is not null)),
  check (to_outlet is null or to_outlet <> outlet_id)
);
create index stock_moves_idx on public.stock_moves (outlet_id, product_id, moved_on);

create table public.expenses (
  id uuid primary key default gen_random_uuid(),
  outlet_id text references public.outlets(id),          -- kosong = kantor pusat
  day date not null,
  category text not null,
  amount numeric(14,2) not null check (amount > 0),
  note text not null default '',
  shift_id uuid references public.shifts(id),
  created_by uuid not null default auth.uid() references public.profiles(id),
  created_at timestamptz not null default now()
);
create index expenses_idx on public.expenses (outlet_id, day);
create index expenses_shift_idx on public.expenses (shift_id) where shift_id is not null;

create table public.employees (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) > 0),
  outlet_id text not null references public.outlets(id),
  job text not null default '',
  active boolean not null default true
);
create table public.attendance (
  day date not null,
  employee_id uuid not null references public.employees(id),
  status text not null check (status in ('H','T','I','S','A')),
  marked_at timestamptz not null default now(),
  marked_by uuid not null default auth.uid() references public.profiles(id),
  primary key (day, employee_id)
);
create table public.reviews (
  employee_id uuid not null references public.employees(id),
  month text not null check (month ~ '^\d{4}-\d{2}$'),
  layanan int not null check (layanan between 1 and 5),
  kerja int not null check (kerja between 1 and 5),
  tim int not null check (tim between 1 and 5),
  inisiatif int not null check (inisiatif between 1 and 5),
  marked_by uuid not null default auth.uid() references public.profiles(id),
  primary key (employee_id, month)
);
create table public.targets (
  outlet_id text primary key references public.outlets(id),
  monthly numeric(14,2) not null check (monthly >= 0)
);

create table public.audit_log (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  by_user uuid, table_name text not null, action text not null, old_row jsonb, new_row jsonb
);

-- ---------- siapa yang sedang masuk ----------
create function app.role() returns text language sql stable security definer set search_path = '' as
$$ select role from public.profiles where id = auth.uid() and active $$;

create function app.my_outlets() returns setof text language sql stable security definer set search_path = '' as
$$ select o.id from public.outlets o join public.profiles p on p.id = auth.uid() and p.active
   where p.role = 'pemilik' or p.outlet_id = o.id $$;

create function app.is_boss() returns boolean language sql stable security definer set search_path = '' as
$$ select coalesce(app.role() in ('pemilik','manajer'), false) $$;

create function app.today(o text) returns date language sql stable security definer set search_path = '' as
$$ select (now() at time zone tz)::date from public.outlets where id = o $$;

create function app.need(ok boolean, msg text) returns void language plpgsql immutable set search_path = '' as
$$ begin if ok is not true then raise exception '%', msg using errcode = 'P0001'; end if; end $$;

-- ---------- keamanan baris (RLS) ----------
do $$ declare t text; begin
  foreach t in array array['outlets','profiles','invitations','products','product_costs','shifts','sales','sale_items','sale_item_costs','daily_sales',
    'imported_sales','stock_moves','expenses','employees','attendance','reviews','targets','audit_log'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;

create policy baca on public.outlets for select to authenticated using ((select app.role()) is not null);
create policy baca on public.profiles for select to authenticated using (id = (select auth.uid()) or (select app.role()) = 'pemilik');
create policy baca on public.invitations for select to authenticated using ((select app.role()) = 'pemilik');
create policy baca on public.products for select to authenticated using ((select app.role()) is not null);
create policy baca on public.product_costs for select to authenticated using ((select app.is_boss()));
create policy baca on public.shifts for select to authenticated using (outlet_id in (select app.my_outlets()));
create policy baca on public.sales for select to authenticated using (outlet_id in (select app.my_outlets()));
create policy baca on public.sale_items for select to authenticated using (outlet_id in (select app.my_outlets()));
create policy baca on public.sale_item_costs for select to authenticated using ((select app.is_boss()) and outlet_id in (select app.my_outlets()));
create policy baca on public.daily_sales for select to authenticated using ((select app.is_boss()) and outlet_id in (select app.my_outlets()));
create policy baca on public.imported_sales for select to authenticated using ((select app.is_boss()) and outlet_id in (select app.my_outlets()));
create policy baca on public.stock_moves for select to authenticated using ((select app.is_boss()) and (outlet_id in (select app.my_outlets()) or to_outlet in (select app.my_outlets())));
create policy baca on public.audit_log for select to authenticated using ((select app.role()) = 'pemilik');

create policy baca on public.expenses for select to authenticated using ((select app.role()) = 'pemilik' or ((select app.is_boss()) and outlet_id in (select app.my_outlets())));
create policy tambah on public.expenses for insert to authenticated with check (shift_id is null and created_by = (select auth.uid()) and ((select app.role()) = 'pemilik' or ((select app.is_boss()) and outlet_id in (select app.my_outlets()))));
create policy ubah on public.expenses for update to authenticated
  using (shift_id is null and ((select app.role()) = 'pemilik' or ((select app.is_boss()) and outlet_id in (select app.my_outlets()))))
  with check (shift_id is null and ((select app.role()) = 'pemilik' or ((select app.is_boss()) and outlet_id in (select app.my_outlets()))));
create policy hapus on public.expenses for delete to authenticated using (shift_id is null and ((select app.role()) = 'pemilik' or ((select app.is_boss()) and outlet_id in (select app.my_outlets()))));
grant insert (id, outlet_id, day, category, amount, note), update (outlet_id, day, category, amount, note), delete on public.expenses to authenticated;

create policy semua on public.employees for all to authenticated using ((select app.is_boss()) and outlet_id in (select app.my_outlets())) with check ((select app.is_boss()) and outlet_id in (select app.my_outlets()));
grant insert, update on public.employees to authenticated;
create policy semua on public.attendance for all to authenticated using (employee_id in (select id from public.employees)) with check (employee_id in (select id from public.employees) and marked_by = (select auth.uid()));
create policy semua on public.reviews for all to authenticated using (employee_id in (select id from public.employees)) with check (employee_id in (select id from public.employees) and marked_by = (select auth.uid()));
grant insert, update on public.attendance, public.reviews to authenticated;
create policy baca on public.targets for select to authenticated using ((select app.is_boss()) and outlet_id in (select app.my_outlets()));
create policy tulis on public.targets for insert to authenticated with check ((select app.role()) = 'pemilik');
create policy ubah on public.targets for update to authenticated using ((select app.role()) = 'pemilik') with check ((select app.role()) = 'pemilik');
grant insert, update on public.targets to authenticated;
create policy ubah on public.outlets for update to authenticated using ((select app.role()) = 'pemilik') with check ((select app.role()) = 'pemilik');
grant update (name, address, phone, receipt_note, max_disc_pct) on public.outlets to authenticated;

-- ---------- log perubahan ----------
create function app.audit() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.audit_log(by_user, table_name, action, old_row, new_row)
  values (auth.uid(), tg_table_name, tg_op, case when tg_op <> 'INSERT' then to_jsonb(old) end, case when tg_op <> 'DELETE' then to_jsonb(new) end);
  return null;
end $$;
create trigger audit after insert or update or delete on public.products for each row execute function app.audit();
create trigger audit after update or delete on public.product_costs for each row execute function app.audit();
create trigger audit after insert or update or delete on public.expenses for each row execute function app.audit();
create trigger audit after insert or update or delete on public.profiles for each row execute function app.audit();
create trigger audit after insert or update or delete on public.stock_moves for each row execute function app.audit();
create trigger audit after update or delete on public.sales for each row execute function app.audit();
create trigger audit after update or delete on public.shifts for each row execute function app.audit();
create trigger audit after update on public.attendance for each row execute function app.audit();
create trigger audit after update on public.targets for each row execute function app.audit();

-- ---------- pengguna ----------
create function app.pengguna_baru() returns trigger language plpgsql security definer set search_path = '' as $$
declare k text := upper(trim(coalesce(new.raw_user_meta_data->>'kode',''))); u public.invitations;
begin
  if k = '' then return new; end if;          -- dibuat dari dashboard: belum punya akses sampai diberi peran
  select * into u from public.invitations where lower(email) = lower(new.email) and code = k and used_at is null and expires_at > now() for update;
  if not found then raise exception 'KODE_UNDANGAN_SALAH'; end if;
  insert into public.profiles(id, name, email, role, outlet_id) values (new.id, u.name, lower(new.email), u.role, u.outlet_id);
  update public.invitations set used_at = now() where id = u.id;
  return new;
end $$;
create trigger kingco_pengguna_baru after insert on auth.users for each row execute function app.pengguna_baru();

-- dijalankan dari SQL Editor saja, tidak terbuka untuk aplikasi
create function app.jadikan_pemilik(p_email text, p_name text) returns text language plpgsql security definer set search_path = '' as $$
declare u uuid;
begin
  select id into u from auth.users where lower(email) = lower(trim(p_email));
  perform app.need(u is not null, 'Email belum ada di Authentication > Users');
  insert into public.profiles(id, name, email, role) values (u, p_name, lower(trim(p_email)), 'pemilik')
  on conflict (id) do update set role = 'pemilik', outlet_id = null, active = true, name = excluded.name;
  return 'Selesai. ' || p_email || ' sekarang pemilik.';
end $$;

create function public.buat_undangan(p_email text, p_name text, p_role text, p_outlet text) returns text language plpgsql security definer set search_path = '' as $$
declare k text := upper(substr(replace(gen_random_uuid()::text,'-',''),1,10));
begin
  perform app.need(app.role() = 'pemilik', 'Hanya pemilik yang bisa mengundang.');
  perform app.need(trim(p_email) ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$', 'Email tidak valid.');
  perform app.need(not exists (select 1 from auth.users where lower(email) = lower(trim(p_email))), 'Email ini sudah punya akun.');
  delete from public.invitations where lower(email) = lower(trim(p_email)) and used_at is null;
  insert into public.invitations(email, name, role, outlet_id, code) values (lower(trim(p_email)), trim(p_name), p_role, case when p_role = 'pemilik' then null else p_outlet end, k);
  return k;
end $$;

create function public.atur_pengguna(p_id uuid, p_name text, p_role text, p_outlet text, p_active boolean) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform app.need(app.role() = 'pemilik', 'Hanya pemilik yang bisa mengubah pengguna.');
  perform app.need(p_id <> auth.uid(), 'Anda tidak bisa mengubah akses Anda sendiri.');
  update public.profiles set name = trim(p_name), role = p_role, outlet_id = case when p_role = 'pemilik' then null else p_outlet end, active = p_active where id = p_id;
end $$;

-- ---------- produk dan stok ----------
create function public.simpan_produk(p jsonb) returns uuid language plpgsql security definer set search_path = '' as $$
declare v uuid := coalesce((p->>'id')::uuid, gen_random_uuid());
begin
  perform app.need(app.is_boss(), 'Kasir tidak bisa mengubah produk.');
  insert into public.products(id, name, code, unit, sell, lead_days, cover_days, active)
  values (v, trim(p->>'name'), trim(coalesce(p->>'code','')), p->>'unit', coalesce((p->>'sell')::numeric,0), coalesce((p->>'lead')::int,2), coalesce((p->>'cover')::int,7), coalesce((p->>'active')::boolean,true))
  on conflict (id) do update set name = excluded.name, code = excluded.code, unit = excluded.unit, sell = excluded.sell,
    lead_days = excluded.lead_days, cover_days = excluded.cover_days, active = excluded.active, updated_at = now();
  insert into public.product_costs(product_id, buy) values (v, coalesce((p->>'buy')::numeric,0))
  on conflict (product_id) do update set buy = excluded.buy, updated_at = now() where public.product_costs.buy <> excluded.buy;
  return v;
exception when unique_violation then raise exception 'Nama atau barcode produk ini sudah dipakai.' using errcode = 'P0001';
end $$;

create function public.catat_stok(p jsonb) returns uuid language plpgsql security definer set search_path = '' as $$
declare v uuid := coalesce((p->>'id')::uuid, gen_random_uuid()); o text := p->>'outlet'; b numeric := (p->>'buy')::numeric;
begin
  perform app.need(app.is_boss() and o in (select app.my_outlets()), 'Anda tidak punya akses stok toko ini.');
  perform app.need((p->>'date')::date <= app.today(o), 'Tanggal tidak boleh di masa depan.');
  if (select unit from public.products where id = (p->>'pid')::uuid) = 'pcs' then
    perform app.need((p->>'qty')::numeric % 1 = 0, 'Jumlah harus bilangan bulat.'); end if;
  insert into public.stock_moves(id, type, outlet_id, to_outlet, product_id, qty, buy, moved_on, expires_on)
  values (v, p->>'type', o, case when p->>'type' = 'pindah' then p->>'to' end, (p->>'pid')::uuid, (p->>'qty')::numeric, b, (p->>'date')::date, (p->>'exp')::date)
  on conflict (id) do nothing;
  if p->>'type' = 'masuk' and b > 0 then
    insert into public.product_costs(product_id, buy) values ((p->>'pid')::uuid, b)
    on conflict (product_id) do update set buy = excluded.buy, updated_at = now() where public.product_costs.buy <> excluded.buy;
  end if;
  return v;
end $$;

-- stok = opname terakhir + barang masuk/pindah - susut - terjual setelah opname itu
create function app.stok() returns table(o text, p uuid, s numeric, h boolean, e jsonb) language sql stable security definer set search_path = '' set jit = off as $$
with mine as materialized (select app.my_outlets() as id),
op as (select distinct on (m.outlet_id, m.product_id) m.outlet_id o, m.product_id p, m.qty, m.moved_on d, m.created_at c
       from public.stock_moves m join mine on mine.id = m.outlet_id where m.type = 'opname' order by m.outlet_id, m.product_id, m.moved_on desc, m.created_at desc),
mv as (select m.outlet_id o, m.product_id p, case when m.type in ('susut','pindah') then -m.qty else m.qty end q, m.moved_on d, m.created_at c, m.expires_on x, m.type t
       from public.stock_moves m join mine on mine.id = m.outlet_id where m.type <> 'opname'
       union all select m.to_outlet, m.product_id, m.qty, m.moved_on, m.created_at, null, 'terima' from public.stock_moves m join mine on mine.id = m.to_outlet where m.type = 'pindah'),
pos as (select distinct d.outlet_id o, d.day d from public.daily_sales d join mine on mine.id = d.outlet_id where d.qty > 0),
jual as (select d.outlet_id o, d.product_id p, sum(d.qty) q from public.daily_sales d join mine on mine.id = d.outlet_id
         left join op on op.o = d.outlet_id and op.p = d.product_id where op.d is null or d.day > op.d group by 1,2
         union all -- hari opname: hanya yang terjual setelah jam opname
         select op.o, op.p, sum(i.qty) from op join public.sales s on s.outlet_id = op.o and s.business_date = op.d and s.voided_at is null and s.sold_at > op.c
         join public.sale_items i on i.sale_id = s.id and i.product_id = op.p group by 1,2
         union all
         select i.outlet_id, i.product_id, sum(i.qty) from public.imported_sales i join mine on mine.id = i.outlet_id
         left join op on op.o = i.outlet_id and op.p = i.product_id
         where (op.d is null or i.day > op.d) and not exists (select 1 from pos where pos.o = i.outlet_id and pos.d = i.day) group by 1,2),
gerak as (select mv.o, mv.p, sum(mv.q) filter (where op.d is null or mv.d > op.d or (mv.d = op.d and mv.c > op.c)) q from mv left join op on op.o = mv.o and op.p = mv.p group by 1,2),
kunci as (select o,p from op union select o,p from mv union select o,p from jual),
tot as (select k.o, k.p, coalesce(op.qty,0) + coalesce(g.q,0) - coalesce((select sum(j.q) from jual j where j.o = k.o and j.p = k.p),0) s, (op.o is not null or g.o is not null) h
        from kunci k left join op using (o,p) left join gerak g using (o,p)),
batch as (select mv.o, mv.p, mv.x, mv.q, coalesce(sum(mv.q) over (partition by mv.o, mv.p order by mv.d desc, mv.c desc rows between unbounded preceding and 1 preceding),0) sebelum from mv where mv.t = 'masuk')
select tot.o, tot.p, tot.s, tot.h,
  coalesce((select jsonb_agg(jsonb_build_object('q', least(b.q, tot.s - b.sebelum), 'd', b.x) order by b.x) from batch b
            where b.o = tot.o and b.p = tot.p and b.x is not null and b.x <= current_date + 7 and tot.s - b.sebelum > 0), '[]'::jsonb)
from tot $$;

-- ---------- kasir ----------
create function app.rekap(p_sale uuid, arah int) returns void language sql security definer set search_path = '' as $$
  insert into public.daily_sales as d (outlet_id, day, product_id, qty, net, cost, qty_nocost)
  select s.outlet_id, s.business_date, i.product_id, arah*sum(i.qty), arah*sum(i.net), arah*sum(i.qty*c.cost), arah*sum(case when c.cost = 0 then i.qty else 0 end)
  from public.sales s join public.sale_items i on i.sale_id = s.id join public.sale_item_costs c on c.item_id = i.id
  where s.id = p_sale group by 1,2,3 order by 3
  on conflict (outlet_id, day, product_id) do update set qty = d.qty + excluded.qty, net = d.net + excluded.net, cost = d.cost + excluded.cost, qty_nocost = d.qty_nocost + excluded.qty_nocost $$;

create function public.buka_shift(p_id uuid, p_outlet text, p_cash numeric) returns uuid language plpgsql security definer set search_path = '' as $$
begin
  perform app.need(p_outlet in (select app.my_outlets()), 'Anda tidak punya akses ke toko ini.');
  if exists (select 1 from public.shifts where id = p_id and cashier_id = auth.uid()) then return p_id; end if;
  insert into public.shifts(id, outlet_id, cashier_id, cashier_name, opening_cash)
  select p_id, p_outlet, id, name, p_cash from public.profiles where id = auth.uid();
  return p_id;
exception when unique_violation then raise exception 'Toko ini sudah punya shift yang buka. Muat ulang halaman.' using errcode = 'P0001';
end $$;

-- Total selalu dihitung ulang di server. Transaksi yang janggal tetap dicatat (uangnya sudah diterima), tetapi ditandai.
create function public.catat_penjualan(p jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v uuid := (p->>'id')::uuid; sh public.shifts; ou public.outlets; it jsonb; pr public.products; f text[] := '{}';
  t timestamptz := (p->>'at')::timestamptz; sub numeric := 0; d numeric := coalesce((p->>'disc')::numeric,0); tot numeric; m text := p->>'pay';
  q numeric; h numeric; l numeric; n numeric; sisa numeric; i int := 0; jml int := jsonb_array_length(p->'items'); iid uuid;
begin
  select * into sh from public.shifts where id = (p->>'shift')::uuid;
  perform app.need(sh.id is not null and sh.outlet_id in (select app.my_outlets()), 'Shift tidak ditemukan atau bukan toko Anda.');
  if exists (select 1 from public.sales where id = v) then return jsonb_build_object('ok', true, 'sudah', true); end if;
  select * into ou from public.outlets where id = sh.outlet_id;
  perform app.need(jml between 1 and 200, 'Transaksi tidak punya barang.');
  if t > now() + interval '2 minutes' or t < sh.opened_at - interval '2 minutes' then t := greatest(least(t, now()), sh.opened_at); f := array_append(f, 'waktu'); end if;
  if sh.closed_at is not null then f := array_append(f, 'setelah_tutup'); end if;
  for it in select * from jsonb_array_elements(p->'items') loop
    q := (it->>'q')::numeric; h := (it->>'h')::numeric; l := (it->>'t')::numeric;
    select * into pr from public.products where id = (it->>'p')::uuid;
    perform app.need(pr.id is not null, 'Ada produk yang tidak dikenal.');
    perform app.need(q > 0 and q = round(q,3) and (pr.unit = 'kg' or q % 1 = 0), 'Jumlah barang tidak valid: ' || pr.name);
    perform app.need(h >= 0 and l >= 0 and abs(l - q*h) <= h*0.0005 + 1, 'Harga dan jumlah tidak cocok: ' || pr.name);
    if h <> pr.sell and not 'harga' = any(f) then f := array_append(f, 'harga'); end if;
    sub := sub + l;
  end loop;
  perform app.need(d >= 0 and d <= sub, 'Diskon tidak valid.');
  if app.role() = 'kasir' and d > sub * ou.max_disc_pct / 100 + 1 then f := array_append(f, 'diskon'); end if;
  tot := sub - d;
  perform app.need(m in ('Tunai','QRIS','Transfer','Kartu'), 'Cara bayar tidak dikenal.');
  perform app.need(m <> 'Tunai' or coalesce((p->>'cash')::numeric,0) >= tot, 'Uang diterima kurang dari total.');
  insert into public.sales(id, shift_id, outlet_id, cashier_id, no, sold_at, business_date, discount, total, pay_method, cash_received, flags)
  values (v, sh.id, sh.outlet_id, auth.uid(), left(coalesce(p->>'no',''),30), t, (t at time zone ou.tz)::date, d, tot, m, case when m = 'Tunai' then (p->>'cash')::numeric else 0 end, f)
  on conflict (id) do nothing;
  if not found then return jsonb_build_object('ok', true, 'sudah', true); end if;
  sisa := tot;
  for it in select * from jsonb_array_elements(p->'items') loop
    i := i + 1; l := (it->>'t')::numeric; n := case when i = jml then sisa when sub = 0 then 0 else round(l * tot / sub, 2) end; sisa := sisa - n;
    insert into public.sale_items(sale_id, outlet_id, product_id, qty, price, total, net)
    values (v, sh.outlet_id, (it->>'p')::uuid, (it->>'q')::numeric, (it->>'h')::numeric, l, n) returning id into iid;
    insert into public.sale_item_costs(item_id, outlet_id, cost) values (iid, sh.outlet_id, coalesce((select buy from public.product_costs where product_id = (it->>'p')::uuid),0));
  end loop;
  perform app.rekap(v, 1);
  if m = 'Tunai' then update public.shifts set expected_cash = expected_cash + tot where id = sh.id and closed_at is not null; end if;
  return jsonb_build_object('ok', true, 'total', tot, 'flags', to_jsonb(f));
end $$;

create function public.batal_penjualan(p_id uuid, p_reason text) returns void language plpgsql security definer set search_path = '' as $$
declare s public.sales; buka boolean;
begin
  select * into s from public.sales where id = p_id for update;
  perform app.need(s.id is not null and s.outlet_id in (select app.my_outlets()), 'Transaksi tidak ditemukan.');
  if s.voided_at is not null then return; end if;
  select closed_at is null into buka from public.shifts where id = s.shift_id;
  perform app.need(app.is_boss() or (buka and s.cashier_id = auth.uid()), 'Transaksi ini hanya bisa dibatalkan manajer atau pemilik.');
  perform app.need(length(trim(coalesce(p_reason,''))) >= 3, 'Isi alasan pembatalan.');
  update public.sales set void_reason = trim(p_reason), voided_at = now(), voided_by = auth.uid() where id = p_id;
  perform app.rekap(p_id, -1);
end $$;

create function public.kas_keluar(p_id uuid, p_shift uuid, p_amount numeric, p_note text) returns void language plpgsql security definer set search_path = '' as $$
declare sh public.shifts;
begin
  select * into sh from public.shifts where id = p_shift for share;
  perform app.need(sh.id is not null and sh.outlet_id in (select app.my_outlets()), 'Shift tidak ditemukan.');
  if exists (select 1 from public.expenses where id = p_id) then return; end if;
  perform app.need(sh.closed_at is null, 'Shift sudah ditutup.');
  perform app.need(p_amount > 0 and length(trim(coalesce(p_note,''))) > 0, 'Isi jumlah dan keperluannya.');
  insert into public.expenses(id, outlet_id, day, category, amount, note, shift_id) values (p_id, sh.outlet_id, app.today(sh.outlet_id), 'Kas kecil', p_amount, trim(p_note), sh.id);
end $$;

create function app.keluar_shift(s uuid) returns numeric language sql stable security definer set search_path = '' as $$
select coalesce(sum(amount),0) from public.expenses where shift_id = s and outlet_id in (select app.my_outlets()) $$;

create function app.kas_seharusnya(s uuid) returns numeric language sql stable security definer set search_path = '' as $$
select sh.opening_cash + coalesce((select sum(total) from public.sales where shift_id = s and pay_method = 'Tunai' and voided_at is null),0)
  - coalesce((select sum(amount) from public.expenses where shift_id = s),0) from public.shifts sh where sh.id = s and sh.outlet_id in (select app.my_outlets()) $$;

create function public.tutup_shift(p_id uuid, p_count numeric) returns jsonb language plpgsql security definer set search_path = '' as $$
declare sh public.shifts; e numeric;
begin
  select * into sh from public.shifts where id = p_id for update;
  perform app.need(sh.id is not null and sh.outlet_id in (select app.my_outlets()), 'Shift tidak ditemukan.');
  perform app.need(app.is_boss() or sh.cashier_id = auth.uid(), 'Shift ini milik kasir lain.');
  if sh.closed_at is not null then return jsonb_build_object('exp', sh.expected_cash, 'count', sh.counted_cash); end if;
  perform app.need(p_count >= 0, 'Isi jumlah uang di laci.');
  e := app.kas_seharusnya(p_id);
  update public.shifts set closed_at = now(), counted_cash = p_count, expected_cash = e where id = p_id;
  return jsonb_build_object('exp', e, 'count', p_count);
end $$;

-- ---------- impor dari kasir lama ----------
create function public.impor_penjualan(p jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare o text := p->>'outlet'; x jsonb; hari date; n int := 0; lewat int := 0;
begin
  perform app.need(app.is_boss() and o in (select app.my_outlets()), 'Anda tidak punya akses ke toko ini.');
  for x in select * from jsonb_array_elements(coalesce(p->'products','[]')) loop
    insert into public.products(id, name, unit, sell) values ((x->>'id')::uuid, trim(x->>'name'), x->>'unit', greatest(0,(x->>'sell')::numeric)) on conflict (id) do nothing;
    insert into public.product_costs(product_id, buy) values ((x->>'id')::uuid, 0) on conflict do nothing;
  end loop;
  for x in select * from jsonb_array_elements(p->'days') loop
    hari := (x->>'date')::date;
    perform app.need(hari <= app.today(o), 'Ada tanggal di masa depan.');
    if exists (select 1 from public.sales where outlet_id = o and business_date = hari and voided_at is null) then lewat := lewat + 1; continue; end if;
    delete from public.imported_sales where outlet_id = o and day = hari;
    insert into public.imported_sales(outlet_id, day, product_id, qty, total, cost)
    select o, hari, (r->>'p')::uuid, (r->>'q')::numeric, (r->>'t')::numeric, coalesce((select buy from public.product_costs c where c.product_id = (r->>'p')::uuid),0) from jsonb_array_elements(x->'rows') r;
    n := n + 1;
  end loop;
  return jsonb_build_object('hari', n, 'dilewati', lewat);
exception when unique_violation then raise exception 'Ada produk dengan nama yang sama. Muat ulang halaman lalu periksa data lagi.' using errcode = 'P0001';
end $$;

-- ---------- semua data untuk layar, disaring RLS sesuai peran ----------
create function public.muat_data() returns jsonb language plpgsql stable security invoker set search_path = '' set jit = off as $$
declare r text := app.role(); u uuid := auth.uid(); j jsonb; dari date := current_date - 190; b boolean := app.is_boss();
begin
  if r is null then return jsonb_build_object('me', null); end if;
  j := jsonb_build_object(
    'me', (select jsonb_build_object('id', id, 'name', name, 'role', role, 'outlet', outlet_id) from public.profiles where id = u),
    'outlets', (select jsonb_agg(jsonb_build_object('id', id, 'name', name, 'address', address, 'phone', phone, 'note', receipt_note, 'disc', max_disc_pct, 'tz', tz) order by sort, name) from public.outlets where id in (select app.my_outlets())),
    'products', (select coalesce(jsonb_object_agg(p.id, jsonb_build_object('name', p.name, 'code', p.code, 'unit', p.unit, 'sell', p.sell, 'lead', p.lead_days, 'cover', p.cover_days, 'off', not p.active, 'buy', c.buy)), '{}') from public.products p left join public.product_costs c on c.product_id = p.id),
    'stok', (select coalesce(jsonb_agg(jsonb_build_object('o', o, 'p', p, 's', s, 'h', h, 'e', e)), '[]') from app.stok()),
    'shifts', (select coalesce(jsonb_object_agg(s.id, jsonb_build_object('outlet', s.outlet_id, 'by', s.cashier_name, 'user', s.cashier_id, 'start', s.opened_at, 'end', s.closed_at, 'modal', s.opening_cash, 'count', s.counted_cash, 'exp', s.expected_cash,
        'out', app.keluar_shift(s.id),
        'm', (select coalesce(jsonb_object_agg(k.pay_method, k.t), '{}') from (select pay_method, sum(total) t from public.sales x where x.shift_id = s.id and voided_at is null group by 1) k),
        'n', (select count(*) from public.sales x where x.shift_id = s.id and voided_at is null), 'v', (select count(*) from public.sales x where x.shift_id = s.id and voided_at is not null),
        't', case when s.closed_at is null then (select coalesce(jsonb_object_agg(x.id, jsonb_build_object('no', x.no, 'at', x.sold_at, 'disc', x.discount, 'pay', x.pay_method, 'cash', x.cash_received, 'void', x.void_reason, 'user', x.cashier_id,
             'items', (select jsonb_agg(jsonb_build_object('p', i.product_id, 'q', i.qty, 'h', i.price, 't', i.total)) from public.sale_items i where i.sale_id = x.id))), '{}') from public.sales x where x.shift_id = s.id) end)), '{}')
      from public.shifts s where s.closed_at is null or (s.closed_at > now() - interval '45 days' and (b or s.cashier_id = u))));
  if not b then return j; end if;
  return j || jsonb_build_object(
    'sales', (select coalesce(jsonb_agg(jsonb_build_object('outlet', o, 'date', d, 'pos', pos, 'rows', rows)), '[]') from (
        select o, d, bool_or(pos) pos, jsonb_agg(jsonb_build_object('p', p, 'q', q, 't', t, 'h', h, 'z', z)) rows from (
          select d.outlet_id o, d.day d, true pos, d.product_id p, d.qty q, d.net t, d.cost + d.qty_nocost * coalesce(pc.buy,0) h, d.qty_nocost > 0 and coalesce(pc.buy,0) = 0 z
          from public.daily_sales d left join public.product_costs pc on pc.product_id = d.product_id where d.day >= dari and d.qty > 0
          union all
          select m.outlet_id, m.day, false, m.product_id, m.qty, m.total, m.qty * coalesce(nullif(m.cost,0), c.buy, 0), coalesce(nullif(m.cost,0), c.buy, 0) = 0
          from public.imported_sales m left join public.product_costs c on c.product_id = m.product_id
          where m.day >= dari and not exists (select 1 from public.daily_sales s where s.outlet_id = m.outlet_id and s.day = m.day and s.qty > 0)) a group by o, d) g),
    'jam', (select coalesce(jsonb_agg(jsonb_build_object('o', o, 'h', h, 't', t)), '[]') from (select s.outlet_id o, extract(hour from s.sold_at at time zone ot.tz)::int h, sum(s.total) t from public.sales s join public.outlets ot on ot.id = s.outlet_id
        where s.voided_at is null and s.business_date = (now() at time zone ot.tz)::date group by 1,2) q),
    'periksa', (select coalesce(jsonb_agg(jsonb_build_object('no', no, 'o', outlet_id, 'at', sold_at, 'total', total, 'flags', flags) order by sold_at desc), '[]') from (select * from public.sales where flags <> '{}' and voided_at is null and business_date >= current_date - 14 order by sold_at desc limit 50) q),
    'costs', (select coalesce(jsonb_object_agg(id, jsonb_build_object('outlet', coalesce(outlet_id,'pusat'), 'date', day, 'cat', category, 'amount', amount, 'note', note, 'shift', shift_id)), '{}') from public.expenses where day >= dari),
    'staff', (select coalesce(jsonb_object_agg(id, jsonb_build_object('name', name, 'outlet', outlet_id, 'role', job)), '{}') from public.employees where active),
    'att', (select coalesce(jsonb_object_agg(day, jsonb_build_object('m', m)), '{}') from (select day, jsonb_object_agg(employee_id, jsonb_build_object('s', status)) m from public.attendance where day >= dari group by day) q),
    'reviews', (select coalesce(jsonb_object_agg(employee_id || '_' || month, jsonb_build_object('layanan', layanan, 'kerja', kerja, 'tim', tim, 'inisiatif', inisiatif)), '{}') from public.reviews),
    'targets', (select coalesce(jsonb_object_agg(outlet_id, jsonb_build_object('v', monthly)), '{}') from public.targets),
    'users', (select coalesce(jsonb_object_agg(id, jsonb_build_object('name', name, 'email', email, 'role', role, 'outlet', outlet_id, 'active', active)), '{}') from public.profiles),
    'undangan', (select coalesce(jsonb_agg(jsonb_build_object('email', email, 'name', name, 'role', role, 'outlet', outlet_id, 'code', code, 'exp', expires_at)), '[]') from public.invitations where used_at is null and expires_at > now()));
end $$;

-- ---------- izin fungsi ----------
revoke all on all functions in schema app from public;
revoke all on all functions in schema public from public, anon;
grant usage on schema app to authenticated;
grant execute on function app.role(), app.my_outlets(), app.is_boss(), app.stok(), app.keluar_shift(uuid) to authenticated;
grant execute on function public.buat_undangan(text,text,text,text), public.atur_pengguna(uuid,text,text,text,boolean), public.simpan_produk(jsonb), public.catat_stok(jsonb),
  public.buka_shift(uuid,text,numeric), public.catat_penjualan(jsonb), public.batal_penjualan(uuid,text), public.kas_keluar(uuid,uuid,numeric,text), public.tutup_shift(uuid,numeric),
  public.impor_penjualan(jsonb), public.muat_data() to authenticated;

-- ---------- toko ----------
insert into public.outlets(id, name, sort) values
  ('kingcow','Kingcow',1), ('asrori1','Bu Asrori 1',2), ('asrori2','Bu Asrori 2',3), ('kingfish','Kingfish',4), ('suka','Suka Suka Space',5);

commit;
