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
