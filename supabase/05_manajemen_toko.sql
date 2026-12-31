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
