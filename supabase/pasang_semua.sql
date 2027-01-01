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
-- =====================================================================
-- Kingco super app: fitur tambahan
-- WIB, hasil potong, absensi GPS + selfie, penggajian + kasbon, QRIS otomatis
-- Jalankan SATU KALI setelah 01_skema.sql (juga untuk yang sudah memasang versi pertama).
-- =====================================================================
begin;

-- ---------- zona waktu WIB ----------
alter table public.outlets alter column tz set default 'Asia/Jakarta';
update public.outlets set tz = 'Asia/Jakarta' where tz = 'Asia/Jayapura';

-- ---------- lokasi toko dan QRIS ----------
alter table public.outlets
  add column lat double precision check (lat between -90 and 90),
  add column lng double precision check (lng between -180 and 180),
  add column radius_m int not null default 100 check (radius_m between 20 and 2000),
  add column qris_auto boolean not null default false;
grant update (lat, lng, radius_m, qris_auto) on public.outlets to authenticated;

-- ---------- peran baru: staf (hanya absen dan slip gaji) ----------
alter table public.profiles drop constraint profiles_role_check, add constraint profiles_role_check check (role in ('pemilik','manajer','kasir','staf'));
alter table public.invitations drop constraint invitations_role_check, add constraint invitations_role_check check (role in ('pemilik','manajer','kasir','staf'));

create or replace function app.my_outlets() returns setof text language sql stable security definer set search_path = '' as
$$ select o.id from public.outlets o join public.profiles p on p.id = auth.uid() and p.active
   where p.role = 'pemilik' or (p.role in ('manajer','kasir') and p.outlet_id = o.id) $$;

-- ---------- pegawai terhubung ke akun ----------
alter table public.employees
  add column user_id uuid unique references public.profiles(id) on delete set null,
  add column start_time time;                              -- jam masuk; kosong = tidak pernah dihitung telat
revoke insert, update on public.employees from authenticated;
grant insert (id, name, outlet_id, job, active, start_time), update (name, outlet_id, job, active, start_time) on public.employees to authenticated;
create policy sendiri on public.employees for select to authenticated using (user_id = (select auth.uid()) and (select app.role()) is not null);

create function public.tautkan_akun(p_employee uuid, p_user uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform app.need(app.role() = 'pemilik', 'Hanya pemilik yang bisa menghubungkan akun.');
  update public.employees set user_id = null where user_id = p_user and id <> p_employee;
  update public.employees set user_id = p_user where id = p_employee;
end $$;

create or replace function app.pengguna_baru() returns trigger language plpgsql security definer set search_path = '' as $$
declare k text := upper(trim(coalesce(new.raw_user_meta_data->>'kode',''))); u public.invitations; e uuid;
begin
  if k = '' then return new; end if;
  select * into u from public.invitations where lower(email) = lower(new.email) and code = k and used_at is null and expires_at > now() for update;
  if not found then raise exception 'KODE_UNDANGAN_SALAH'; end if;
  insert into public.profiles(id, name, email, role, outlet_id) values (new.id, u.name, lower(new.email), u.role, u.outlet_id);
  update public.invitations set used_at = now() where id = u.id;
  if u.role <> 'pemilik' then                               -- pakai data pegawai bernama sama di toko itu, atau buat baru
    select id into e from public.employees where active and user_id is null and outlet_id = u.outlet_id and lower(trim(name)) = lower(trim(u.name)) limit 1;
    if e is null then insert into public.employees(name, outlet_id, job, user_id) values (u.name, u.outlet_id, initcap(u.role), new.id);
    else update public.employees set user_id = new.id where id = e; end if;
  end if;
  return new;
end $$;

-- ---------- absensi GPS + selfie ----------
alter table public.attendance
  add column in_at timestamptz, add column out_at timestamptz,
  add column in_dist int, add column out_dist int;          -- meter dari toko; kosong = lokasi toko belum diatur

drop policy semua on public.attendance;
create policy baca on public.attendance for select to authenticated using (employee_id in (select id from public.employees));
create policy tambah on public.attendance for insert to authenticated with check ((select app.is_boss()) and marked_by = (select auth.uid()) and employee_id in (select id from public.employees where outlet_id in (select app.my_outlets())));
create policy ubah on public.attendance for update to authenticated using ((select app.is_boss()) and employee_id in (select id from public.employees where outlet_id in (select app.my_outlets())))
  with check ((select app.is_boss()) and marked_by = (select auth.uid()) and employee_id in (select id from public.employees where outlet_id in (select app.my_outlets())));
revoke insert, update on public.attendance from authenticated;
grant insert (day, employee_id, status, marked_by), update (day, employee_id, status, marked_by) on public.attendance to authenticated;
drop policy semua on public.reviews;
create policy semua on public.reviews for all to authenticated using ((select app.is_boss()) and employee_id in (select id from public.employees where outlet_id in (select app.my_outlets())))
  with check ((select app.is_boss()) and marked_by = (select auth.uid()) and employee_id in (select id from public.employees where outlet_id in (select app.my_outlets())));

create table public.attendance_photos (                     -- otomatis dihapus setelah 60 hari
  day date not null, employee_id uuid not null references public.employees(id) on delete cascade,
  kind text not null check (kind in ('masuk','pulang')),
  photo text not null check (length(photo) between 500 and 150000),
  primary key (employee_id, day, kind)
);
alter table public.attendance_photos enable row level security;
revoke all on public.attendance_photos from anon, authenticated;
grant select on public.attendance_photos to authenticated;
create policy baca on public.attendance_photos for select to authenticated using (employee_id in (select id from public.employees));

create function app.jarak(a1 float8, o1 float8, a2 float8, o2 float8) returns int language sql immutable set search_path = '' as
$$ select round(12742000 * asin(least(1, sqrt(power(sin(radians(a2-a1)/2),2) + cos(radians(a1))*cos(radians(a2))*power(sin(radians(o2-o1)/2),2)))))::int $$;

create function public.absen(p jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare e public.employees; o public.outlets; h date; jam time; k text := p->>'kind'; d int; acc numeric := coalesce((p->>'acc')::numeric, 9999); st text; r public.attendance;
begin
  perform app.need(app.role() is not null, 'Akun tidak aktif.');
  select * into e from public.employees where user_id = auth.uid() and active;
  perform app.need(e.id is not null, 'Akun Anda belum dihubungkan ke data pegawai. Hubungi pemilik.');
  select * into o from public.outlets where id = e.outlet_id;
  perform app.need(k in ('masuk','pulang'), 'Jenis absen tidak dikenal.');
  perform app.need(coalesce(p->>'foto','') like '/9j/%', 'Foto selfie wajib diambil.');
  if o.lat is not null and o.lng is not null then
    perform app.need(p->>'lat' is not null and p->>'lng' is not null, 'Lokasi belum terbaca. Nyalakan GPS.');
    perform app.need(acc <= 150, 'Sinyal GPS belum akurat (' || round(acc) || ' m). Coba di dekat pintu atau jendela.');
    d := app.jarak(o.lat, o.lng, (p->>'lat')::float8, (p->>'lng')::float8);
    perform app.need(d <= o.radius_m + least(acc, 50), 'Anda ' || d || ' m dari toko. Absen hanya bisa di dalam ' || o.radius_m || ' m.');
  end if;
  h := (now() at time zone o.tz)::date; jam := (now() at time zone o.tz)::time;
  if k = 'masuk' then
    select * into r from public.attendance where employee_id = e.id and day = h;
    perform app.need(r.in_at is null, 'Anda sudah absen masuk hari ini.');
    st := case when e.start_time is not null and (jam - e.start_time) > interval '10 minutes' then 'T' else 'H' end;
    insert into public.attendance(day, employee_id, status, in_at, in_dist, marked_by) values (h, e.id, st, now(), d, auth.uid())
    on conflict (day, employee_id) do update set status = excluded.status, in_at = excluded.in_at, in_dist = excluded.in_dist, marked_by = excluded.marked_by, marked_at = now();
  else                                                       -- shift malam: cari absen masuk sampai 18 jam ke belakang
    select * into r from public.attendance where employee_id = e.id and in_at > now() - interval '18 hours' order by in_at desc limit 1;
    perform app.need(r.in_at is not null, 'Anda belum absen masuk.');
    perform app.need(r.out_at is null, 'Anda sudah absen pulang.');
    h := r.day; st := r.status;
    update public.attendance set out_at = now(), out_dist = d where employee_id = e.id and day = h;
  end if;
  insert into public.attendance_photos(day, employee_id, kind, photo) values (h, e.id, k, p->>'foto') on conflict (employee_id, day, kind) do update set photo = excluded.photo;
  delete from public.attendance_photos where day < current_date - 60;
  return jsonb_build_object('status', st, 'jarak', d);
end $$;

-- ---------- hasil potong ----------
create table public.cut_batches (
  id uuid primary key,
  outlet_id text not null references public.outlets(id),
  day date not null,
  product_id uuid not null references public.products(id),
  qty numeric(12,3) not null check (qty > 0),
  cost numeric(14,2) not null default 0,                     -- total modal bahan
  waste numeric(12,3),                                       -- susut dalam kg; kosong kalau hasilnya dihitung pcs
  note text not null default '',
  created_by uuid not null default auth.uid() references public.profiles(id),
  created_at timestamptz not null default now()
);
create index cut_batches_idx on public.cut_batches (outlet_id, day);
alter table public.cut_batches enable row level security;
revoke all on public.cut_batches from anon, authenticated;
grant select on public.cut_batches to authenticated;
create policy baca on public.cut_batches for select to authenticated using ((select app.is_boss()) and outlet_id in (select app.my_outlets()));
create trigger audit after delete on public.cut_batches for each row execute function app.audit();

alter table public.stock_moves add column batch_id uuid references public.cut_batches(id) on delete cascade;
alter table public.stock_moves drop constraint stock_moves_type_check, add constraint stock_moves_type_check check (type in ('masuk','opname','susut','pindah','potong_keluar','potong_hasil'));
create index stock_moves_batch_idx on public.stock_moves (batch_id) where batch_id is not null;

create or replace function app.stok() returns table(o text, p uuid, s numeric, h boolean, e jsonb) language sql stable security definer set search_path = '' set jit = off as $$
with mine as materialized (select app.my_outlets() as id),
op as (select distinct on (m.outlet_id, m.product_id) m.outlet_id o, m.product_id p, m.qty, m.moved_on d, m.created_at c
       from public.stock_moves m join mine on mine.id = m.outlet_id where m.type = 'opname' order by m.outlet_id, m.product_id, m.moved_on desc, m.created_at desc),
mv as (select m.outlet_id o, m.product_id p, case when m.type in ('susut','pindah','potong_keluar') then -m.qty else m.qty end q, m.moved_on d, m.created_at c, m.expires_on x, m.type t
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
batch as (select mv.o, mv.p, mv.x, mv.q, coalesce(sum(mv.q) over (partition by mv.o, mv.p order by mv.d desc, mv.c desc rows between unbounded preceding and 1 preceding),0) sebelum from mv where mv.t in ('masuk','potong_hasil'))
select tot.o, tot.p, tot.s, tot.h,
  coalesce((select jsonb_agg(jsonb_build_object('q', least(b.q, tot.s - b.sebelum), 'd', b.x) order by b.x) from batch b
            where b.o = tot.o and b.p = tot.p and b.x is not null and b.x <= current_date + 7 and tot.s - b.sebelum > 0), '[]'::jsonb)
from tot $$;

-- Modal bahan dibagi ke tiap potongan menurut nilai jualnya, jadi has dalam menanggung modal lebih besar daripada tulang.
create function public.catat_potong(p jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v uuid := (p->>'id')::uuid; o text := p->>'outlet'; h date := (p->>'date')::date; q numeric := (p->>'qty')::numeric; src public.products; pr public.products; x jsonb;
  modal numeric; bobot numeric := 0; kg numeric := 0; semua_kg boolean := true; ada_harga boolean; c numeric; buang numeric;
begin
  perform app.need(app.is_boss() and o in (select app.my_outlets()), 'Anda tidak punya akses stok toko ini.');
  if exists (select 1 from public.cut_batches where id = v) then return jsonb_build_object('ok', true); end if;
  perform app.need(h <= app.today(o), 'Tanggal tidak boleh di masa depan.');
  select * into src from public.products where id = (p->>'pid')::uuid;
  perform app.need(src.id is not null and q > 0 and (src.unit = 'kg' or q % 1 = 0), 'Isi bahan dan jumlahnya.');
  perform app.need(jsonb_array_length(p->'hasil') between 1 and 30, 'Isi minimal satu hasil potong.');
  perform app.need((select count(distinct r->>'p') from jsonb_array_elements(p->'hasil') r) = jsonb_array_length(p->'hasil'), 'Ada hasil potong yang ditulis dua kali.');
  select bool_and(z.sell > 0) into ada_harga from jsonb_array_elements(p->'hasil') r join public.products z on z.id = (r->>'p')::uuid;
  for x in select * from jsonb_array_elements(p->'hasil') loop
    select * into pr from public.products where id = (x->>'p')::uuid;
    perform app.need(pr.id is not null and pr.id <> src.id, 'Hasil potong harus produk yang berbeda dari bahannya.');
    perform app.need((x->>'q')::numeric > 0 and (pr.unit = 'kg' or (x->>'q')::numeric % 1 = 0), 'Jumlah hasil tidak valid: ' || pr.name);
    if pr.unit = 'kg' then kg := kg + (x->>'q')::numeric; else semua_kg := false; end if;
    bobot := bobot + (x->>'q')::numeric * case when ada_harga then pr.sell else 1 end;
  end loop;
  perform app.need(src.unit <> 'kg' or kg <= q, 'Berat hasil (' || kg || ' kg) melebihi berat bahan (' || q || ' kg).');
  buang := case when src.unit = 'kg' and semua_kg then q - kg end;
  modal := round(q * coalesce((select buy from public.product_costs where product_id = src.id), 0), 2);
  insert into public.cut_batches(id, outlet_id, day, product_id, qty, cost, waste, note) values (v, o, h, src.id, q, modal, buang, left(coalesce(p->>'note',''),200));
  insert into public.stock_moves(type, outlet_id, product_id, qty, moved_on, batch_id) values ('potong_keluar', o, src.id, q, h, v);
  for x in select * from jsonb_array_elements(p->'hasil') loop
    select * into pr from public.products where id = (x->>'p')::uuid;
    c := round(modal * case when ada_harga then pr.sell else 1 end / bobot, 2);
    insert into public.stock_moves(type, outlet_id, product_id, qty, buy, moved_on, expires_on, batch_id) values ('potong_hasil', o, pr.id, (x->>'q')::numeric, c, h, (p->>'exp')::date, v);
    if c > 0 then insert into public.product_costs(product_id, buy) values (pr.id, c) on conflict (product_id) do update set buy = excluded.buy, updated_at = now() where public.product_costs.buy <> excluded.buy; end if;
  end loop;
  return jsonb_build_object('ok', true, 'susut', buang);
end $$;

create function public.batal_potong(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform app.need(app.is_boss() and exists (select 1 from public.cut_batches where id = p_id and outlet_id in (select app.my_outlets())), 'Data potong tidak ditemukan.');
  delete from public.cut_batches where id = p_id;
end $$;

-- ---------- penggajian dan kasbon (hanya pemilik) ----------
create table public.employee_pay (
  employee_id uuid primary key references public.employees(id) on delete cascade,
  base numeric(14,2) not null default 0 check (base >= 0),              -- gaji pokok per bulan
  daily numeric(14,2) not null default 0 check (daily >= 0),            -- uang harian per hari hadir
  late_cut numeric(14,2) not null default 0 check (late_cut >= 0),      -- potongan per kali telat
  absent_cut numeric(14,2) not null default 0 check (absent_cut >= 0)   -- potongan per hari alpa
);
create table public.cash_advances (                                      -- positif = kasbon diberikan, negatif = dibayar tunai
  id uuid primary key, employee_id uuid not null references public.employees(id),
  day date not null, amount numeric(14,2) not null check (amount <> 0), note text not null default '',
  created_by uuid not null default auth.uid() references public.profiles(id), created_at timestamptz not null default now()
);
create table public.payslips (
  id uuid primary key, employee_id uuid not null references public.employees(id), outlet_id text not null references public.outlets(id),
  month text not null check (month ~ '^\d{4}-\d{2}$'),
  base numeric(14,2) not null, present_n int not null, daily_total numeric(14,2) not null, late_n int not null, late_total numeric(14,2) not null,
  absent_n int not null, absent_total numeric(14,2) not null, bonus numeric(14,2) not null check (bonus >= 0), other_cut numeric(14,2) not null check (other_cut >= 0),
  earned numeric(14,2) not null check (earned >= 0), advance_cut numeric(14,2) not null check (advance_cut >= 0), net numeric(14,2) not null check (net >= 0),
  note text not null default '', paid_at timestamptz not null default now(), paid_by uuid not null default auth.uid() references public.profiles(id),
  unique (employee_id, month)
);
do $$ declare t text; begin
  foreach t in array array['employee_pay','cash_advances','payslips'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy pemilik on public.%I for select to authenticated using ((select app.role()) = ''pemilik'')', t);
    execute format('create trigger audit after insert or update or delete on public.%I for each row execute function app.audit()', t);
  end loop;
end $$;
create policy sendiri on public.payslips for select to authenticated using (employee_id in (select id from public.employees where user_id = (select auth.uid())));
create policy tulis on public.employee_pay for insert to authenticated with check ((select app.role()) = 'pemilik');
create policy ubah on public.employee_pay for update to authenticated using ((select app.role()) = 'pemilik') with check ((select app.role()) = 'pemilik');
grant insert, update on public.employee_pay to authenticated;

-- gaji masuk pengeluaran sebagai satu angka per toko per bulan, supaya manajer tidak melihat gaji per orang
alter table public.expenses add column payroll_month text;
create unique index expenses_payroll_uq on public.expenses (outlet_id, payroll_month) where payroll_month is not null;
drop policy ubah on public.expenses; drop policy hapus on public.expenses;
create policy ubah on public.expenses for update to authenticated
  using (shift_id is null and payroll_month is null and ((select app.role()) = 'pemilik' or ((select app.is_boss()) and outlet_id in (select app.my_outlets()))))
  with check (shift_id is null and payroll_month is null and ((select app.role()) = 'pemilik' or ((select app.is_boss()) and outlet_id in (select app.my_outlets()))));
create policy hapus on public.expenses for delete to authenticated using (shift_id is null and payroll_month is null and ((select app.role()) = 'pemilik' or ((select app.is_boss()) and outlet_id in (select app.my_outlets()))));

create function app.sisa_kasbon(e uuid) returns numeric language sql stable security definer set search_path = '' as
$$ select coalesce((select sum(amount) from public.cash_advances where employee_id = e),0) - coalesce((select sum(advance_cut) from public.payslips where employee_id = e),0) $$;

create function app.biaya_gaji(o text, m text) returns void language plpgsql security definer set search_path = '' as $$
declare t numeric := (select coalesce(sum(earned),0) from public.payslips where outlet_id = o and month = m);
begin
  if t = 0 then delete from public.expenses where outlet_id = o and payroll_month = m;
  else insert into public.expenses(outlet_id, day, category, amount, note, payroll_month) values (o, least(((m || '-01')::date + interval '1 month - 1 day')::date, app.today(o)), 'Gaji', t, 'Penggajian ' || m, m)
    on conflict (outlet_id, payroll_month) where payroll_month is not null do update set amount = excluded.amount; end if;
end $$;

create function app.hitung_gaji(e uuid, m text) returns table(base numeric, n int, daily numeric, tn int, late numeric, an int, absent numeric) language sql stable security definer set search_path = '' as $$
  select coalesce(y.base,0), a.n, a.n * coalesce(y.daily,0), a.tn, a.tn * coalesce(y.late_cut,0), a.an, a.an * coalesce(y.absent_cut,0)
  from (select count(*) filter (where status in ('H','T'))::int n, count(*) filter (where status = 'T')::int tn, count(*) filter (where status = 'A')::int an
        from public.attendance where employee_id = e and day >= (m || '-01')::date and day < ((m || '-01')::date + interval '1 month')) a
  left join public.employee_pay y on y.employee_id = e $$;

create function public.daftar_gaji(p_month text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform app.need(app.role() = 'pemilik', 'Hanya pemilik yang bisa melihat gaji.');
  return (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'name', e.name, 'outlet', e.outlet_id, 'job', e.job, 'diatur', y.employee_id is not null,
      'base', g.base, 'n', g.n, 'daily', g.daily, 'tn', g.tn, 'late', g.late, 'an', g.an, 'absent', g.absent, 'kasbon', app.sisa_kasbon(e.id),
      'slip', (select to_jsonb(s) from public.payslips s where s.employee_id = e.id and s.month = p_month)) order by e.outlet_id, e.name), '[]')
    from public.employees e left join public.employee_pay y on y.employee_id = e.id cross join lateral app.hitung_gaji(e.id, p_month) g
    where e.active or exists (select 1 from public.payslips s where s.employee_id = e.id and s.month = p_month));
end $$;

create function public.catat_kasbon(p_id uuid, p_employee uuid, p_amount numeric, p_note text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform app.need(app.role() = 'pemilik', 'Hanya pemilik yang bisa mencatat kasbon.');
  if exists (select 1 from public.cash_advances where id = p_id) then return; end if;
  perform 1 from public.employees where id = p_employee for update;
  perform app.need(app.sisa_kasbon(p_employee) + p_amount >= 0, 'Pembayaran melebihi sisa kasbon.');
  insert into public.cash_advances(id, employee_id, day, amount, note) select p_id, id, app.today(outlet_id), p_amount, left(coalesce(p_note,''),200) from public.employees where id = p_employee;
end $$;

create function public.bayar_gaji(p jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare e public.employees; m text := p->>'month'; g record; b numeric := coalesce((p->>'bonus')::numeric,0); l numeric := coalesce((p->>'cut')::numeric,0); k numeric := coalesce((p->>'kasbon')::numeric,0); t numeric; s public.payslips;
begin
  perform app.need(app.role() = 'pemilik', 'Hanya pemilik yang bisa membayar gaji.');
  select * into e from public.employees where id = (p->>'employee')::uuid for update;
  perform app.need(e.id is not null, 'Pegawai tidak ditemukan.');
  perform app.need(m ~ '^\d{4}-\d{2}$' and (m || '-01')::date <= app.today(e.outlet_id), 'Bulan tidak valid.');
  perform app.need(not exists (select 1 from public.payslips where employee_id = e.id and month = m), 'Gaji bulan ini sudah dibayar.');
  select * into g from app.hitung_gaji(e.id, m);
  perform app.need(b >= 0 and l >= 0 and k >= 0, 'Angka tidak boleh minus.');
  t := g.base + g.daily + b - g.late - g.absent - l;
  perform app.need(t >= 0, 'Potongan lebih besar daripada gaji.');
  perform app.need(k <= app.sisa_kasbon(e.id), 'Potongan kasbon melebihi sisa kasbon.');
  perform app.need(k <= t, 'Potongan kasbon melebihi gaji yang diterima.');
  insert into public.payslips(id, employee_id, outlet_id, month, base, present_n, daily_total, late_n, late_total, absent_n, absent_total, bonus, other_cut, earned, advance_cut, net, note)
  values ((p->>'id')::uuid, e.id, e.outlet_id, m, g.base, g.n, g.daily, g.tn, g.late, g.an, g.absent, b, l, t, k, t - k, left(coalesce(p->>'note',''),200)) returning * into s;
  perform app.biaya_gaji(e.outlet_id, m);
  return to_jsonb(s);
end $$;

create function public.batal_gaji(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare s public.payslips;
begin
  perform app.need(app.role() = 'pemilik', 'Hanya pemilik yang bisa membatalkan gaji.');
  delete from public.payslips where id = p_id returning * into s;
  if s.id is not null then perform app.biaya_gaji(s.outlet_id, s.month); end if;
end $$;

-- ---------- QRIS otomatis ----------
create table public.qris_payments (
  id uuid primary key,                                       -- sama dengan id penjualan dan order_id di Midtrans
  outlet_id text not null references public.outlets(id), shift_id uuid not null references public.shifts(id),
  user_id uuid not null references public.profiles(id),
  amount numeric(14,2) not null check (amount > 0), payload jsonb not null,
  status text not null default 'menunggu' check (status in ('menunggu','lunas','batal','kedaluwarsa','gagal')),
  qr text, ref text, note text, expires_at timestamptz, created_at timestamptz not null default now(), paid_at timestamptz
);
create index qris_payments_idx on public.qris_payments (outlet_id, created_at desc);
alter table public.qris_payments enable row level security;
revoke all on public.qris_payments from anon, authenticated;
grant select on public.qris_payments to authenticated;
create policy baca on public.qris_payments for select to authenticated using (outlet_id in (select app.my_outlets()));
alter table public.sales add column qris_ref text;

-- QRIS yang dicatat manual di toko yang memakai QRIS otomatis perlu dicocokkan pemilik
create function app.tanda_qris() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.pay_method = 'QRIS' and coalesce(current_setting('app.qris', true),'') <> '1' and (select qris_auto from public.outlets where id = new.outlet_id) then new.flags := array_append(new.flags, 'qris_manual'); end if;
  return new;
end $$;
create trigger tanda_qris before insert on public.sales for each row execute function app.tanda_qris();

-- dipanggil kasir (lewat edge function) sebelum QR dibuat: transaksinya diperiksa persis seperti saat disimpan, lalu dibatalkan lagi
create function public.qris_mulai(p jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v uuid := (p->>'id')::uuid; sh public.shifts; q public.qris_payments; t numeric;
begin
  select * into sh from public.shifts where id = (p->>'shift')::uuid;
  perform app.need(sh.id is not null and sh.outlet_id in (select app.my_outlets()), 'Shift tidak ditemukan atau bukan toko Anda.');
  select * into q from public.qris_payments where id = v;
  if q.id is not null then return jsonb_build_object('amount', q.amount, 'qr', q.qr, 'exp', q.expires_at, 'status', q.status); end if;
  perform app.need(sh.closed_at is null, 'Shift sudah ditutup.');
  perform app.need((select qris_auto from public.outlets where id = sh.outlet_id), 'QRIS otomatis belum diaktifkan untuk toko ini.');
  perform app.need(p->>'pay' = 'QRIS', 'Cara bayar harus QRIS.');
  begin
    t := (public.catat_penjualan(p)->>'total')::numeric;
    raise exception 'uji' using errcode = 'KG001';
  exception when sqlstate 'KG001' then null; end;
  perform app.need(t >= 1 and t = round(t), 'Total QRIS harus rupiah bulat.');
  insert into public.qris_payments(id, outlet_id, shift_id, user_id, amount, payload) values (v, sh.outlet_id, sh.id, auth.uid(), t, p);
  return jsonb_build_object('amount', t);
end $$;

-- hanya untuk edge function (kunci rahasia)
create function public.qris_simpan(p_id uuid, p_qr text, p_ref text, p_exp timestamptz) returns void language sql security definer set search_path = '' as
$$ update public.qris_payments set qr = p_qr, ref = p_ref, expires_at = p_exp where id = p_id and status = 'menunggu' $$;

create function public.qris_hasil(p_id uuid, p_status text, p_amount numeric, p_ref text) returns text language plpgsql security definer set search_path = '' as $$
declare q public.qris_payments; telat boolean;
begin
  select * into q from public.qris_payments where id = p_id for update;
  if q.id is null then return 'tidak_dikenal'; end if;
  if q.status = 'lunas' then return 'lunas'; end if;
  if p_status <> 'lunas' then
    if q.status = 'menunggu' then update public.qris_payments set status = p_status where id = p_id; return p_status; end if;
    return q.status;
  end if;
  if p_amount is distinct from q.amount then raise exception 'Jumlah pembayaran tidak sama dengan tagihan' using errcode = 'P0001'; end if;
  telat := q.status <> 'menunggu';
  update public.qris_payments set status = 'lunas', paid_at = now(), ref = coalesce(p_ref, ref) where id = p_id;
  begin                                                      -- penjualan dicatat atas nama kasir yang membuat QR
    perform set_config('request.jwt.claims', json_build_object('sub', q.user_id, 'role', 'authenticated')::text, true), set_config('app.qris', '1', true);
    perform public.catat_penjualan(q.payload);
    update public.sales set qris_ref = coalesce(p_ref, q.ref), flags = case when telat then array_append(flags, 'qris_setelah_batal') else flags end where id = p_id;
  exception when others then update public.qris_payments set note = 'Uang masuk, penjualan gagal dicatat: ' || sqlerrm where id = p_id; end;
  return 'lunas';
end $$;

-- ---------- data untuk layar ----------
alter function public.muat_data() rename to muat_dasar;
alter function public.muat_dasar() set schema app;

create function public.muat_data() returns jsonb language plpgsql stable security invoker set search_path = '' set jit = off as $$
declare j jsonb := app.muat_dasar(); r text := app.role(); u uuid := auth.uid(); e public.employees; b boolean := app.is_boss();
begin
  if r is null then return j; end if;
  select * into e from public.employees where user_id = u and active;
  j := j || jsonb_build_object(
    'outlets', (select jsonb_agg(jsonb_build_object('id', id, 'name', name, 'address', address, 'phone', phone, 'note', receipt_note, 'disc', max_disc_pct, 'tz', tz, 'lat', lat, 'lng', lng, 'radius', radius_m, 'qris', qris_auto) order by sort, name)
      from public.outlets where id in (select app.my_outlets()) or id = e.outlet_id),
    'absen', case when e.id is not null then jsonb_build_object('outlet', e.outlet_id, 'start', to_char(e.start_time,'HH24:MI'),
      'hari', (select coalesce(jsonb_agg(jsonb_build_object('d', day, 's', status, 'in', in_at, 'out', out_at) order by day desc), '[]') from public.attendance where employee_id = e.id and day > current_date - 45),
      'slip', (select coalesce(jsonb_agg(to_jsonb(s) order by month desc), '[]') from public.payslips s where s.employee_id = e.id)) end);
  if r = 'staf' then return j || jsonb_build_object('products', '{}'::jsonb); end if;
  if not b then return j; end if;
  j := j || jsonb_build_object(
    'staff', (select coalesce(jsonb_object_agg(id, jsonb_build_object('name', name, 'outlet', outlet_id, 'role', job, 'start', to_char(start_time,'HH24:MI'), 'user', user_id)), '{}') from public.employees where active and outlet_id in (select app.my_outlets())),
    'att', (select coalesce(jsonb_object_agg(day, jsonb_build_object('m', m)), '{}') from (select day, jsonb_object_agg(employee_id, jsonb_strip_nulls(jsonb_build_object('s', status, 'in', in_at, 'out', out_at, 'di', in_dist, 'do', out_dist))) m from public.attendance where day >= current_date - 190 group by day) q),
    'potong', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'o', c.outlet_id, 'd', c.day, 'p', c.product_id, 'q', c.qty, 'c', c.cost, 'w', c.waste, 'note', c.note,
      'hasil', (select jsonb_agg(jsonb_build_object('p', m.product_id, 'q', m.qty, 'c', m.buy)) from public.stock_moves m where m.batch_id = c.id and m.type = 'potong_hasil')) order by c.day desc, c.created_at desc), '[]') from public.cut_batches c where c.day > current_date - 90),
    'qrisMasalah', (select coalesce(jsonb_agg(jsonb_build_object('o', outlet_id, 'amount', amount, 'at', paid_at, 'note', note)), '[]') from public.qris_payments where status = 'lunas' and note is not null and created_at > now() - interval '30 days'),
    'costs', (select coalesce(jsonb_object_agg(id, jsonb_build_object('outlet', coalesce(outlet_id,'pusat'), 'date', day, 'cat', category, 'amount', amount, 'note', note, 'shift', shift_id, 'gaji', payroll_month)), '{}') from public.expenses where day >= current_date - 190));
  if r = 'pemilik' then j := j || jsonb_build_object('bayaran', (select coalesce(jsonb_object_agg(employee_id, jsonb_build_object('base', base, 'daily', daily, 'late', late_cut, 'absent', absent_cut)), '{}') from public.employee_pay)); end if;
  return j;
end $$;

-- ---------- izin ----------
revoke all on all functions in schema app from public;
grant execute on function app.muat_dasar() to authenticated;
revoke all on function public.muat_data(), public.tautkan_akun(uuid,uuid), public.absen(jsonb), public.catat_potong(jsonb), public.batal_potong(uuid), public.daftar_gaji(text), public.catat_kasbon(uuid,uuid,numeric,text),
  public.bayar_gaji(jsonb), public.batal_gaji(uuid), public.qris_mulai(jsonb), public.qris_simpan(uuid,text,text,timestamptz), public.qris_hasil(uuid,text,numeric,text) from public, anon, authenticated;
grant execute on function public.muat_data(), public.tautkan_akun(uuid,uuid), public.absen(jsonb), public.catat_potong(jsonb), public.batal_potong(uuid), public.daftar_gaji(text), public.catat_kasbon(uuid,uuid,numeric,text),
  public.bayar_gaji(jsonb), public.batal_gaji(uuid), public.qris_mulai(jsonb) to authenticated;
grant execute on function public.qris_simpan(uuid,text,text,timestamptz), public.qris_hasil(uuid,text,numeric,text) to service_role;
commit;

-- =====================================================================
-- Kingco super app: manajemen toko
-- Tambah, hapus atau tutup, dan buka lagi toko; data toko untuk halaman depan.
-- Jalankan setelah 02_fitur_tambahan.sql. Aman dijalankan lebih dari sekali, dan tidak mengubah data yang ada.
-- =====================================================================
begin;

-- ---------- data toko ----------
alter table public.outlets
  add column if not exists active boolean not null default true,        -- false = toko ditutup, riwayatnya tetap ada
  add column if not exists about text not null default '' check (length(about) <= 200),
  add column if not exists hours text not null default '' check (length(hours) <= 100),
  add column if not exists whatsapp text not null default '' check (whatsapp ~ '^(62[0-9]{8,13})?$'),
  add column if not exists maps_url text not null default '' check (maps_url ~ '^(https://[^[:space:]]+)?$' and length(maps_url) <= 500),
  add column if not exists is_public boolean not null default false;    -- true = tampil di halaman depan untuk umum
grant update (about, hours, whatsapp, maps_url, is_public) on public.outlets to authenticated;
drop trigger if exists audit on public.outlets;
create trigger audit after insert or update or delete on public.outlets for each row execute function app.audit();

-- ---------- toko yang ditutup tidak menerima shift, pegawai, atau pengguna baru ----------
create or replace function app.toko_buka() returns trigger language plpgsql security definer set search_path = '' as $$
declare n jsonb := to_jsonb(new); l jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) end; buka boolean;
begin
  if new.outlet_id is null or coalesce((n->>'active')::boolean, true) = false then return new; end if;
  if tg_op = 'UPDATE' and l->>'outlet_id' = n->>'outlet_id' and l->'active' is not distinct from n->'active' then return new; end if;
  select active into buka from public.outlets where id = new.outlet_id for share;
  perform app.need(coalesce(buka, true), 'Toko ini sudah ditutup. Pilih toko lain, atau buka lagi tokonya.');
  return new;
end $$;
do $$ declare t text; begin
  foreach t in array array['shifts','employees','profiles','invitations'] loop
    execute format('drop trigger if exists toko_buka on public.%I', t);
    execute format('create trigger toko_buka before insert %s on public.%I for each row execute function app.toko_buka()', case when t in ('employees','profiles') then 'or update' else '' end, t);
  end loop;
end $$;

-- ---------- tambah, hapus, buka lagi ----------
create or replace function app.nama_toko_bebas(p_name text, p_id text) returns void language plpgsql stable security definer set search_path = '' as $$
begin
  perform app.need(not exists (select 1 from public.outlets where active and id <> p_id and lower(trim(name)) = lower(trim(p_name))), 'Sudah ada toko bernama ' || trim(p_name) || '.');
end $$;

create or replace function public.tambah_toko(p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare n text := trim(coalesce(p->>'name','')); d text; i text; k int := 1;
begin
  perform app.need(app.role() = 'pemilik', 'Hanya pemilik yang bisa menambah toko.');
  perform app.need(length(n) between 2 and 60, 'Nama toko 2 sampai 60 huruf.');
  perform pg_advisory_xact_lock(hashtext('kingco.toko'));
  perform app.nama_toko_bebas(n, '');
  d := left(regexp_replace(lower(n), '[^a-z0-9]+', '', 'g'), 16); if length(d) < 2 then d := 'toko'; end if;
  i := d; while exists (select 1 from public.outlets where id = i) loop k := k + 1; i := d || k; end loop;
  insert into public.outlets(id, name, address, phone, receipt_note, max_disc_pct, lat, lng, radius_m, qris_auto, about, hours, whatsapp, maps_url, is_public, sort)
  values (i, n, coalesce(p->>'address',''), coalesce(p->>'phone',''), coalesce(p->>'receipt_note','Terima kasih'), coalesce((p->>'max_disc_pct')::numeric, 10),
    (p->>'lat')::double precision, (p->>'lng')::double precision, coalesce((p->>'radius_m')::int, 100), coalesce((p->>'qris_auto')::boolean, false),
    coalesce(p->>'about',''), coalesce(p->>'hours',''), coalesce(p->>'whatsapp',''), coalesce(p->>'maps_url',''), coalesce((p->>'is_public')::boolean, false),
    (select coalesce(max(sort),0) + 1 from public.outlets));
  return i;
end $$;

-- Belum pernah dipakai: dihapus permanen. Sudah punya riwayat: ditutup, supaya laporan lama tetap benar.
create or replace function public.hapus_toko(p_id text) returns text language plpgsql security definer set search_path = '' as $$
declare o public.outlets; e int; u int;
begin
  perform app.need(app.role() = 'pemilik', 'Hanya pemilik yang bisa menghapus toko.');
  perform pg_advisory_xact_lock(hashtext('kingco.toko'));
  select * into o from public.outlets where id = p_id for update;
  perform app.need(o.id is not null and o.active, 'Toko tidak ditemukan atau sudah ditutup.');
  perform app.need((select count(*) from public.outlets where active) > 1, 'Harus ada minimal satu toko yang buka.');
  perform app.need(not exists (select 1 from public.shifts where outlet_id = p_id and closed_at is null), 'Masih ada shift yang buka di toko ini. Tutup shiftnya dulu.');
  select count(*) into e from public.employees where outlet_id = p_id and active;
  select count(*) into u from public.profiles where outlet_id = p_id and active;
  perform app.need(e + u = 0, 'Masih ada ' || e || ' pegawai dan ' || u || ' pengguna aktif di toko ini. Pindahkan atau nonaktifkan dulu.');
  delete from public.invitations where outlet_id = p_id and used_at is null;
  begin
    delete from public.targets where outlet_id = p_id;
    delete from public.outlets where id = p_id;
    return 'dihapus';
  exception when foreign_key_violation then null; end;
  update public.outlets set active = false, is_public = false where id = p_id;
  return 'ditutup';
end $$;

create or replace function public.buka_toko(p_id text) returns void language plpgsql security definer set search_path = '' as $$
declare n text;
begin
  perform app.need(app.role() = 'pemilik', 'Hanya pemilik yang bisa membuka lagi toko.');
  perform pg_advisory_xact_lock(hashtext('kingco.toko'));
  select name into n from public.outlets where id = p_id for update;
  perform app.need(n is not null, 'Toko tidak ditemukan.');
  perform app.nama_toko_bebas(n, p_id);
  update public.outlets set active = true where id = p_id;
end $$;

-- ---------- halaman depan: hanya toko yang dinyalakan pemilik, tanpa data lain ----------
create or replace function public.toko_publik() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('nama', name, 'tentang', about, 'alamat', address, 'jam', hours, 'wa', whatsapp, 'peta', maps_url) order by sort, name), '[]')
  from public.outlets where active and is_public $$;

-- ---------- data untuk layar ----------
do $$ begin
  if to_regprocedure('app.muat_fitur()') is null then
    alter function public.muat_data() rename to muat_fitur;
    alter function public.muat_fitur() set schema app;
  end if;
end $$;
create or replace function public.muat_data() returns jsonb language plpgsql stable security invoker set search_path = '' set jit = off as $$
declare j jsonb := app.muat_fitur();
begin
  if jsonb_typeof(j->'outlets') is distinct from 'array' then return j; end if;
  return j || jsonb_build_object('outlets', (select jsonb_agg(x || jsonb_build_object('off', not o.active, 'about', o.about, 'hours', o.hours, 'wa', o.whatsapp, 'maps', o.maps_url, 'publik', o.is_public) order by o.sort, o.name)
    from jsonb_array_elements(j->'outlets') x join public.outlets o on o.id = x->>'id'));
end $$;

-- ---------- izin ----------
revoke all on function app.toko_buka(), app.nama_toko_bebas(text,text) from public;
grant execute on function app.muat_fitur() to authenticated;
revoke all on function public.muat_data(), public.tambah_toko(jsonb), public.hapus_toko(text), public.buka_toko(text), public.toko_publik() from public, anon, authenticated;
grant execute on function public.muat_data(), public.tambah_toko(jsonb), public.hapus_toko(text), public.buka_toko(text) to authenticated;
grant execute on function public.toko_publik() to anon, authenticated;
commit;
notify pgrst, 'reload schema';

-- =====================================================================
-- Kingco super app: menu Analitik
-- Rekap transaksi kasir per jam, cara bayar, kasir, toko, dan barang yang sering dibeli bersama.
-- Jalankan setelah 02_fitur_tambahan.sql. Aman dijalankan lebih dari sekali. Hanya membaca, tidak mengubah data.
-- =====================================================================
begin;
create or replace function public.analitik(p_from date, p_to date, p_outlet text default null, p_full boolean default true) returns jsonb
language plpgsql stable security definer set search_path = '' set jit = off as $$
declare o text[]; j jsonb;
begin
  perform app.need(app.is_boss(), 'Hanya pemilik dan manajer yang bisa melihat analitik.');
  perform app.need(p_from <= p_to and p_to - p_from <= 400, 'Rentang tanggal paling panjang 400 hari.');
  o := array(select x from app.my_outlets() x where p_outlet is null or x = p_outlet);
  perform app.need(cardinality(o) > 0, 'Anda tidak punya akses ke toko ini.');

  select jsonb_build_object(
    'n', count(*) filter (where voided_at is null), 't', coalesce(sum(total) filter (where voided_at is null), 0),
    'disc', coalesce(sum(discount) filter (where voided_at is null), 0), 'nd', count(*) filter (where voided_at is null and discount > 0),
    'v', count(*) filter (where voided_at is not null), 'vt', coalesce(sum(total) filter (where voided_at is not null), 0),
    'i', (select count(*) from public.sale_items i join public.sales s on s.id = i.sale_id where s.outlet_id = any(o) and s.business_date between p_from and p_to and s.voided_at is null))
  into j from public.sales where outlet_id = any(o) and business_date between p_from and p_to;

  j := j || jsonb_build_object(
    'hari', (select coalesce(jsonb_object_agg(d, n), '{}') from (select business_date d, count(*) n from public.sales where outlet_id = any(o) and business_date between p_from and p_to and voided_at is null group by 1) x),
    'toko', (select coalesce(jsonb_object_agg(outlet_id, jsonb_build_object('n', n, 't', t, 'v', v)), '{}') from (
      select outlet_id, count(*) filter (where voided_at is null) n, coalesce(sum(total) filter (where voided_at is null), 0) t, count(*) filter (where voided_at is not null) v
      from public.sales where outlet_id = any(o) and business_date between p_from and p_to group by 1) x));
  if not p_full then return j; end if;

  return j || jsonb_build_object(
    -- w: 0 = Minggu sampai 6 = Sabtu, menurut jam toko
    'jam', (select coalesce(jsonb_agg(jsonb_build_object('w', w, 'h', h, 'n', n, 't', t)), '[]') from (
      select extract(dow from s.business_date)::int w, extract(hour from s.sold_at at time zone ot.tz)::int h, count(*) n, sum(s.total) t
      from public.sales s join public.outlets ot on ot.id = s.outlet_id
      where s.outlet_id = any(o) and s.business_date between p_from and p_to and s.voided_at is null group by 1, 2) x),
    'bayar', (select coalesce(jsonb_agg(jsonb_build_object('k', pay_method, 'n', n, 't', t) order by t desc), '[]') from (
      select pay_method, count(*) n, sum(total) t from public.sales where outlet_id = any(o) and business_date between p_from and p_to and voided_at is null group by 1) x),
    'batal', (select coalesce(jsonb_agg(jsonb_build_object('r', r, 'n', n, 't', t) order by n desc, t desc), '[]') from (
      select coalesce(nullif(trim(void_reason), ''), 'Tanpa alasan') r, count(*) n, sum(total) t from public.sales
      where outlet_id = any(o) and business_date between p_from and p_to and voided_at is not null group by 1 order by 2 desc, 3 desc limit 8) x),
    'kasir', (select coalesce(jsonb_agg(jsonb_build_object('u', k.u, 'by', coalesce(p.name, k.by), 'n', k.n, 't', k.t, 'disc', k.disc, 'v', k.v, 'sh', coalesce(h.sh, 0), 'ss', coalesce(h.ss, 0), 'sel', coalesce(h.sel, 0)) order by k.t desc), '[]')
      from (select s.cashier_id u, max(sh.cashier_name) by, count(*) filter (where s.voided_at is null) n, coalesce(sum(s.total) filter (where s.voided_at is null), 0) t,
              coalesce(sum(s.discount) filter (where s.voided_at is null), 0) disc, count(*) filter (where s.voided_at is not null) v
            from public.sales s join public.shifts sh on sh.id = s.shift_id where s.outlet_id = any(o) and s.business_date between p_from and p_to group by 1) k
      left join public.profiles p on p.id = k.u
      left join (select z.cashier_id u, count(*) sh, count(*) filter (where z.counted_cash <> z.expected_cash) ss, sum(z.counted_cash - z.expected_cash) sel
            from public.shifts z join public.outlets ot on ot.id = z.outlet_id
            where z.outlet_id = any(o) and z.closed_at is not null and (z.opened_at at time zone ot.tz)::date between p_from and p_to group by 1) h on h.u = k.u),
    -- barang yang ada di struk yang sama, paling sedikit 3 kali
    'pasangan', (select coalesce(jsonb_agg(jsonb_build_object('a', a, 'b', b, 'n', n) order by n desc), '[]') from (
      with i as materialized (select distinct i.sale_id, i.product_id from public.sale_items i join public.sales s on s.id = i.sale_id
        where s.outlet_id = any(o) and s.business_date between p_from and p_to and s.voided_at is null)
      select x.product_id a, y.product_id b, count(*) n from i x join i y on y.sale_id = x.sale_id and y.product_id > x.product_id group by 1, 2 having count(*) >= 3 order by 3 desc limit 10) q));
end $$;
revoke all on function public.analitik(date, date, text, boolean) from public, anon, authenticated;
grant execute on function public.analitik(date, date, text, boolean) to authenticated;
commit;
notify pgrst, 'reload schema';

-- =====================================================================
-- Kingco super app: identitas aplikasi dan logo toko
-- Nama, logo, ikon (favicon), warna, isi halaman depan, dan logo tiap toko.
-- Jalankan setelah 05_manajemen_toko.sql. Aman dijalankan lebih dari sekali, dan tidak mengubah data yang ada.
-- =====================================================================
begin;

-- gambar disimpan sebagai teks setelah dikecilkan di perangkat; hanya PNG, WebP, dan JPEG
create or replace function app.gambar_ok(g text, maks int) returns boolean language sql immutable set search_path = '' as $$
  select g is null or (length(g) <= maks and g ~ '^data:image/(png|webp|jpeg);base64,[A-Za-z0-9+/]+={0,2}$') $$;

-- ---------- identitas aplikasi: satu baris ----------
create table if not exists public.app_identity (
  id boolean primary key default true check (id),
  name text not null default 'Kingco' check (length(name) between 2 and 30),
  company text not null default 'Kingco Management' check (length(company) between 2 and 60),
  tagline text not null default '' check (length(tagline) <= 120),
  show_name boolean not null default true,                 -- false = logo sudah memuat nama
  logo text check (app.gambar_ok(logo, 280000)),
  icon text check (app.gambar_ok(icon, 280000)),
  color text not null default '' check (color ~ '^(#[0-9a-f]{6})?$'),
  accent text not null default '' check (accent ~ '^(#[0-9a-f]{6})?$'),
  headline text not null default '' check (length(headline) <= 80),
  intro text not null default '' check (length(intro) <= 240),
  whatsapp text not null default '' check (whatsapp ~ '^(62[0-9]{8,13})?$'),
  email text not null default '' check (length(email) <= 120 and email ~ '^([^[:space:]@<>"]+@[^[:space:]@<>"]+)?$'),
  instagram text not null default '' check (instagram ~ '^[A-Za-z0-9._]{0,30}$'),
  ver text not null default md5(random()::text),
  updated_at timestamptz not null default now()
);
create table if not exists public.outlet_logos (
  outlet_id text primary key references public.outlets(id) on delete cascade,
  img text not null check (app.gambar_ok(img, 140000)),
  ver text not null,
  on_receipt boolean not null default true
);
alter table public.app_identity enable row level security;      -- tanpa aturan baca: hanya lewat fungsi di bawah
alter table public.outlet_logos enable row level security;
revoke all on public.app_identity, public.outlet_logos from anon, authenticated;
grant select (outlet_id, ver, on_receipt) on public.outlet_logos to authenticated;
drop policy if exists baca on public.outlet_logos;
create policy baca on public.outlet_logos for select to authenticated using ((select app.role()) is not null);

-- ---------- ubah: hanya pemilik ----------
-- Hanya isian yang dikirim yang berubah.
create or replace function public.simpan_identitas(p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare a public.app_identity; b public.app_identity;
begin
  perform app.need(app.role() = 'pemilik', 'Hanya pemilik yang bisa mengubah identitas aplikasi.');
  insert into public.app_identity(id) values (true) on conflict do nothing;
  select * into a from public.app_identity for update;
  b := jsonb_populate_record(a, p - 'id' - 'ver' - 'updated_at');
  perform app.need(length(trim(b.name)) between 2 and 30, 'Nama aplikasi 2 sampai 30 huruf.');
  perform app.need(length(trim(b.company)) between 2 and 60, 'Nama usaha 2 sampai 60 huruf.');
  perform app.need(app.gambar_ok(b.logo, 280000) and app.gambar_ok(b.icon, 280000), 'Gambar terlalu besar atau jenisnya tidak didukung.');
  update public.app_identity set name = trim(b.name), company = trim(b.company), tagline = b.tagline, show_name = b.show_name, logo = b.logo, icon = b.icon,
    color = b.color, accent = b.accent, headline = b.headline, intro = b.intro, whatsapp = b.whatsapp, email = b.email, instagram = b.instagram,
    ver = md5(random()::text), updated_at = now() returning * into b;
  insert into public.audit_log(by_user, table_name, action, old_row, new_row) values (auth.uid(), 'app_identity', 'UPDATE',
    to_jsonb(a) || jsonb_build_object('logo', md5(a.logo), 'icon', md5(a.icon)), to_jsonb(b) || jsonb_build_object('logo', md5(b.logo), 'icon', md5(b.icon)));
end $$;

create or replace function public.reset_identitas() returns void language plpgsql security definer set search_path = '' as $$
begin
  perform app.need(app.role() = 'pemilik', 'Hanya pemilik yang bisa mengubah identitas aplikasi.');
  insert into public.audit_log(by_user, table_name, action, old_row) select auth.uid(), 'app_identity', 'DELETE', to_jsonb(a) || jsonb_build_object('logo', md5(a.logo), 'icon', md5(a.icon)) from public.app_identity a;
  delete from public.app_identity where id;
end $$;

-- p_img kosong = logo dihapus
create or replace function public.simpan_logo(p_outlet text, p_img text, p_struk boolean default true) returns void language plpgsql security definer set search_path = '' as $$
declare l text;
begin
  perform app.need(app.role() = 'pemilik', 'Hanya pemilik yang bisa mengubah logo toko.');
  perform app.need(exists (select 1 from public.outlets where id = p_outlet), 'Toko tidak ditemukan.');
  select ver into l from public.outlet_logos where outlet_id = p_outlet for update;
  if coalesce(p_img, '') = '' then delete from public.outlet_logos where outlet_id = p_outlet;
  else
    perform app.need(app.gambar_ok(p_img, 140000), 'Gambar terlalu besar atau jenisnya tidak didukung.');
    insert into public.outlet_logos(outlet_id, img, ver, on_receipt) values (p_outlet, p_img, md5(p_img), coalesce(p_struk, true))
    on conflict (outlet_id) do update set img = excluded.img, ver = excluded.ver, on_receipt = excluded.on_receipt;
  end if;
  insert into public.audit_log(by_user, table_name, action, old_row, new_row) values (auth.uid(), 'outlet_logos', 'UPDATE',
    jsonb_build_object('outlet_id', p_outlet, 'ver', l), jsonb_build_object('outlet_id', p_outlet, 'ver', case when coalesce(p_img, '') <> '' then md5(p_img) end, 'on_receipt', p_struk));
end $$;

-- ---------- baca ----------
-- Untuk umum, karena halaman masuk dan halaman depan memakainya. Kalau p_ver masih sama, gambarnya tidak dikirim ulang.
create or replace function public.identitas(p_ver text default null) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce((select case when a.ver = p_ver then jsonb_build_object('ver', a.ver, 'sama', true) else jsonb_build_object('ver', a.ver, 'nama', a.name, 'usaha', a.company,
    'kalimat', a.tagline, 'tampilNama', a.show_name, 'logo', a.logo, 'ikon', a.icon, 'warna', a.color, 'aksen', a.accent, 'judul', a.headline, 'pembuka', a.intro,
    'wa', a.whatsapp, 'email', a.email, 'ig', a.instagram) end from public.app_identity a), '{"ver":""}') $$;

-- Gambar logo menurut versinya. Tanpa login hanya logo toko yang tampil di halaman depan.
create or replace function public.logo_toko(p_ver text[]) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_object_agg(l.ver, l.img), '{}') from public.outlet_logos l join public.outlets o on o.id = l.outlet_id
  where l.ver = any (p_ver) and (o.active and o.is_public or app.role() is not null) $$;

create or replace function public.toko_publik() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('nama', o.name, 'tentang', o.about, 'alamat', o.address, 'jam', o.hours, 'wa', o.whatsapp, 'peta', o.maps_url, 'logo', l.ver) order by o.sort, o.name), '[]')
  from public.outlets o left join public.outlet_logos l on l.outlet_id = o.id where o.active and o.is_public $$;

create or replace function public.muat_data() returns jsonb language plpgsql stable security invoker set search_path = '' set jit = off as $$
declare j jsonb := app.muat_fitur();
begin
  if jsonb_typeof(j->'outlets') is distinct from 'array' then return j; end if;
  return j || jsonb_build_object('outlets', (select jsonb_agg(x || jsonb_build_object('off', not o.active, 'about', o.about, 'hours', o.hours, 'wa', o.whatsapp, 'maps', o.maps_url, 'publik', o.is_public,
      'logo', l.ver, 'logoStruk', coalesce(l.on_receipt, true)) order by o.sort, o.name)
    from jsonb_array_elements(j->'outlets') x join public.outlets o on o.id = x->>'id' left join public.outlet_logos l on l.outlet_id = o.id));
end $$;

-- ---------- izin ----------
revoke all on function app.gambar_ok(text,int) from public;
revoke all on function public.simpan_identitas(jsonb), public.reset_identitas(), public.simpan_logo(text,text,boolean), public.identitas(text), public.logo_toko(text[]) from public, anon, authenticated;
grant execute on function public.simpan_identitas(jsonb), public.reset_identitas(), public.simpan_logo(text,text,boolean) to authenticated;
grant execute on function public.identitas(text), public.logo_toko(text[]) to anon, authenticated;
commit;
notify pgrst, 'reload schema';
