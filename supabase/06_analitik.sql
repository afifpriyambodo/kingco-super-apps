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
