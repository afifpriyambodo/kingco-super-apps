'use strict';
/* Lapisan data: koneksi Supabase, salinan offline, dan antrian transaksi kasir.
   Transaksi disimpan dulu di perangkat (IndexedDB), baru dikirim. Server menolak id yang sama dua kali, jadi kirim ulang aman. */
window.Data = (() => {
  const cfg = window.KINGCO || {}, siap = /^https?:\/\//.test(cfg.url || '') && !!cfg.key;
  const fetchBatas = (u, o = {}) => { const c = new AbortController(), t = setTimeout(() => c.abort(), 20000); return fetch(u, { ...o, signal: c.signal }).finally(() => clearTimeout(t)); };
  const sb = siap ? supabase.createClient(cfg.url, cfg.key, { global: { fetch: fetchBatas }, auth: { storageKey: 'kingco.sesi' } }) : null;
  let raw = null, antri = [], uid = localStorage.getItem('kingco.uid'), online = navigator.onLine, waktu = 0, jalan = null;

  /* ---- IndexedDB ---- */
  const db = new Promise((ok, no) => { const r = indexedDB.open('kingco', 1); r.onupgradeneeded = () => { r.result.createObjectStore('kv'); r.result.createObjectStore('antri', { keyPath: 'id' }); }; r.onsuccess = () => ok(r.result); r.onerror = () => no(r.error); });
  const tx = async (toko, mode, f) => { const d = await db; return new Promise((ok, no) => { const t = d.transaction(toko, mode), q = f(t.objectStore(toko)); t.oncomplete = () => ok(q?.result); t.onerror = t.onabort = () => no(t.error); }); };
  const muatAntri = async () => { antri = (await tx('antri', 'readonly', s => s.getAll())).filter(x => x.uid === uid).sort((a, b) => a.at < b.at ? -1 : 1); };

  /* ---- kesalahan ---- */
  const putus = (e, status) => !status || status >= 500 || status === 429 || status === 408;
  const kalimat = (e, status) => putus(e, status) ? 'Tidak tersambung ke server. Periksa internet, lalu coba lagi.'
    : e.code === 'P0001' ? e.message : e.code === '42501' || status === 401 ? 'Anda tidak punya izin untuk ini, atau sesi sudah berakhir.' : e.code === '23514' ? 'Isian tidak valid.' : 'Gagal menyimpan: ' + e.message;
  async function pakai(janji, hasil) {
    let r; try { r = await janji; } catch (x) { r = { error: x, status: 0 }; }
    if (r.error) { if (putus(r.error, r.status)) online = false; return kalimat(r.error, r.status); }
    online = true; hasil?.(r.data); return null;
  }
  const rpc = (nama, arg, hasil) => pakai(sb.rpc(nama, arg), hasil);

  /* ---- tampilan = data server + transaksi yang belum terkirim ---- */
  function lihat() {
    if (!raw) return null;
    if (!raw.me || !antri.length) return raw;
    const D = { ...raw, shifts: { ...raw.shifts }, stok: raw.stok.map(x => ({ ...x })) };
    for (const a of antri) {
      const h = D.shifts[a.p.shift]; if (!h?.t || h.t[a.id]) continue;
      D.shifts[a.p.shift] = { ...h, t: { ...h.t, [a.id]: { ...a.p, user: uid, wait: !a.kirim } } };
      for (const i of a.p.items) { const s = D.stok.find(x => x.o === h.outlet && x.p === i.p); if (s) s.s -= i.q; }
    }
    return D;
  }

  async function muat() {
    const u = uid; let r; try { r = await sb.rpc('muat_data'); } catch (x) { r = { error: x, status: 0 }; }
    if (u !== uid) return false;
    if (r.error) {
      if (putus(r.error, r.status)) { online = false; return false; }
      const s = await sb.auth.getSession(); if (!s.data.session && !s.error) api.usai?.();
      return false;
    }
    raw = r.data; online = true; waktu = Date.now();
    if (raw.me) await tx('kv', 'readwrite', s => s.put({ raw, waktu }, 'data:' + uid)).catch(() => {});
    const kelar = antri.filter(a => a.kirim); if (kelar.length) { await tx('antri', 'readwrite', s => { kelar.forEach(a => s.delete(a.id)); }).catch(() => {}); antri = antri.filter(a => !a.kirim); }
    return true;
  }

  /* kirim satu per satu; berhenti kalau internet putus, lanjut kalau satu transaksi ditolak */
  function kirimAntrian(ulang) {
    return jalan ??= (async () => {
      for (const a of [...antri]) {
        if (a.kirim || (a.tolak && !ulang)) continue;
        let r; try { r = await sb.rpc('catat_penjualan', { p: a.p }); } catch (x) { r = { error: x, status: 0 }; }
        if (r.error && (putus(r.error, r.status) || r.status === 401 || r.status === 403)) { online = r.status > 0 && r.status < 500; break; }
        online = true;
        if (r.error) a.tolak = kalimat(r.error, r.status); else { a.kirim = true; delete a.tolak; }
        await tx('antri', 'readwrite', s => s.put(a)).catch(() => {});
      }
    })().finally(() => { jalan = null; });
  }

  async function jual(p) {
    const a = { id: p.id, uid, at: p.at, p };
    try { await tx('antri', 'readwrite', s => s.put(a)); } catch { return 'Perangkat tidak bisa menyimpan transaksi. Periksa ruang penyimpanan, lalu coba lagi.'; }
    antri.push(a);
    kirimAntrian().then(() => api.saat?.());   // yang sudah terkirim tetap tampil dari antrian sampai data dimuat ulang
    return null;
  }

  const TABEL = {
    products: (id, v) => rpc('simpan_produk', { p: { id, ...v } }),
    moves: (id, v) => rpc('catat_stok', { p: { id, ...v } }),
    costs: (id, v) => { const b = { outlet_id: v.outlet === 'pusat' ? null : v.outlet, day: v.date, category: v.cat, amount: v.amount, note: v.note }; return raw.costs[id] ? ubah('expenses', id, b) : pakai(sb.from('expenses').insert({ id, ...b })); },
    staff: async (id, v) => {
      const b = { name: v.name, outlet_id: v.outlet, job: v.role, start_time: v.start };
      let e = await (raw.staff[id] ? ubah('employees', id, b) : pakai(sb.from('employees').insert({ id, ...b })));
      if (!e && v.pay) e = await pakai(sb.from('employee_pay').upsert({ employee_id: id, ...v.pay }));
      if (!e && 'user' in v) e = await rpc('tautkan_akun', { p_employee: id, p_user: v.user });
      return e;
    },
    att: (hari, v) => pakai(sb.from('attendance').upsert({ day: hari, employee_id: v.id, status: v.s, marked_by: uid })),
    reviews: (k, v) => pakai(sb.from('reviews').upsert({ employee_id: v.staff, month: v.month, layanan: v.layanan, kerja: v.kerja, tim: v.tim, inisiatif: v.inisiatif, marked_by: uid })),
    outlets: (id, v) => ubah('outlets', id, v)
  };
  /* RLS tidak memberi kesalahan saat baris tidak boleh diubah, jadi jumlah baris diperiksa */
  async function ubah(t, id, b) { let n; const e = await pakai(sb.from(t).update(b).eq('id', id).select('id'), d => { n = d.length; }); return e || (n ? null : 'Anda tidak punya izin mengubah data ini.'); }
  async function hapus(c, id) {
    if (c === 'products') { const { off, ...v } = raw.products[id]; return rpc('simpan_produk', { p: { id, ...v, active: false } }); }
    if (c === 'potong') return rpc('batal_potong', { p_id: id });
    if (c === 'slip') return rpc('batal_gaji', { p_id: id });
    if (c === 'staff') return ubah('employees', id, { active: false });
    let n; const e = await pakai(sb.from('expenses').delete().eq('id', id).select('id'), d => { n = d.length; }); return e || (n ? null : 'Data ini tidak bisa dihapus.');
  }

  async function mulaiSesi(s) { uid = s.user.id; localStorage.setItem('kingco.uid', uid); raw = null; await muatAntri(); await muat(); if (antri.length) { await kirimAntrian(); await muat(); } }
  /* edge function QRIS; hasilnya {status} atau {error} */
  async function qris(b) {
    try {
      const s = (await sb.auth.getSession()).data.session; if (!s) return { error: 'Sesi berakhir. Masuk lagi.' };
      const r = await fetchBatas(cfg.url + '/functions/v1/qris', { method: 'POST', headers: { 'Content-Type': 'application/json', apikey: cfg.key, Authorization: 'Bearer ' + s.access_token }, body: JSON.stringify(b) });
      const j = await r.json().catch(() => ({})); return r.ok ? j : { error: j.error || 'QRIS otomatis belum terpasang atau sedang bermasalah. Pakai QRIS manual.' };
    } catch { return { error: 'Tidak tersambung. QRIS otomatis butuh internet.' }; }
  }
  const api = {
    qris,
    async statusQris(id) { try { const { data } = await sb.from('qris_payments').select('status,note').eq('id', id); return data?.[0]; } catch { return null; } },
    async foto(hari, id) { try { const { data } = await sb.from('attendance_photos').select('kind,photo').eq('day', hari).eq('employee_id', id).order('kind'); return data; } catch { return null; } },
    siap, get umur() { return Date.now() - waktu; }, get D() { return lihat(); }, muat, kirimAntrian, jual, rpc, hapus,
    simpan: (c, id, v) => TABEL[c](id, v), target: baris => pakai(sb.from('targets').upsert(baris)),
    status: () => ({ online: online && navigator.onLine, tunggu: antri.filter(a => !a.kirim && !a.tolak).length, tolak: antri.filter(a => a.tolak).map(a => a.p.no + ', ' + a.tolak), lama: online && navigator.onLine ? 0 : waktu }),
    async masuk(email, password) {
      const { data, error } = await sb.auth.signInWithPassword({ email, password });
      if (error) return error.status === 400 ? 'Email atau kata sandi salah.' : error.status === 429 ? 'Terlalu banyak percobaan. Tunggu sebentar.' : 'Tidak bisa masuk. Periksa internet.';
      await mulaiSesi(data.session); return null;
    },
    async daftar(email, password, kode) {
      const { data, error } = await sb.auth.signUp({ email, password, options: { data: { kode: kode.trim().toUpperCase() } } });
      if (error) return /already/i.test(error.message) ? 'Email ini sudah punya akun. Pilih "Sudah punya akun".' : error.status === 429 ? 'Terlalu banyak percobaan. Tunggu sebentar.' : !error.status ? 'Tidak tersambung. Periksa internet.' : error.code === 'weak_password' ? 'Kata sandi terlalu lemah.' : 'Kode undangan tidak cocok dengan email ini, atau sudah kedaluwarsa.';
      if (!data.session) return 'Akun dibuat. Buka email Anda untuk konfirmasi, lalu masuk.';
      await mulaiSesi(data.session); return null;
    },
    /* Riwayat transaksi, 50 per halaman, langsung dari tabel. RLS membatasi ke toko milik pengguna. Hasil: {rows, n} atau {error}. */
    async transaksi({ dari, sampai, no, bayar, status, toko, mulai = 0 }) {
      let q = sb.from('sales').select('id,no,outlet_id,sold_at,business_date,discount,total,pay_method,cash_received,flags,void_reason,voided_at,voided_by,shifts(cashier_name,closed_at),sale_items(product_id,qty,price,total)', mulai ? {} : { count: 'exact' });
      q = no ? q.ilike('no', '%' + no + '%') : q.gte('business_date', dari).lte('business_date', sampai);
      if (toko && toko !== 'all') q = q.eq('outlet_id', toko);
      if (bayar) q = q.eq('pay_method', bayar);
      if (status === 'batal') q = q.not('voided_at', 'is', null); else if (status) q = q.is('voided_at', null);
      if (status === 'periksa') q = q.neq('flags', '{}');
      q = q.order('sold_at', { ascending: false }).order('id').range(mulai, mulai + 49);
      let n = null, d = []; const e = await pakai(q.then(r => { n = r.count; return r; }), x => { d = x; });
      return e ? { error: e.replace('Gagal menyimpan', 'Riwayat gagal dimuat') } : { n, rows: d.map(x => ({ id: x.id, no: x.no, outlet: x.outlet_id, at: x.sold_at, date: x.business_date, disc: x.discount, total: x.total, pay: x.pay_method, cash: x.cash_received, flags: x.flags, void: x.void_reason, voidAt: x.voided_at, voidBy: x.voided_by, by: x.shifts?.cashier_name || '', tutup: !!x.shifts?.closed_at, items: x.sale_items.map(i => ({ p: i.product_id, q: i.qty, h: i.price, t: i.total })) })) };
    },
    /* Pemilik membuat akun untuk orang lain: undangan menentukan perannya, lalu akun didaftarkan lewat
       koneksi terpisah yang tidak disimpan, supaya sesi pemilik di perangkat ini tidak tergantikan. */
    async buatAkun({ nama, email, password, peran, toko }) {
      let kode; const e = await rpc('buat_undangan', { p_email: email, p_name: nama, p_role: peran, p_outlet: toko }, d => { kode = d; });
      if (e) return e;
      const lain = supabase.createClient(cfg.url, cfg.key, { global: { fetch: fetchBatas }, auth: { storageKey: 'kingco.akunbaru', persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } });
      const { data, error } = await lain.auth.signUp({ email, password, options: { data: { kode } } }).catch(x => ({ data: {}, error: x }));
      if (error) return /already/i.test(error.message) ? 'Email ini sudah punya akun.' : error.code === 'weak_password' ? 'Kata sandi terlalu lemah. Pakai yang lebih panjang atau acak.' : error.code === 'email_address_invalid' ? 'Alamat email ini ditolak server. Pakai email yang benar-benar aktif.' : error.status === 429 ? 'Terlalu banyak akun dibuat sekaligus. Tunggu beberapa menit, lalu coba lagi.' : !error.status || error.status >= 500 && error.name === 'AuthRetryableFetchError' ? 'Tidak tersambung. Periksa daftar pengguna dulu sebelum mencoba lagi.' : 'Akun belum terbuat: ' + error.message;
      if (!data.session) return 'Akun dibuat, tetapi pemiliknya harus membuka email konfirmasi dulu. Supaya bisa langsung masuk, matikan "Confirm email" di Supabase.';
      await lain.auth.signOut({ scope: 'local' }).catch(() => {}); return null;
    },
    async sandi(password) { const { error } = await sb.auth.updateUser({ password }); return error ? (error.code === 'same_password' ? 'Kata sandi baru sama dengan yang lama.' : 'Kata sandi belum terganti: ' + error.message) : null; },
    async keluar(paksa) {
      await kirimAntrian(); if (!paksa && antri.some(a => !a.kirim)) return 'Masih ada transaksi yang belum terkirim. Sambungkan internet dulu.';
      await sb.auth.signOut({ scope: 'local' }).catch(() => {}); await tx('kv', 'readwrite', s => s.delete('data:' + uid)).catch(() => {});
      localStorage.removeItem('kingco.uid'); uid = null; raw = null; antri = []; return null;
    },
    /* true kalau ada data untuk ditampilkan. Salinan di perangkat dipakai dulu supaya kasir bisa dibuka tanpa internet. */
    async mulai() {
      if (!uid) return false;
      await muatAntri().catch(() => {});
      const c = await tx('kv', 'readonly', s => s.get('data:' + uid)).catch(() => null);
      if (c) { raw = c.raw; waktu = c.waktu; kirimAntrian().then(muat).then(() => api.saat?.()); return true; }
      await kirimAntrian(); return await muat();
    }
  };
  if (siap) { addEventListener('online', () => { online = true; kirimAntrian().then(muat).then(() => api.saat?.()); }); addEventListener('offline', () => { online = false; api.saat?.(); }); }
  return api;
})();
