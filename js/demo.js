'use strict';
/* Mode demo untuk presentasi (demo.html). Menggantikan js/data.js dengan data contoh yang dibuat di browser.
   Tidak ada sambungan ke Supabase. Semua perubahan hanya ada di layar ini dan hilang saat halaman dimuat ulang. */
window.Data = (() => {
  const p2 = n => String(n).padStart(2, '0'), iso = d => d.getFullYear() + '-' + p2(d.getMonth() + 1) + '-' + p2(d.getDate());
  const kini = new Date(), hariIni = () => iso(new Date()), mundur = n => { const d = new Date(kini.getFullYear(), kini.getMonth(), kini.getDate() - n); return iso(d); };
  const pukul = (tgl, menit) => { const [y, m, d] = tgl.split('-').map(Number); return new Date(y, m - 1, d, 0, menit); };
  const bulat = (x, k = 1000) => Math.round(x * k) / k, uid = () => crypto.randomUUID(), HARI = 120;
  /* acak yang tetap: tanggal yang sama selalu menghasilkan transaksi yang sama */
  const benih = s => { let h = 2166136261; for (const c of s) h = Math.imul(h ^ c.charCodeAt(0), 16777619); return () => { h = Math.imul(h ^ h >>> 15, 2246822507) + 0x9e3779b9 | 0; let t = Math.imul(h ^ h >>> 13, 3266489909); return ((t ^ t >>> 16) >>> 0) / 4294967296; }; };

  /* ---- isi contoh ---- */
  const TOKO = [
    { id: 'kingcow', jual: 'Daging sapi segar dan olahan', name: 'Kingcow', n: 38, qris: true, lokasi: true, kasir: 'u-kasir2', target: 32e7, sewa: 75e5, listrik: 32e5 },
    { id: 'asrori1', jual: 'Makanan beku, ayam, dan bahan dapur', name: 'Bu Asrori 1', n: 44, qris: true, lokasi: false, kasir: 'u-kasir', target: 17e7, sewa: 5e6, listrik: 24e5 },
    { id: 'asrori2', jual: 'Makanan beku, ayam, dan bahan dapur', name: 'Bu Asrori 2', n: 35, qris: false, lokasi: true, kasir: 'u-kasir3', target: 15e7, sewa: 45e5, listrik: 21e5 },
    { id: 'kingfish', jual: 'Ikan dan hasil laut segar', name: 'Kingfish', n: 33, qris: false, lokasi: true, kasir: 'u-kasir4', target: 16e7, sewa: 5e6, listrik: 29e5 },
    { id: 'suka', jual: 'Kopi, minuman, dan camilan', name: 'Suka Suka Space', n: 52, qris: false, lokasi: true, kasir: 'u-kasir5', target: 1e8, sewa: 6e6, listrik: 26e5 }
  ];
  /* nama, satuan, harga beli, harga jual, masa stok, bobot laku, pengali stok (hari) */
  const RAK = {
    kingcow: [['Daging sapi has dalam', 'kg', 138000, 168000, 5, 3, 7], ['Daging rendang', 'kg', 112000, 138000, 5, 6, 2.1], ['Daging giling', 'kg', 98000, 124000, 5, 5, 6], ['Iga sapi', 'kg', 95000, 120000, 5, 4, 0], ['Sandung lamur', 'kg', 97000, 122000, 5, 3, 8], ['Buntut sapi', 'kg', 108000, 138000, 5, 2, 9], ['Tulang sop', 'kg', 36000, 52000, 5, 4, 2.6], ['Hati sapi', 'kg', 58000, 76000, 5, 1, 24]],
    asrori: [['Bakso sapi 500 g', 'pcs', 29000, 39000, 14, 6, 12], ['Sosis ayam 1 kg', 'pcs', 41000, 54000, 14, 5, 20], ['Nugget ayam 500 g', 'pcs', 27000, 36500, 14, 6, 2.4], ['Kentang beku 1 kg', 'pcs', 24000, 33000, 14, 4, 15], ['Dimsum ayam isi 20', 'pcs', 32000, 45000, 14, 4, 18], ['Ayam potong', 'kg', 32000, 41000, 5, 7, 5], ['Telur ayam', 'kg', 26000, 31000, 7, 7, 6], ['Minyak goreng 1 L', 'pcs', 17000, 20500, 14, 5, 25], ['Beras 5 kg', 'pcs', 65000, 77000, 14, 3, 16], ['Bumbu rendang 200 g', 'pcs', 13500, 20000, 14, 3, 58]],
    kingfish: [['Ikan kembung', 'kg', 35000, 46000, 4, 6, 5], ['Ikan tongkol', 'kg', 31000, 42000, 4, 5, 2.2], ['Ikan nila', 'kg', 29000, 39000, 4, 5, 6], ['Ikan gurame', 'kg', 50000, 66000, 4, 3, 7], ['Udang vaname', 'kg', 76000, 98000, 4, 5, 5], ['Cumi segar', 'kg', 70000, 90000, 4, 3, 0], ['Bandeng presto', 'pcs', 24000, 35000, 7, 4, 10], ['Salmon fillet', 'kg', 230000, 285000, 4, 1, 8]],
    suka: [['Es kopi susu', 'pcs', 8500, 20000, 5, 9, 9], ['Kopi hitam', 'pcs', 4500, 14000, 5, 4, 10], ['Matcha latte', 'pcs', 11500, 25000, 5, 4, 2.8], ['Es teh manis', 'pcs', 2500, 8000, 5, 7, 11], ['Roti bakar cokelat', 'pcs', 9000, 20000, 5, 4, 7], ['Kentang goreng', 'pcs', 9000, 20000, 5, 5, 8], ['Mi goreng spesial', 'pcs', 11000, 24000, 5, 5, 6], ['Pisang goreng', 'pcs', 6000, 17000, 5, 3, 8]]
  };
  const PEGAWAI = [
    ['s1', 'Bayu Pratama', 'kingcow', 'Manajer toko', '08:00', 'u-manajer', 55e5, 5e4], ['s2', 'Rina Marlina', 'kingcow', 'Kasir', '08:00', 'u-kasir2', 28e5, 3e4], ['s3', 'Joko Susanto', 'kingcow', 'Tukang potong', '06:00', null, 34e5, 35e3],
    ['s4', 'Siti Rahma', 'asrori1', 'Kasir', '08:00', 'u-kasir', 28e5, 3e4], ['s5', 'Agus Salim', 'asrori1', 'Staf gudang', '08:00', 'u-staf', 26e5, 3e4], ['s6', 'Dewi Lestari', 'asrori2', 'Kasir', '08:00', 'u-kasir3', 28e5, 3e4], ['s7', 'Hendra Wijaya', 'asrori2', 'Staf toko', '08:00', null, 25e5, 3e4],
    ['s8', 'Fitri Handayani', 'kingfish', 'Kasir', '07:00', 'u-kasir4', 28e5, 3e4], ['s9', 'Rudi Hartono', 'kingfish', 'Pembersih ikan', '05:00', null, 3e6, 35e3], ['s10', 'Nadia Putri', 'suka', 'Kasir', '09:00', 'u-kasir5', 27e5, 3e4], ['s11', 'Dimas Saputra', 'suka', 'Barista', '09:00', null, 3e6, 3e4], ['s12', 'Yusuf Maulana', 'suka', 'Juru masak', '09:00', null, 31e5, 3e4]
  ];
  const PERAN = { pemilik: 'u-owner', manajer: 'u-manajer', kasir: 'u-kasir', staf: 'u-staf' };

  const B = { outlets: [], products: {}, stok: {}, exp: {}, tx: [], shifts: {}, agg: new Map(), impor: [], costs: {}, staff: {}, att: {}, reviews: {}, targets: {}, bayaran: {}, kasbon: {}, slip: [], logo: {}, ident: null, potong: [], undangan: [], foto: {}, users: {} };
  let peran = 'pemilik', ver = 0, simpan = null, qr = null;
  const saya = () => ({ id: PERAN[peran], ...B.users[PERAN[peran]] }), bos = () => peran === 'pemilik' || peran === 'manajer';
  const stok = (o, p) => B.stok[o + '|' + p] ??= { o, p, s: 0, h: false }, geser = (o, p, q) => { const x = stok(o, p); x.s = bulat(x.s + q); return x; };
  const total = x => x.items.reduce((a, i) => a + i.t, 0) - x.disc;

  /* rekap harian per produk, supaya laporan selalu cocok dengan riwayat transaksi */
  function rekap(x, arah) {
    const k = x.outlet + '|' + x.date, sub = x.items.reduce((a, i) => a + i.t, 0), r = B.agg.get(k) || B.agg.set(k, new Map()).get(k);
    for (const i of x.items) { const z = r.get(i.p) || r.set(i.p, { p: i.p, q: 0, t: 0, h: 0, z: false }).get(i.p); z.q = bulat(z.q + arah * i.q); z.t += arah * (sub ? i.t * total(x) / sub : 0); z.h += arah * i.q * i.c; if (!i.c) z.z = true; }
  }
  function catat(x) { x.total = total(x); B.tx.push(x); B.shifts[x.shift].tx.push(x); if (!x.void) rekap(x, 1); }
  const biaya = (id, outlet, date, cat, amount, note = '', lain = {}) => { B.costs[id] = { outlet, date, cat, amount, note, ...lain }; };
  function hitungGaji(id, m) {
    const y = B.bayaran[id]; let n = 0, tn = 0, an = 0;
    for (const d in B.att) if (d.startsWith(m)) { const s = B.att[d].m[id]?.s; if (s === 'H' || s === 'T') n++; if (s === 'T') tn++; if (s === 'A') an++; }
    return { base: y?.base || 0, n, daily: n * (y?.daily || 0), tn, late: tn * (y?.late || 0), an, absent: an * (y?.absent || 0) };
  }
  function biayaGaji(o, m) {
    const t = B.slip.filter(s => s.outlet_id === o && s.month === m).reduce((a, s) => a + s.earned, 0), id = 'gaji-' + o + '-' + m, [y, b] = m.split('-').map(Number), akhir = iso(new Date(y, b, 0));
    if (t) biaya(id, o, akhir < hariIni() ? akhir : hariIni(), 'Gaji', t, 'Penggajian ' + m, { gaji: m }); else delete B.costs[id];
  }
  function bayar(id, m, { bonus = 0, cut = 0, kasbon = 0, note = '', sid = uid(), pada = new Date().toISOString() }) {
    if (B.slip.some(s => s.employee_id === id && s.month === m)) return 'Gaji bulan ini sudah dibayar.';
    const g = hitungGaji(id, m), earned = g.base + g.daily + bonus - g.late - g.absent - cut, e = B.staff[id];
    if (earned < 0) return 'Potongan lebih besar daripada gaji.'; if (kasbon > (B.kasbon[id] || 0)) return 'Potongan kasbon melebihi sisa kasbon.'; if (kasbon > earned) return 'Potongan kasbon melebihi gaji yang diterima.';
    const s = { id: sid, employee_id: id, outlet_id: e.outlet, month: m, base: g.base, present_n: g.n, daily_total: g.daily, late_n: g.tn, late_total: g.late, absent_n: g.an, absent_total: g.absent, bonus, other_cut: cut, earned, advance_cut: kasbon, net: earned - kasbon, note, paid_at: pada };
    B.kasbon[id] = (B.kasbon[id] || 0) - kasbon; B.slip.push(s); biayaGaji(e.outlet, m); return s;
  }

  function isi() {
    for (const [i, nama, role, outlet, active = true] of [['u-owner', 'Owner Kingco', 'pemilik', null], ['u-manajer', 'Bayu Pratama', 'manajer', 'kingcow'], ['u-kasir', 'Siti Rahma', 'kasir', 'asrori1'], ['u-kasir2', 'Rina Marlina', 'kasir', 'kingcow'], ['u-kasir3', 'Dewi Lestari', 'kasir', 'asrori2'], ['u-kasir4', 'Fitri Handayani', 'kasir', 'kingfish'], ['u-kasir5', 'Nadia Putri', 'kasir', 'suka'], ['u-staf', 'Agus Salim', 'staf', 'asrori1'], ['u-lama', 'Wawan Setiadi', 'kasir', 'kingfish', false]])
      B.users[i] = { name: nama, email: nama.toLowerCase().split(' ')[0] + '@contoh.id', role, outlet, active };
    B.undangan.push({ email: 'tari@contoh.id', name: 'Tari Anggraini', role: 'kasir', outlet: 'suka', code: 'DEMO12345A', exp: new Date(+kini + 5 * 864e5).toISOString() });
    TOKO.forEach((t, i) => { B.outlets.push({ id: t.id, name: t.name, off: false, about: t.jual, hours: t.id === 'suka' ? '09.00–22.00, setiap hari' : '08.00–20.30, setiap hari', wa: '', maps: '', publik: t.id !== 'suka', address: t.id === 'suka' ? '' : 'Jl. Contoh No. ' + (i * 7 + 5), phone: '0812 0000 000' + (i + 1), note: 'Terima kasih sudah berbelanja', disc: 5, logo: null, logoStruk: true, tz: 'Asia/Jakarta', lat: t.lokasi ? -6.2 - i / 100 : null, lng: t.lokasi ? 106.8 + i / 100 : null, radius: 100, qris: t.qris }); B.targets[t.id] = { v: t.target }; });
    const milik = {}; let no = 0;
    for (const rak in RAK) for (const [name, unit, buy, sell, cover, bobot, kali] of RAK[rak]) {
      const p = 'p' + ++no; B.products[p] = { name, unit, buy, sell, code: '899100' + String(no).padStart(4, '0'), lead: 2, cover, off: false };
      for (const o of rak === 'asrori' ? ['asrori1', 'asrori2'] : [rak]) (milik[o] ??= []).push({ p, bobot, kali: o === 'asrori2' && kali < 3 ? 13 : kali });
    }
    B.products.karkas = { name: 'Karkas sapi', unit: 'kg', buy: 82000, sell: 95000, code: '', lead: 2, cover: 5, off: false };

    /* penjualan: tiap hari dan toko satu shift */
    for (let n = HARI; n >= 0; n--) for (const t of TOKO) {
      if (n === 0 && t.id === 'asrori2') continue;                         // sengaja belum buka shift, untuk memperagakan "Buka shift"
      const tgl = mundur(n), r = benih(tgl + t.id), hr = pukul(tgl, 0).getDay(), menitKini = kini.getHours() * 60 + kini.getMinutes(), tutup = 1230;
      const bukaM = n ? 480 : Math.max(5, Math.min(480, menitKini - 180)), jml = Math.round(t.n * (hr === 0 || hr === 6 ? 1.35 : hr === 5 ? 1.12 : 1) * (1.08 - n * .0021) * (.88 + r() * .24));
      const id = 's-' + t.id + '-' + tgl, sh = B.shifts[id] = { id, outlet: t.id, by: B.users[t.kasir].name, user: t.kasir, start: pukul(tgl, bukaM - 5).toISOString(), end: null, modal: 3e5, out: 0, tx: [] };
      const W = milik[t.id], tb = W.reduce((a, w) => a + w.bobot, 0), jam = Array.from({ length: jml }, () => { const g = r(); return Math.floor(bukaM + (tutup - bukaM) * (g < .45 ? r() * .4 : g < .85 ? .55 + r() * .35 : r())); }).sort((a, b) => a - b);
      jam.forEach((m, i) => {
        if (!n && m >= menitKini) return;
        const items = []; for (let k = r() < .4 ? 1 : r() < .7 ? 2 : 3; k--;) {
          let v = r() * tb, w = W[0]; for (const z of W) if ((v -= z.bobot) < 0) { w = z; break; }
          if (items.some(z => z.p === w.p)) continue; const P = B.products[w.p], q = P.unit === 'kg' ? .5 + Math.floor(r() * 6) * .25 : 1 + Math.floor(r() * 2.6); items.push({ p: w.p, q, h: P.sell, t: Math.round(q * P.sell), c: P.buy });
        }
        const sub = items.reduce((a, z) => a + z.t, 0), pb = r(), pay = pb < .5 ? 'Tunai' : pb < .82 ? 'QRIS' : pb < .93 ? 'Transfer' : 'Kartu', disc = r() < .05 ? Math.floor(sub * .04 / 1000) * 1000 : 0, at = pukul(tgl, m), batal = r() < .012;
        const x = { id: id + '-' + i, no: p2(at.getDate()) + p2(at.getMonth() + 1) + '-' + p2(at.getHours()) + p2(at.getMinutes()) + '-' + Math.floor(r() * 46655).toString(36).toUpperCase().padStart(3, '0'), shift: id, outlet: t.id, date: tgl, at: at.toISOString(), disc, pay, cash: 0, flags: [], void: batal ? ['Salah input barang', 'Pembeli batal', 'Salah pilih cara bayar'][Math.floor(r() * 3)] : null, voidAt: batal ? at.toISOString() : null, voidBy: batal ? t.kasir : null, user: t.kasir, items };
        if (pay === 'Tunai') x.cash = Math.ceil((sub - disc) / 5e4) * 5e4;
        if (i === 9 && (n === 2 && t.id === 'asrori1' || n === 5 && t.id === 'kingfish')) { x.disc = Math.round(sub * .1 / 1000) * 1000; x.flags = ['diskon']; x.void = x.voidAt = x.voidBy = null; if (x.cash) x.cash = Math.ceil((sub - x.disc) / 5e4) * 5e4; }
        catat(x);
      });
      if (n % 4 === 1) { sh.out = 25e3 + Math.floor(r() * 5) * 1e4; biaya('laci-' + id, t.id, tgl, 'Kas kecil', sh.out, ['Beli plastik', 'Galon dan tisu', 'Ongkos kirim', 'Es batu'][Math.floor(r() * 4)], { shift: id }); }
      if (n) { sh.end = pukul(tgl, tutup + 10).toISOString(); sh.exp = laci(sh); sh.count = sh.exp + (n === 3 && t.id === 'suka' ? -2e4 : n % 23 === 6 && t.id === 'asrori2' ? 5e3 : 0); }
    }
    /* stok sekarang = rata-rata laku x sekian hari */
    for (const o in milik) for (const { p, kali } of milik[o]) { let q = 0; for (let n = 1; n <= 14; n++) q += B.agg.get(o + '|' + mundur(n))?.get(p)?.q || 0; B.stok[o + '|' + p] = { o, p, s: Math.round(q / 14 * kali), h: true }; }
    B.stok['kingcow|karkas'] = { o: 'kingcow', p: 'karkas', s: 64, h: true };
    const cari = nm => Object.keys(B.products).find(p => B.products[p].name === nm);
    B.exp['asrori1|' + cari('Dimsum ayam isi 20')] = [{ q: 12, d: mundur(-4) }]; B.exp['kingfish|' + cari('Bandeng presto')] = [{ q: 8, d: mundur(-2) }];
    /* pegawai, absensi, gaji */
    for (const [id, name, outlet, role, start, user, base, daily] of PEGAWAI) { B.staff[id] = { name, outlet, role, start, user }; B.bayaran[id] = { base, daily, late: 2e4, absent: 1e5 }; }
    for (let n = HARI; n >= 0; n--) { const d = mundur(n), m = {}; for (const [id, , , , start, user] of PEGAWAI) {
      const r = benih(d + id), [a, b] = start.split(':').map(Number), v = r(); if (pukul(d, 0).getDay() === PEGAWAI.findIndex(z => z[0] === id) % 5 + 1) continue;       // libur bergilir
      if (!n && (user === 'u-kasir' || user === 'u-staf')) continue;                                                                     // supaya absen bisa diperagakan
      const s = v < .9 ? 'H' : v < .955 ? 'T' : v < .975 ? 'I' : v < .99 ? 'S' : 'A', ada = s === 'H' || s === 'T', masuk = pukul(d, a * 60 + b + (s === 'T' ? 14 + Math.floor(r() * 25) : -12 + Math.floor(r() * 18))), pulang = new Date(+masuk + 9 * 36e5);
      if (!n && (masuk > kini || !ada)) continue; m[id] = ada ? { s, in: masuk.toISOString(), di: 5 + Math.floor(r() * 40), ...(pulang < kini ? { out: pulang.toISOString(), do: 5 + Math.floor(r() * 40) } : {}) } : { s };
    } B.att[d] = { m }; }
    const bln = k => iso(new Date(kini.getFullYear(), kini.getMonth() - k, 1)).slice(0, 7);
    B.kasbon = { s3: 75e4, s9: 5e5 };
    for (const k of [3, 2, 1]) for (const [id] of PEGAWAI) { const [y, b] = bln(k).split('-').map(Number); bayar(id, bln(k), { bonus: id === 's3' && k === 1 ? 25e4 : 0, sid: 'slip-' + id + '-' + k, pada: new Date(y, b, 0, 16).toISOString() }); }
    for (const k of [0, 1, 2]) for (const [id] of PEGAWAI) { const r = benih(bln(k) + id), v = () => 3 + Math.floor(r() * 2.99); if (k || id !== 's7') B.reviews[id + '_' + bln(k)] = { layanan: v(), kerja: v(), tim: v(), inisiatif: v() }; }
    /* pengeluaran bulanan */
    for (const k of [3, 2, 1, 0]) for (const t of TOKO) { const r = benih(bln(k) + 'b' + t.id), pada = (h, cat, a, note) => { const d = bln(k) + '-' + p2(h); if (d <= hariIni()) biaya(['b', t.id, cat, d].join('-'), t.id, d, cat, a, note); }, u = (a, v) => Math.round(a * (1 - v + r() * v * 2) / 1e4) * 1e4;
      pada(3, 'Sewa', t.sewa, 'Sewa bulanan'); pada(18, 'Listrik dan air', u(t.listrik, .08)); pada(9, 'Kemasan', u(9e5, .2)); pada(14, 'Transport', u(75e4, .25), 'Bensin dan antar barang'); if (t.id === 'suka' || t.id === 'kingcow') pada(11, 'Promosi', u(6e5, .2), 'Iklan media sosial'); }
    for (const k of [3, 2, 1, 0]) if (bln(k) + '-05' <= hariIni()) biaya('pusat-' + bln(k), 'pusat', bln(k) + '-05', 'Lainnya', 15e5, 'Internet dan administrasi');
    /* pemotongan karkas; satu di antaranya susutnya tinggi */
    [[2, 120, .74], [6, 110, .81], [10, 125, .82], [14, 115, .8], [19, 120, .82]].forEach(([n, q, rd], i) => { const H = [['Daging rendang', .42], ['Daging giling', .25], ['Tulang sop', .33]].map(([nm, b]) => ({ p: cari(nm), q: Math.round(q * rd * b) })), nil = H.reduce((a, h) => a + h.q * B.products[h.p].sell, 0), c = q * 82000, kg = H.reduce((a, h) => a + h.q, 0); B.potong.push({ id: 'ptg' + i, o: 'kingcow', d: mundur(n), p: 'karkas', q, c, w: q - kg, note: '', hasil: H.map(h => ({ ...h, c: Math.round(c * B.products[h.p].sell / nil) })) }); });
    B.tx.sort((a, b) => a.at < b.at ? 1 : -1);
  }
  const laci = sh => sh.modal + sh.tx.reduce((a, x) => a + (!x.void && x.pay === 'Tunai' ? x.total : 0), 0) - sh.out;

  /* ---- tampilan sesuai peran, bentuknya sama dengan muat_data() di server ---- */
  function lihat() {
    if (simpan?.v === ver && simpan.r === peran) return simpan.D;
    const me = saya(), b = bos(), T = hariIni(), punya = o => peran === 'pemilik' || o === me.outlet, saring = (O, f) => Object.fromEntries(Object.entries(O).filter(([k, x]) => f(x, k)));
    const pg = Object.keys(B.staff).find(i => B.staff[i].user === me.id), D = { me, outlets: B.outlets.filter(o => punya(o.id)).map(o => ({ ...o })), products: {}, stok: [], shifts: {}, absen: null };
    if (pg) D.absen = { outlet: B.staff[pg].outlet, start: B.staff[pg].start, hari: Object.keys(B.att).sort().reverse().slice(0, 45).filter(d => B.att[d].m[pg]).map(d => ({ d, ...B.att[d].m[pg] })), slip: B.slip.filter(s => s.employee_id === pg).sort((x, y) => x.month < y.month ? 1 : -1) };
    if (peran !== 'staf') {
      D.products = Object.fromEntries(Object.entries(B.products).map(([k, p]) => [k, b ? { ...p } : { ...p, buy: undefined }]));
      D.stok = Object.values(B.stok).filter(x => punya(x.o)).map(x => ({ ...x, e: B.exp[x.o + '|' + x.p] || [] }));
      const batas = mundur(45);
      for (const i in B.shifts) { const h = B.shifts[i]; if (!punya(h.outlet) || h.end && (iso(new Date(h.start)) < batas || !b && h.user !== me.id)) continue;
        const m = {}, { tx, ...s } = h; let n = 0; for (const x of tx) if (!x.void) { n++; m[x.pay] = (m[x.pay] || 0) + x.total; }
        D.shifts[i] = { ...s, m, n, v: tx.length - n, ...(h.end ? {} : { t: Object.fromEntries(tx.map(x => [x.id, x])) }) }; }
    }
    if (b) {
      D.sales = [...B.agg].map(([k, r]) => { const [outlet, date] = k.split('|'); return { outlet, date, pos: true, rows: [...r.values()].filter(z => z.q > 0) }; }).filter(x => x.rows.length && punya(x.outlet));
      const ada = new Set(D.sales.map(x => x.outlet + x.date)); D.sales.push(...B.impor.filter(x => punya(x.outlet) && !ada.has(x.outlet + x.date)));
      const J = {}; D.periksa = []; const lama = mundur(14);
      for (const x of B.tx) { if (x.void || !punya(x.outlet)) continue; if (x.date === T) { const h = new Date(x.at).getHours(), k = x.outlet + '|' + h; (J[k] ??= { o: x.outlet, h, t: 0 }).t += x.total; } if (x.flags.length && x.date >= lama) D.periksa.push({ no: x.no, o: x.outlet, at: x.at, total: x.total, flags: x.flags }); }
      D.jam = Object.values(J); D.costs = saring(B.costs, x => punya(x.outlet)); D.staff = saring(B.staff, x => punya(x.outlet)); D.att = B.att; D.reviews = B.reviews; D.targets = saring(B.targets, (x, o) => punya(o));
      D.potong = B.potong.filter(x => punya(x.o)).sort((x, y) => x.d < y.d ? 1 : -1); D.qrisMasalah = []; D.users = peran === 'pemilik' ? B.users : { [me.id]: B.users[me.id] }; D.undangan = peran === 'pemilik' ? B.undangan : []; if (peran === 'pemilik') D.bayaran = B.bayaran;
    }
    simpan = { v: ver, r: peran, D }; return D;
  }

  /* ---- aksi ---- */
  function jual(p, otomatis) {
    const sh = B.shifts[p.shift]; if (!sh || sh.end) return 'Shift sudah ditutup.';
    const o = B.outlets.find(z => z.id === sh.outlet), sub = p.items.reduce((a, i) => a + i.t, 0), flags = []; if (!bos() && p.disc > sub * o.disc / 100 + 1) flags.push('diskon'); if (p.pay === 'QRIS' && o.qris && !otomatis) flags.push('qris_manual');
    const x = { ...p, outlet: sh.outlet, date: hariIni(), disc: p.disc || 0, flags, void: null, voidAt: null, voidBy: null, user: saya().id, items: p.items.map(i => ({ ...i, c: B.products[i.p].buy || 0 })) };
    catat(x); B.tx.unshift(B.tx.pop()); for (const i of x.items) geser(x.outlet, i.p, -i.q); ver++; return null;
  }
  function analitik({ p_from: a, p_to: e, p_outlet: o, p_full: penuh = true }) {
    const m = saya(), L = B.tx.filter(x => x.date >= a && x.date <= e && (!o || x.outlet === o) && (peran === 'pemilik' || x.outlet === m.outlet)), J = {}, Y = {}, V = {}, K = {}, P = {}, r = { n: 0, t: 0, disc: 0, nd: 0, v: 0, vt: 0, i: 0, hari: {}, toko: {} };
    for (const x of L) {
      const q = r.toko[x.outlet] ??= { n: 0, t: 0, v: 0 }, k = K[x.user] ??= { u: x.user, by: B.users[x.user]?.name || '', n: 0, t: 0, disc: 0, v: 0, sh: 0, ss: 0, sel: 0 };
      if (x.void) { r.v++; r.vt += x.total; q.v++; k.v++; const z = V[x.void] ??= { r: x.void, n: 0, t: 0 }; z.n++; z.t += x.total; continue; }
      for (const z of [r, q, k]) { z.n++; z.t += x.total; } r.disc += x.disc; k.disc += x.disc; if (x.disc) r.nd++; r.i += x.items.length; r.hari[x.date] = (r.hari[x.date] || 0) + 1; if (!penuh) continue;
      const w = pukul(x.date, 0).getDay(), h = new Date(x.at).getHours(); for (const z of [J[w + '|' + h] ??= { w, h, n: 0, t: 0 }, Y[x.pay] ??= { k: x.pay, n: 0, t: 0 }]) { z.n++; z.t += x.total; }
      const I = [...new Set(x.items.map(i => i.p))].sort(); I.forEach((p, i) => I.slice(i + 1).forEach(q => { (P[p + '|' + q] ??= { a: p, b: q, n: 0 }).n++; }));
    }
    if (!penuh) return r;
    for (const s of Object.values(B.shifts)) { const d = iso(new Date(s.start)); if (s.end && d >= a && d <= e && K[s.user] && (!o || s.outlet === o)) { const k = K[s.user], z = s.count - s.exp; k.sh++; k.sel += z; if (z) k.ss++; } }
    return { ...r, jam: Object.values(J), bayar: Object.values(Y).sort((x, y) => y.t - x.t), batal: Object.values(V).sort((x, y) => y.n - x.n).slice(0, 8), kasir: Object.values(K).sort((x, y) => y.t - x.t), pasangan: Object.values(P).filter(x => x.n > 2).sort((x, y) => y.n - x.n).slice(0, 10) };
  }
  const RPC = {
    analitik(p, h) { h?.(analitik(p)); },
    tambah_toko({ p }, h) { let id = p.name.toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 16) || 'toko', n = 1; const d = id; while (B.outlets.some(o => o.id === id)) id = d + ++n; B.outlets.push({ id, off: false, tz: 'Asia/Jakarta', logo: null, logoStruk: true }); SIMPAN.outlets(id, p); h?.(id); },
    simpan_logo({ p_outlet, p_img, p_struk }) { const o = B.outlets.find(x => x.id === p_outlet); if (p_img) { o.logo = 'v' + uid(); B.logo[o.logo] = p_img; } else o.logo = null; o.logoStruk = p_struk; },
    logo_toko({ p_ver }, h) { h?.(Object.fromEntries(p_ver.map(v => [v, B.logo[v]]))); },
    identitas(p, h) { h?.(B.ident || { ver: '' }); },
    simpan_identitas({ p }) { const N = { name: 'nama', company: 'usaha', tagline: 'kalimat', show_name: 'tampilNama', logo: 'logo', icon: 'ikon', color: 'warna', accent: 'aksen', headline: 'judul', intro: 'pembuka', whatsapp: 'wa', email: 'email', instagram: 'ig' }; B.ident = { ...B.ident, ...Object.fromEntries(Object.entries(p).map(([k, v]) => [N[k], v])), ver: uid() }; },
    reset_identitas() { B.ident = null; },
    hapus_toko({ p_id }, h) { const o = B.outlets.find(x => x.id === p_id), pakai = L => L.some(x => (x.outlet || x.outlet_id || x.o) === p_id); if (B.outlets.filter(x => !x.off).length < 2) return 'Harus ada minimal satu toko yang buka.'; if (Object.values(B.shifts).some(s => s.outlet === p_id && !s.end)) return 'Masih ada shift yang buka di toko ini. Tutup shiftnya dulu.';
      if (pakai(Object.values(B.staff)) || pakai(Object.values(B.users).filter(u => u.active))) return 'Masih ada pegawai atau pengguna aktif di toko ini. Pindahkan atau nonaktifkan dulu.'; B.undangan = B.undangan.filter(u => u.outlet !== p_id);
      if ([B.shifts, B.costs, B.users, B.stok].some(O => pakai(Object.values(O))) || pakai(B.impor) || pakai(B.slip)) { o.off = true; o.publik = false; h?.('ditutup'); } else { B.outlets = B.outlets.filter(x => x !== o); delete B.targets[p_id]; h?.('dihapus'); } },
    buka_toko({ p_id }) { const o = B.outlets.find(x => x.id === p_id); if (B.outlets.some(x => !x.off && x.name.toLowerCase() === o.name.toLowerCase())) return 'Sudah ada toko bernama ' + o.name + '.'; o.off = false; },
    buka_shift({ p_id, p_outlet, p_cash }) { if (Object.values(B.shifts).some(s => s.outlet === p_outlet && !s.end)) return 'Toko ini sudah punya shift yang buka. Muat ulang halaman.'; const m = saya(); B.shifts[p_id] = { id: p_id, outlet: p_outlet, by: m.name, user: m.id, start: new Date().toISOString(), end: null, modal: p_cash, out: 0, tx: [] }; },
    tutup_shift({ p_id, p_count }) { const s = B.shifts[p_id]; s.exp = laci(s); s.count = p_count; s.end = new Date().toISOString(); },
    kas_keluar({ p_id, p_shift, p_amount, p_note }) { const s = B.shifts[p_shift]; if (p_amount > laci(s)) return 'Uang di laci tidak cukup.'; s.out += p_amount; biaya(p_id, s.outlet, hariIni(), 'Kas kecil', p_amount, p_note, { shift: p_shift }); },
    batal_penjualan({ p_id, p_reason }) { const x = B.tx.find(z => z.id === p_id); if (!x || x.void) return; rekap(x, -1); x.void = p_reason; x.voidAt = new Date().toISOString(); x.voidBy = saya().id; for (const i of x.items) geser(x.outlet, i.p, i.q); },
    buat_undangan({ p_email, p_name, p_role, p_outlet }, h) { if (Object.values(B.users).some(u => u.email === p_email.toLowerCase())) return 'Email ini sudah punya akun.'; const code = uid().replace(/-/g, '').slice(0, 10).toUpperCase(); B.undangan = B.undangan.filter(u => u.email !== p_email.toLowerCase()); B.undangan.push({ email: p_email.toLowerCase(), name: p_name, role: p_role, outlet: p_role === 'pemilik' ? null : p_outlet, code }); h?.(code); },
    atur_pengguna({ p_id, p_name, p_role, p_outlet, p_active }) { Object.assign(B.users[p_id], { name: p_name.trim(), role: p_role, outlet: p_role === 'pemilik' ? null : p_outlet, active: p_active }); },
    impor_penjualan({ p }) { for (const x of p.products) { const { id, ...v } = x; B.products[id] = { code: '', off: false, ...v }; } for (const d of p.days) { B.impor = B.impor.filter(x => x.outlet !== p.outlet || x.date !== d.date); B.impor.push({ outlet: p.outlet, date: d.date, pos: false, rows: d.rows.map(r => ({ p: r.p, q: r.q, t: r.t, h: r.q * (B.products[r.p]?.buy || 0), z: !B.products[r.p]?.buy })) }); for (const r of d.rows) stok(p.outlet, r.p); } },
    daftar_gaji({ p_month }, h) { h?.(Object.entries(B.staff).map(([id, s]) => ({ id, name: s.name, outlet: s.outlet, job: s.role, diatur: !!B.bayaran[id], ...hitungGaji(id, p_month), kasbon: B.kasbon[id] || 0, slip: B.slip.find(z => z.employee_id === id && z.month === p_month) || null })).sort((a, b) => a.outlet.localeCompare(b.outlet) || a.name.localeCompare(b.name))); },
    catat_kasbon({ p_employee, p_amount }) { const s = (B.kasbon[p_employee] || 0) + p_amount; if (s < 0) return 'Pembayaran melebihi sisa kasbon.'; B.kasbon[p_employee] = s; },
    bayar_gaji({ p }, h) { const s = bayar(p.employee, p.month, { bonus: p.bonus, cut: p.cut, kasbon: p.kasbon, note: p.note, sid: p.id }); if (typeof s === 'string') return s; h?.(s); },
    absen({ p }) { const id = Object.keys(B.staff).find(i => B.staff[i].user === saya().id), T = hariIni(), t = new Date(), m = (B.att[T] ??= { m: {} }).m; if (!id) return 'Akun Anda belum dihubungkan ke data pegawai.'; if (p.kind === 'masuk') { const [a, b] = (B.staff[id].start || '23:59').split(':').map(Number); m[id] = { s: t > pukul(T, a * 60 + b + 10) ? 'T' : 'H', in: t.toISOString() }; } else Object.assign(m[id] ??= { s: 'H' }, { out: t.toISOString() }); (B.foto[T + id] ??= []).push({ kind: p.kind, photo: p.foto }); },
    catat_potong({ p }) { const src = B.products[p.pid], H = p.hasil; if (H.some(h => h.p === p.pid)) return 'Hasil potong harus produk yang berbeda dari bahannya.'; if (new Set(H.map(h => h.p)).size < H.length) return 'Ada hasil potong yang ditulis dua kali.'; const kg = H.filter(h => B.products[h.p].unit === 'kg').reduce((a, h) => a + h.q, 0), semua = H.every(h => B.products[h.p].unit === 'kg'); if (src.unit === 'kg' && kg > p.qty) return 'Berat hasil melebihi berat bahan.';
      const c = Math.round(p.qty * (src.buy || 0)), harga = H.every(h => B.products[h.p].sell > 0), nil = H.reduce((a, h) => a + h.q * (harga ? B.products[h.p].sell : 1), 0); geser(p.outlet, p.pid, -p.qty).h = true;
      const hasil = H.map(h => { const P = B.products[h.p], m = Math.round(c * (harga ? P.sell : 1) / nil); geser(p.outlet, h.p, h.q).h = true; if (m) P.buy = m; return { ...h, c: m }; }); B.potong.push({ id: p.id, o: p.outlet, d: p.date, p: p.pid, q: p.qty, c, w: src.unit === 'kg' && semua ? bulat(p.qty - kg) : null, note: '', hasil }); }
  };
  const SIMPAN = {
    products(id, v) { B.products[id] = { off: false, ...B.products[id], ...v }; },
    moves(id, m) { const x = stok(m.outlet, m.pid); if (m.type === 'opname') x.s = m.qty; else if (m.type === 'masuk') { geser(m.outlet, m.pid, m.qty); if (m.buy) B.products[m.pid].buy = m.buy; if (m.exp && m.exp <= mundur(-7)) (B.exp[m.outlet + '|' + m.pid] ??= []).push({ q: m.qty, d: m.exp }); } else { geser(m.outlet, m.pid, -m.qty); if (m.type === 'pindah') geser(m.to, m.pid, m.qty).h = true; } x.h = true; },
    costs(id, v) { B.costs[id] = { ...v }; },
    staff(id, v) { const { pay, ...s } = v; B.staff[id] = { ...B.staff[id], ...s }; if (pay) B.bayaran[id] = { base: pay.base, daily: pay.daily, late: pay.late_cut, absent: pay.absent_cut }; },
    att(d, { id, s }) { const m = (B.att[d] ??= { m: {} }).m; m[id] = { ...m[id], s }; },
    reviews(k, { layanan, kerja, tim, inisiatif }) { B.reviews[k] = { layanan, kerja, tim, inisiatif }; },
    outlets(id, v) { Object.assign(B.outlets.find(o => o.id === id), { name: v.name, address: v.address, phone: v.phone, note: v.receipt_note, disc: v.max_disc_pct, lat: v.lat, lng: v.lng, radius: v.radius_m, qris: v.qris_auto, about: v.about, hours: v.hours, wa: v.whatsapp, maps: v.maps_url, publik: v.is_public }); }
  };
  const HAPUS = {
    products: id => { B.products[id].off = true; }, costs: id => { delete B.costs[id]; }, staff: id => { delete B.staff[id]; },
    potong: id => { const x = B.potong.find(z => z.id === id); geser(x.o, x.p, x.q); for (const h of x.hasil) geser(x.o, h.p, -h.q); B.potong = B.potong.filter(z => z !== x); },
    slip: id => { const s = B.slip.find(z => z.id === id); B.slip = B.slip.filter(z => z !== s); B.kasbon[s.employee_id] = (B.kasbon[s.employee_id] || 0) + s.advance_cut; biayaGaji(s.outlet_id, s.month); }
  };
  const laku = e => { ver++; return e || null; };
  function siluet() { const c = document.createElement('canvas'), g = c.getContext('2d'); c.width = 240; c.height = 320; g.fillStyle = '#cfe3d9'; g.fillRect(0, 0, 240, 320); g.fillStyle = '#0f6b50'; g.beginPath(); g.arc(120, 125, 48, 0, 7); g.fill(); g.beginPath(); g.ellipse(120, 300, 92, 105, 0, 0, 7); g.fill(); g.fillStyle = '#fff'; g.font = '600 20px sans-serif'; g.textAlign = 'center'; g.fillText('Foto contoh', 120, 296); return c.toDataURL('image/jpeg', .8).split(',')[1]; }

  isi();
  return {
    demo: true, siap: true, umur: 0, kunci: 'kingco.demo', get D() { return lihat(); }, get peran() { return peran; }, set peran(p) { peran = p; ver++; },
    muat: async () => true, kirimAntrian: async () => {}, mulai: async () => true, status: () => ({ online: true, tunggu: 0, tolak: [], lama: 0 }),
    jual: async p => jual(p), rpc: async (n, a, h) => n === 'analitik' ? RPC[n](a, h) || null : laku(RPC[n](a, h)), simpan: async (c, id, v) => laku(SIMPAN[c](id, v)), hapus: async (c, id) => laku(HAPUS[c](id)),
    target: async L => { for (const x of L) B.targets[x.outlet_id] = { v: x.monthly }; return laku(); },
    async transaksi({ dari, sampai, no, bayar: b, status, toko, mulai = 0 }) { const m = saya(), L = B.tx.filter(x => (no ? x.no.toLowerCase().includes(no.toLowerCase()) : x.date >= dari && x.date <= sampai) && (toko === 'all' || x.outlet === toko) && (peran === 'pemilik' || x.outlet === m.outlet) && (!b || x.pay === b) && (!status || (status === 'batal' ? x.void : !x.void && (status !== 'periksa' || x.flags.length)))); return { n: L.length, rows: L.slice(mulai, mulai + 50).map(x => ({ ...x, by: B.shifts[x.shift].by, tutup: !!B.shifts[x.shift].end })) }; },
    /* QRIS tiruan: dianggap lunas sekitar 8 detik setelah QR muncul. Isi QR bukan kode pembayaran. */
    async qris({ aksi, p }) { if (aksi === 'buat') { qr = { p, lunas: Date.now() + 8000 }; return { amount: p.items.reduce((a, i) => a + i.t, 0) - p.disc, qr: 'DEMO KINGCO, BUKAN KODE PEMBAYARAN', exp: new Date(Date.now() + 9e5).toISOString() }; } if (aksi === 'batal') { qr = null; return { status: 'batal' }; } if (qr) qr.lunas = 0; return this.statusQris(); },
    async statusQris() { if (!qr || Date.now() < qr.lunas) return { status: 'menunggu' }; const p = qr.p; qr = null; const e = jual(p, true); return { status: 'lunas', note: e }; },
    foto: async (d, id) => B.foto[d + id] || [{ kind: 'masuk', photo: siluet() }],
    async buatAkun({ nama, email, peran: r, toko }) { if (Object.values(B.users).some(u => u.email === email)) return 'Email ini sudah punya akun.'; const id = uid(); B.users[id] = { name: nama, email, role: r, outlet: toko, active: true }; if (r !== 'pemilik') { const k = Object.keys(B.staff).find(i => !B.staff[i].user && B.staff[i].outlet === toko && B.staff[i].name.toLowerCase() === nama.toLowerCase()); if (k) B.staff[k].user = id; else B.staff[uid()] = { name: nama, outlet: toko, role: r[0].toUpperCase() + r.slice(1), start: null, user: id }; } return laku(); },
    masuk: async () => null, daftar: async () => null, sandi: async () => null, keluar: async () => null
  };
})();
try { localStorage.removeItem(Data.kunci); } catch {}   // keranjang demo sebelumnya
/* bilah demo: ganti sudut pandang peran, atau mulai ulang */
document.addEventListener('DOMContentLoaded', () => {
  document.getElementById('dperan').addEventListener('change', e => { Data.peran = e.target.value; Data.ganti(); });
  document.getElementById('dulang').addEventListener('click', () => location.reload());
});
