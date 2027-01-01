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
