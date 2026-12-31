'use strict';
/* Menu Analitik. Omzet dan laba dihitung dari data yang sudah ada di perangkat, jadi sama dengan Beranda.
   Jumlah transaksi, jam, cara bayar, kasir, dan barang yang dibeli bersama diambil dari server (supabase/06_analitik.sql). */
window.Analitik = X => {
  const { S, $, esc, nf, rp, rs, qt, tg, tgy, add, diff, dt, today, ic, hampa, kpl, stat, wide, BLN } = X;
  const PER = [['7', '7 hari'], ['30', '30 hari'], ['90', '90 hari'], ['bln', 'Bulan ini'], ['lalu', 'Bulan lalu'], ['atur', 'Pilih tanggal']];
  const HARI = ['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'], HP = ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'], URUT = [1, 2, 3, 4, 5, 6, 0], JAUH = 189;
  const A = S.an = { per: '30', a: '', e: '', ukur: 'omzet', urut: 'omzet', semua: false };
  let sv = { k: '' }, R = null, kini = null, lalu = null, okp = false;
  const nama = p => X.D.products[p]?.name || 'Produk terhapus', unit = p => X.D.products[p]?.unit, pct = (x, d = 0) => nf(x * 100, d) + '%';

  /* ---- periode ---- */
  const bulanAwal = d => d.slice(0, 8) + '01', sebelum = a => bulanAwal(add(a, -1));
  function rentang() {
    const e = X.lastDay(); if (!e) return null;
    if (A.per === 'lalu') { const x = add(bulanAwal(today()), -1), a = bulanAwal(x); return { a, e: x, pa: sebelum(a), pe: add(a, -1) }; }
    if (A.per === 'bln') { const a = bulanAwal(e), pa = sebelum(a); return { a, e, pa, pe: [add(pa, diff(a, e)), add(a, -1)].sort()[0] }; }
    if (A.per === 'atur') { const n = diff(A.a, A.e) + 1; return { a: A.a, e: A.e, pa: add(A.a, -n), pe: add(A.a, -1) }; }
    const n = +A.per; return { a: add(e, 1 - n), e, pa: add(e, 1 - 2 * n), pe: add(e, -n) };
  }
  function olah(a, e) {
    const r = { t: 0, g: 0, hari: {}, prod: {}, toko: {} };
    for (const x of X.sales()) {
      if (x.date < a || x.date > e || !X.inO(x.outlet)) continue;
      const h = r.hari[x.date] ??= { t: 0, g: 0 }, o = r.toko[x.outlet] ??= { t: 0, g: 0, hari: {} }, oh = o.hari[x.date] ??= { t: 0, g: 0 };
      for (const l of x.rows || []) {
        const g = l.t - l.h, z = r.prod[l.p] ??= { t: 0, q: 0, g: 0, c: true };
        for (const w of [r, h, o, oh, z]) { w.t += l.t; w.g += g; }
        z.q += l.q; if (l.z) z.c = false;
      }
    }
    return r;
  }

  /* ---- data server ---- */
  async function muat(paksa) {
    const k = JSON.stringify([R, S.out, X.D.me.id]); if (!paksa && sv.k === k && (sv.busy || !sv.e && Date.now() - sv.at < 3e5)) return;
    const lama = sv.k === k ? sv : null, ini = sv = { k, busy: true, at: Date.now(), d: lama?.d, p: lama?.p }; let d, p;
    const o = S.out === 'all' ? null : S.out;
    const [e1, e2] = await Promise.all([Data.rpc('analitik', { p_from: R.a, p_to: R.e, p_outlet: o }, x => d = x), Data.rpc('analitik', { p_from: R.pa, p_to: R.pe, p_outlet: o, p_full: false }, x => p = x)]);
    if (sv !== ini) return; Object.assign(ini, { busy: false, at: Date.now(), e: (e1 || e2 || (d ? '' : 'Data belum bisa dimuat.')).replace('Gagal menyimpan: ', '') || null }); if (d) { ini.d = d; ini.p = p || null; }
    if (S.tab === 'analitik') gambar();
  }
  const belum = () => /Could not find the function/i.test(sv.e || '');
  const tunggu = () => sv.d ? '' : sv.busy || !sv.e ? '<p class="mut muatan">Memuat…</p>' : belum() ? '<p class="warn">Bagian ini belum aktif. Jalankan file <b>06_analitik.sql</b> satu kali di Supabase, bagian SQL Editor, lalu muat ulang halaman.</p>' : hampa('Bagian ini belum bisa dimuat', esc(sv.e), '<button data-a="an" data-v="ulang">Coba lagi</button>');

  /* ---- potongan tampilan ---- */
  const beda = (x, y, balik) => {
    if (!okp || !(y > 0)) return ''; const p = (x / y - 1) * 100; if (Math.abs(p) < .5) return '<span class="dl"><i>Sama seperti sebelumnya</i></span>';
    return `<span class="dl ${(p > 0) !== !!balik ? 'baik' : 'buruk'}">${ic(p > 0 ? 'naik' : 'turun')}${nf(Math.abs(p), Math.abs(p) < 10 ? 1 : 0)}%</span>`;
  };
  const bilah = (L, f, k = '') => { const m = Math.max(1, ...L.map(x => x.v)); return `<ul class="rows ${k}">` + L.map(x => `<li><div class="r"><span>${esc(x.n)}</span><b>${f(x.v)}</b></div><div class="b"><i style="width:${x.v / m * 100}%"></i></div>${x.k ? `<p class="mut sm">${x.k}</p>` : ''}</li>`).join('') + '</ul>'; };
  const tabel = (H, B, j = 'Lihat sebagai tabel') => `<details class="tbh"><summary>${j}</summary><div class="scroll"><table><thead><tr>${H.map(h => `<th>${h}</th>`).join('')}</tr></thead><tbody>${B.map(r => `<tr>${r.map(c => `<td>${c}</td>`).join('')}</tr>`).join('')}</tbody></table></div></details>`;
  const pilih = (k, L) => `<div class="saring" role="group">${L.map(([v, n]) => `<button data-a="an" data-v="${k}" data-id="${v}" aria-pressed="${A[k] === v}">${n}</button>`).join('')}</div>`;

  /* ---- grafik: garis (periode ini dan sebelumnya) dan batang ---- */
  const GR = new Map();
  const skala = m => { if (!(m > 0)) return [0, 1]; const k = 10 ** Math.floor(Math.log10(m / 3)), s = [1, 2, 2.5, 5, 10].map(x => x * k).find(x => m / x <= 4); return Array.from({ length: Math.ceil(m / s) + 1 }, (_, i) => i * s); };
  const pendek = v => v >= 1e9 ? nf(v / 1e9, 1) + ' M' : v >= 1e6 ? nf(v / 1e6, 1) + ' jt' : v >= 1e4 ? nf(v / 1e3, 0) + ' rb' : nf(v, 1);
  function lukis(id) {
    const g = GR.get(id), E = $(id); if (!g || !E?.clientWidth) return; const W = E.clientWidth, H = g.mini ? 72 : 240, kiri = g.mini ? 2 : 52, bawah = g.mini ? 4 : 26, atas = g.mini ? 6 : 12, n = g.L.length;
    const T = g.mini ? [0, g.max || 1] : skala(Math.max(...g.L.flatMap(x => [x.v || 0, x.p || 0]))), m = T.at(-1), lb = W - kiri - (g.mini ? 6 : 10), w = lb / n, x = i => kiri + (i + .5) * w, y = v => atas + (1 - v / m) * (H - atas - bawah);
    const garis = k => { let s = '', buka = false; g.L.forEach((z, i) => { if (z[k] == null) { buka = false; return; } s += (buka ? 'L' : 'M') + x(i).toFixed(1) + ' ' + y(z[k]).toFixed(1); buka = true; }); return s; };
    const nl = Math.max(2, Math.min(7, Math.floor(lb / 72))), lab = n <= 7 || w > 58 ? g.L.map((_, i) => i) : [...new Set(Array.from({ length: nl }, (_, i) => Math.round(i * (n - 1) / (nl - 1))))];
    const badan = g.jenis === 'batang' ? g.L.map((z, i) => { const t = Math.min(28, w - 4), h = Math.max(0, y(0) - y(z.v || 0)), r = Math.min(4, h, t / 2); return h ? `<path class="btgn${g.on != null && i !== g.on ? ' lain' : ''}" d="M${x(i) - t / 2} ${y(0)}v${-(h - r)}q0 ${-r} ${r} ${-r}h${t - 2 * r}q${r} 0 ${r} ${r}v${h - r}z"/>` : ''; }).join('')
      : `<path class="ars" d="${garis('v')}L${x(g.L.findLastIndex(z => z.v != null))} ${y(0)}L${x(0)} ${y(0)}z"/>${g.L.some(z => z.p != null) ? `<path class="gp" d="${garis('p')}"/>` : ''}<path class="gv" d="${garis('v')}"/>`;
    E.innerHTML = `<svg viewBox="0 0 ${W} ${H}" width="${W}" height="${H}" role="img" tabindex="0" aria-label="${esc(g.judul)}">${g.mini ? '' : T.map(t => `<line x1="${kiri}" x2="${W}" y1="${y(t)}" y2="${y(t)}"/><text x="${kiri - 8}" y="${y(t) + 4}" text-anchor="end">${pendek(t)}</text>`).join('') + lab.map(i => `<text x="${x(i)}" y="${H - 6}" text-anchor="${n <= 7 || w >= 40 ? 'middle' : i === n - 1 ? 'end' : i === 0 ? 'start' : 'middle'}">${esc(g.L[i].x)}</text>`).join('')}${badan}<line class="sorot" y1="${atas}" y2="${y(0)}" visibility="hidden"/><circle class="ttk" r="5" visibility="hidden"/></svg><div class="tipa" hidden></div>`;
    const s = E.firstChild, tip = E.lastChild, sr = s.querySelector('.sorot'), tk = s.querySelector('.ttk'); let kini_ = -1;
    const hilang = () => { kini_ = -1; tip.hidden = true; sr.setAttribute('visibility', 'hidden'); tk.setAttribute('visibility', 'hidden'); s.querySelectorAll('.redup').forEach(z => z.classList.remove('redup')); };
    const lihat = i => { i = Math.max(0, Math.min(n - 1, i)); kini_ = i; const z = g.L[i]; tip.hidden = false; tip.replaceChildren(...[[z.v == null ? '-' : g.f(z.v), z.j || z.x], ...(z.p == null ? [] : [[g.f(z.p), z.pj || 'Sebelumnya', 1]]), ...(z.k ? [['', z.k]] : [])].map(([b, t, l]) => { const d = document.createElement('div'), c = document.createElement('b'), q = document.createElement('span'); c.textContent = b; q.textContent = t; if (l) d.className = 'lalu'; d.append(c, q); return d; }));
      const lw = tip.offsetWidth; tip.style.left = Math.max(0, Math.min(W - lw, x(i) - lw / 2)) + 'px'; if (g.jenis === 'batang') s.querySelectorAll('.btgn').forEach((q, j) => q.classList.toggle('redup', q !== s.querySelectorAll('.btgn')[g.L.slice(0, i).filter(z => z.v > 0).length] || !(z.v > 0)));
      else if (z.v != null) { sr.setAttribute('x1', x(i)); sr.setAttribute('x2', x(i)); sr.setAttribute('visibility', 'visible'); tk.setAttribute('cx', x(i)); tk.setAttribute('cy', y(z.v)); tk.setAttribute('visibility', 'visible'); } };
    s.onpointermove = s.onpointerdown = e => lihat(Math.floor((e.clientX - s.getBoundingClientRect().left - kiri) / w)); s.onpointerleave = hilang; s.onblur = hilang; s.onfocus = () => { if (s.matches(':focus-visible')) lihat(n - 1); };
    s.onkeydown = e => { const g_ = { ArrowLeft: -1, ArrowRight: 1 }[e.key]; if (g_) { e.preventDefault(); lihat((kini_ < 0 ? n - 1 : kini_) + g_); } else if (e.key === 'Escape') hilang(); };
  }
  const grafik = (id, o) => { GR.set(id, o); return `<div class="grf ${o.mini ? 'mini' : ''}" id="${id}"></div>`; };
  /* di atas 45 hari, tiap titik = rata-rata per hari dalam 7 hari, dihitung mundur dari hari terakhir */
  function deret(now, prev, tanpaLalu) {
    const n = diff(R.a, R.e) + 1, np = diff(R.pa, R.pe) + 1, g = n > 45 ? 7 : 1, L = [];
    for (let z = n; z > 0; z -= g) {
      const a = Math.max(0, z - g), hit = (F, awal, batas) => { let t = 0, c = 0; for (let i = a; i < z; i++) if (i < batas) { t += F(add(awal, i)) || 0; c++; } return c ? t / c : null; };
      const d1 = add(R.a, a), d2 = add(R.a, z - 1); L.unshift({ x: tg(d1), j: g > 1 && d1 !== d2 ? tg(d1) + ' – ' + tg(d2) : HARI[dt(d1).getDay()] + ', ' + tg(d1), v: hit(now, R.a, n), p: okp && !tanpaLalu && prev ? hit(prev, R.pa, np) : null, pj: okp && a < np ? tg(add(R.pa, a)) + (g > 1 ? ' – ' + tg(add(R.pa, Math.min(np, z) - 1)) : '') + ', sebelumnya' : '' });
    }
    return L;
  }

  /* ---- bagian ---- */
  const LK = {
    ringkasan() {
      const d = sv.d, p = sv.p, n = diff(R.a, R.e) + 1, tn = v => sv.d ? v() : sv.e ? '-' : '…', s = (l, v, k = '', b = '') => stat(l, v, k + b), aov = d?.n ? d.t / d.n : 0, aop = p?.n ? p.t / p.n : 0, bs = x => x?.n ? x.i / x.n : 0, vr = x => x && x.n + x.v ? x.v / (x.n + x.v) : 0;
      const F = { omzet: ['Omzet', rs, r => q => r.hari[q]?.t], laba: ['Laba kotor', rs, r => q => r.hari[q]?.g], trx: ['Transaksi', v => nf(v, 1), (r, z) => q => z?.hari?.[q]] }[A.ukur], ada = A.ukur !== 'trx' || d, L = ada ? deret(F[2](kini, d), F[2](lalu, p)) : [], mgg = n > 45;
      return `<div class="stats">${s('Omzet', rs(kini.t), rs(kini.t / n) + ' per hari', beda(kini.t, lalu.t))}${s('Laba kotor', rs(kini.g), kini.t ? 'Margin ' + pct(kini.g / kini.t, 1) : '', beda(kini.g, lalu.g))}${s('Transaksi', tn(() => nf(d.n)), tn(() => nf(d.n / n, 0) + ' per hari'), d ? beda(d.n, p?.n) : '')}${s('Rata-rata per transaksi', tn(() => rp(aov)), 'Dari transaksi kasir', d ? beda(aov, aop) : '')}
${s('Jenis barang per transaksi', tn(() => nf(bs(d), 1)), 'Makin tinggi makin baik', d ? beda(bs(d), bs(p)) : '')}${s('Produk terjual', nf(Object.keys(kini.prod).length), 'dari ' + nf(Object.values(X.D.products).filter(x => !x.off).length) + ' produk aktif')}${s('Diskon diberikan', tn(() => rs(d.disc)), tn(() => nf(d.nd) + ' transaksi'), d ? beda(d.disc, p?.disc, 1) : '')}${s('Transaksi batal', tn(() => nf(d.v)), tn(() => pct(vr(d), 1) + ' dari semua, ' + rs(d.vt)), d ? beda(vr(d), vr(p), 1) : '')}</div>
${sv.d ? '' : sv.e ? `<div class="card">${tunggu()}</div>` : ''}
<div class="card">${kpl('Perkembangan ' + F[0].toLowerCase(), pilih('ukur', [['omzet', 'Omzet'], ['laba', 'Laba kotor'], ['trx', 'Transaksi']]), mgg ? 'Rata-rata per hari, tiap 7 hari.' : 'Per hari.')}${ada ? `<p class="lgd"><span><i></i>${tg(R.a)} – ${tg(R.e)}</span>${okp ? `<span class="p"><i></i>${tg(R.pa)} – ${tg(R.pe)}</span>` : ''}</p>` + grafik('gtren', { L, f: F[1], judul: F[0] + ' ' + tg(R.a) + ' sampai ' + tg(R.e) }) + tabel(['Tanggal', F[0], ...(okp ? ['Sebelumnya'] : [])], L.map(z => [z.j, A.ukur === 'trx' ? nf(z.v, 1) : rp(z.v), ...(okp ? [z.p == null ? '-' : A.ukur === 'trx' ? nf(z.p, 1) : rp(z.p)] : [])])) : tunggu()}</div>
<div class="card">${kpl('Yang menonjol', '', 'Disusun otomatis dari angka pada periode ini.')}<ul class="rows sorotan">${sorotan().map(([j, t]) => `<li><b>${j}</b><span>${t}</span></li>`).join('')}</ul></div>`;
    },
    produk() {
      const P = Object.entries(kini.prod).map(([p, z]) => ({ p, ...z, l: lalu.prod[p]?.t || 0, m: z.c && z.t ? z.g / z.t : null })).sort((a, b) => b.t - a.t); if (!P.length) return `<div class="card">${hampa('Belum ada penjualan pada periode ini')}</div>`;
      let k = 0; const K = { A: [0, 0], B: [0, 0], C: [0, 0] }; for (const x of P) { x.kl = k < .8 * kini.t ? 'A' : k < .95 * kini.t ? 'B' : 'C'; k += x.t; K[x.kl][0]++; K[x.kl][1] += x.t; }
      const U = { omzet: x => x.t, laba: x => x.m == null ? -1e15 : x.g, margin: x => x.m ?? -9, ubah: x => x.t - x.l, turun: x => x.l - x.t }, T = [...P].sort((a, b) => U[A.urut](b) - U[A.urut](a)), L = A.semua ? T : T.slice(0, 15);
      const ub = x => !okp ? '-' : x.l ? beda(x.t, x.l) || '-' : '<span class="lc n">Baru terjual</span>', lc = x => `<span class="lc ${x.kl === 'A' ? 'g' : 'n'}">${x.kl}</span>`;
      const G = okp ? [...new Set([...Object.keys(kini.prod), ...Object.keys(lalu.prod)])].map(p => ({ p, d: (kini.prod[p]?.t || 0) - (lalu.prod[p]?.t || 0), t: kini.prod[p]?.t || 0, l: lalu.prod[p]?.t || 0 })) : [], gerak = (q, h) => q.length ? '<ul class="rows">' + q.map(x => `<li><div class="r"><span>${esc(nama(x.p))}</span><b>${x.d > 0 ? '+' : ''}${rs(x.d)}</b></div><p class="mut sm">${rs(x.l)} menjadi ${rs(x.t)}</p></li>`).join('') + '</ul>' : `<p class="mut">${h}</p>`;
      const nk = G.filter(x => x.d > 0).sort((a, b) => b.d - a.d).slice(0, 5), tr = G.filter(x => x.d < 0).sort((a, b) => a.d - b.d).slice(0, 5);
      const st = {}; for (const x of X.D.stok) if (x.s > 0 && X.inO(x.o) && X.OUT.some(([o]) => o === x.o)) st[x.p] = (st[x.p] || 0) + x.s;
      const dm = Object.entries(st).filter(([p]) => !kini.prod[p] && X.D.products[p] && !X.D.products[p].off).map(([p, q]) => ({ p, q, v: q * (+X.D.products[p].buy || 0) })).sort((a, b) => b.v - a.v);
      return `<div class="card">${kpl('Kinerja produk', '<button data-a="an" data-v="csv">Unduh CSV</button>', P.length + ' produk terjual pada periode ini.')}<div class="alat">${pilih('urut', [['omzet', 'Omzet'], ['laba', 'Laba kotor'], ['margin', 'Margin'], ...(okp ? [['ubah', 'Paling naik'], ['turun', 'Paling turun']] : [])])}</div>${wide() ? `<div class="scroll"><table class="hov"><thead><tr><th>Produk</th><th class="l">Kelas</th><th>Terjual</th><th>Omzet</th><th>Bagian</th><th>Laba kotor</th><th>Margin</th><th>Perubahan</th></tr></thead><tbody>${L.map(x => `<tr><td><b>${esc(nama(x.p))}</b></td><td class="l">${lc(x)}</td><td>${qt(x.q, unit(x.p))}</td><td>${rp(x.t)}</td><td>${pct(x.t / kini.t, 1)}</td><td>${x.m == null ? '-' : rp(x.g)}</td><td>${x.m == null ? '-' : pct(x.m, 1)}</td><td>${ub(x)}</td></tr>`).join('')}</tbody></table></div>`
        : '<ul class="rows">' + L.map(x => `<li><div class="r"><span><b>${esc(nama(x.p))}</b></span><b>${rs(x.t)}</b></div><div class="r sm tengah"><span class="mut">${qt(x.q, unit(x.p))}, ${x.m == null ? 'harga beli belum diisi' : 'margin ' + pct(x.m)}</span><span class="lcs rapat">${lc(x)}${ub(x) === '-' ? '' : ub(x)}</span></div></li>`).join('') + '</ul>'}${T.length > 15 ? `<div class="act"><button data-a="an" data-v="semua">${A.semua ? 'Tampilkan 15 teratas' : 'Tampilkan semua ' + T.length + ' produk'}</button></div>` : ''}</div>
<div class="card">${kpl(`${K.A[0]} dari ${P.length} produk menghasilkan ${pct(K.A[1] / kini.t)} omzet`, '', 'Kelas dibagi menurut sumbangan omzet.')}<ul class="rows tigak">${[['A', 'Penyumbang utama', 'Jangan sampai habis.'], ['B', 'Pendukung', 'Pertahankan stok secukupnya.'], ['C', 'Sumbangan kecil', 'Tinjau apakah masih perlu dijual.']].map(([x, j, t]) => `<li><div class="r"><span><b>Kelas ${x}</b>, ${j.toLowerCase()}</span><b>${pct(K[x][1] / kini.t)}</b></div><div class="b"><i style="width:${K[x][1] / kini.t * 100}%"></i></div><p class="mut sm">${K[x][0]} produk. ${t}</p></li>`).join('')}</ul></div>
${okp ? `<div class="g2"><div class="card">${kpl('Omzet paling naik')}${gerak(nk, 'Tidak ada yang naik.')}</div><div class="card">${kpl('Omzet paling turun')}${gerak(tr, 'Tidak ada yang turun.')}</div></div>` : ''}
<div class="g2"><div class="card">${kpl('Sering dibeli bersama', '', 'Barang yang paling sering ada di struk yang sama.')}${sv.d ? sv.d.pasangan.length ? '<ul class="rows">' + sv.d.pasangan.slice(0, 8).map(x => `<li><div class="r"><span>${esc(nama(x.a))} + ${esc(nama(x.b))}</span><b>${nf(x.n)} kali</b></div></li>`).join('') + '</ul>' : '<p class="mut">Belum ada pasangan barang yang berulang.</p>' : tunggu()}</div>
<div class="card">${kpl('Ada stok, tidak terjual', '', dm.length ? `${dm.length} produk, modal tertahan ${rs(dm.reduce((a, x) => a + x.v, 0))}.` : '')}${dm.length ? '<ul class="rows">' + dm.slice(0, 8).map(x => `<li><div class="r"><span>${esc(nama(x.p))}<br><span class="mut sm">Stok ${qt(x.q, unit(x.p))}</span></span><b>${x.v ? rs(x.v) : '-'}</b></div></li>`).join('') + '</ul>' : '<p class="mut">Semua produk yang ada stoknya terjual pada periode ini.</p>'}</div></div>`;
    },
    waktu() {
      const c = Array(7).fill(0), t = Array(7).fill(0); for (const q in kini.hari) { const w = dt(q).getDay(); c[w]++; t[w] += kini.hari[q].t; }
      const v = t.map((x, i) => c[i] ? x / c[i] : 0), bi = v.indexOf(Math.max(...v)), d = sv.d; let peta = tunggu(), jm = tunggu();
      if (d) {
        if (!d.jam.length) peta = jm = '<p class="mut">Belum ada transaksi kasir pada periode ini.</p>';
        else {
          const M = {}, J = {}, hr = Array(7).fill(0); for (let q = R.a; q <= R.e; q = add(q, 1)) hr[dt(q).getDay()]++;
          for (const x of d.jam) { M[x.w + '|' + x.h] = { t: x.t / hr[x.w], n: x.n / hr[x.w] }; const j = J[x.h] ??= { t: 0, n: 0 }; j.t += x.t; j.n += x.n; }
          const hs = Object.keys(J).map(Number), H = Array.from({ length: Math.max(...hs) - Math.min(...hs) + 1 }, (_, i) => Math.min(...hs) + i), mx = Math.max(...Object.values(M).map(x => x.t)), jj = h => String(h).padStart(2, '0'), sel = (w, h) => { const x = M[w + '|' + h], b = x ? Math.max(1, Math.ceil(x.t / mx * 5)) : 0; return `<td><button class="kt k${b}" data-t="${HARI[w]}, ${jj(h)}.00–${jj(h + 1)}.00" data-n="${x ? rs(x.t) + ', ' + nf(x.n, 1) + ' transaksi' : 'Tidak ada transaksi'}" aria-label="${HARI[w]} jam ${h}, ${x ? rs(x.t) : 'tidak ada transaksi'}" tabindex="-1"></button></td>`; };
          const ld = wide(), top = Object.entries(M).sort((a, b) => b[1].t - a[1].t)[0], [tw, th] = top[0].split('|').map(Number), nd = diff(R.a, R.e) + 1, LJ = H.map(h => ({ x: jj(h), j: `${jj(h)}.00–${jj(h + 1)}.00`, v: (J[h]?.t || 0) / nd, k: nf((J[h]?.n || 0) / nd, 1) + ' transaksi per hari' })), bj = LJ.reduce((a, x, i) => x.v > LJ[a].v ? i : a, 0);
          peta = kpl(`Paling ramai ${HARI[tw]} pukul ${jj(th)}.00–${jj(th + 1)}.00`, '', 'Rata-rata omzet per jam. Dipakai untuk mengatur jadwal pegawai dan jam promosi.') + `<div class="peta" id="peta"><table><thead><tr><th></th>${ld ? H.map(h => `<th>${jj(h)}</th>`).join('') : URUT.map(w => `<th>${HP[w]}</th>`).join('')}</tr></thead><tbody>${ld ? URUT.map(w => `<tr><th>${HARI[w]}</th>${H.map(h => sel(w, h)).join('')}</tr>`).join('') : H.map(h => `<tr><th>${jj(h)}</th>${URUT.map(w => sel(w, h)).join('')}</tr>`).join('')}</tbody></table><div class="tipa" hidden></div></div><p class="ket5"><span>Sepi</span>${[1, 2, 3, 4, 5].map(i => `<i class="kt k${i}"></i>`).join('')}<span>Ramai</span></p>` + tabel(['Hari', ...H.map(jj)], URUT.map(w => [HARI[w], ...H.map(h => M[w + '|' + h] ? rs(M[w + '|' + h].t) : '-')]));
          jm = grafik('gjam', { jenis: 'batang', L: LJ, f: rs, on: bj, judul: 'Rata-rata omzet per jam' });
        }
      }
      const B = {}; for (const x of X.sales()) if (X.inO(x.outlet)) for (const l of x.rows || []) { const b = B[x.date.slice(0, 7)] ??= { t: 0, g: 0 }; b.t += l.t; b.g += l.t - l.h; }
      const bl = Object.keys(B).sort().filter(m => m + '-01' >= add(today(), -JAUH) && m < today().slice(0, 7) || m === today().slice(0, 7)), LB = bl.map(m => ({ x: BLN[+m.slice(5) - 1], j: BLN[+m.slice(5) - 1] + ' ' + m.slice(0, 4) + (m === today().slice(0, 7) ? ', masih berjalan' : ''), v: B[m].t, k: 'Laba kotor ' + rs(B[m].g) }));
      return `<div class="card">${peta}</div><div class="g2"><div class="card">${kpl('Omzet per jam', '', 'Rata-rata per hari.')}${jm}</div><div class="card">${kpl('Omzet per hari', '', 'Rata-rata per hari dalam seminggu.')}${grafik('ghari', { jenis: 'batang', L: URUT.map(i => ({ x: HP[i], j: HARI[i], v: v[i], k: c[i] + ' hari tercatat' })), f: rs, on: URUT.indexOf(bi), judul: 'Rata-rata omzet per hari dalam seminggu' })}</div></div>
<div class="card">${kpl('Omzet per bulan', '', 'Beberapa bulan terakhir, tidak mengikuti periode di atas. Bulan ini masih berjalan.')}${grafik('gbln', { jenis: 'batang', L: LB, f: rs, judul: 'Omzet per bulan' })}${tabel(['Bulan', 'Omzet', 'Laba kotor', 'Margin'], bl.map(m => [BLN[+m.slice(5) - 1] + ' ' + m.slice(0, 4), rp(B[m].t), rp(B[m].g), B[m].t ? pct(B[m].g / B[m].t, 1) : '-']))}</div>`;
    },
    toko() {
      if (S.out !== 'all') return `<div class="card">${hampa('Perbandingan toko perlu semua usaha', 'Saat ini hanya satu toko yang dipilih.', '<button class="go" data-a="out" data-v="all">Lihat semua usaha</button>')}</div>`;
      const L = X.lapToko(o => kini.toko[o]).map(([o, n]) => { const z = kini.toko[o] || { t: 0, g: 0, hari: {} }, c = X.sum(R.a, R.e, o).c, s = sv.d?.toko?.[o]; return { o, n, ...z, c, b: z.g - c, l: lalu.toko[o]?.t || 0, s }; }).sort((a, b) => b.t - a.t);
      const D_ = L.map(x => ({ ...x, d: deret(q => x.hari[q]?.t, q => lalu.toko[x.o]?.hari[q]?.t) })), mx = Math.max(1, ...D_.flatMap(x => x.d.flatMap(z => [z.v || 0, z.p || 0]))), S_ = f => sv.d ? f() : sv.e ? '-' : '…';
      return `<div class="card">${kpl('Perbandingan toko', '', 'Laba bersih sudah dikurangi pengeluaran toko, belum termasuk pengeluaran kantor pusat.')}${wide() ? `<div class="scroll"><table class="hov"><thead><tr><th>Toko</th><th>Omzet</th><th>Bagian</th><th>Perubahan</th><th>Margin</th><th>Laba bersih</th><th>Transaksi</th><th>Per transaksi</th></tr></thead><tbody>${L.map(x => `<tr><td><b>${esc(x.n)}</b></td><td>${rp(x.t)}</td><td>${kini.t ? pct(x.t / kini.t) : '-'}</td><td>${beda(x.t, x.l) || '-'}</td><td>${x.t ? pct(x.g / x.t, 1) : '-'}</td><td class="${x.b < 0 ? 'red' : ''}">${rp(x.b)}</td><td>${S_(() => nf(x.s?.n || 0))}</td><td>${S_(() => x.s?.n ? rp(x.s.t / x.s.n) : '-')}</td></tr>`).join('')}</tbody></table></div>`
        : '<ul class="rows">' + L.map(x => `<li><div class="r"><b>${esc(x.n)}</b><b>${rs(x.t)}</b></div><div class="b"><i style="width:${x.t / (L[0].t || 1) * 100}%"></i></div><p class="mut sm">Margin ${x.t ? pct(x.g / x.t, 1) : '-'}, laba bersih ${rs(x.b)}${x.s?.n ? `, ${nf(x.s.n)} transaksi rata-rata ${rs(x.s.t / x.s.n)}` : ''}</p>${beda(x.t, x.l)}</li>`).join('') + '</ul>'}${sv.e ? `<div class="jrk">${tunggu()}</div>` : ''}</div>
<div class="card">${kpl('Perkembangan omzet tiap toko', '', 'Skala semua grafik sama, jadi tingginya bisa dibandingkan.')}${okp ? `<p class="lgd"><span><i></i>Periode ini</span><span class="p"><i></i>Sebelumnya</span></p>` : ''}<div class="kecil">${D_.map((x, i) => `<div><div class="r"><b>${esc(x.n)}</b>${beda(x.t, x.l)}</div><p class="mut sm">${rs(x.t)}</p>${grafik('gt' + i, { mini: true, L: x.d, f: rs, max: mx, judul: 'Omzet ' + x.n })}</div>`).join('')}</div></div>`;
    },
    kasir() {
      if (!sv.d) return `<div class="card">${tunggu()}</div>`; const d = sv.d, K = d.kasir, vr = x => x.n + x.v ? x.v / (x.n + x.v) : 0, sl = x => !x.sh ? '-' : !x.ss ? '<span class="lc g">Cocok</span>' : `<span class="lc ${x.sel < 0 ? 'm' : 'a'}">${x.sel > 0 ? '+' : ''}${rp(x.sel)}</span>`;
      if (!d.n && !d.v) return `<div class="card">${hampa('Belum ada transaksi kasir pada periode ini', 'Penjualan hasil impor tidak punya data kasir dan cara bayar.')}</div>`;
      return `<div class="g2"><div class="card">${kpl('Cara bayar')}${bilah(d.bayar.map(x => ({ n: x.k, v: x.t, k: `${pct(x.t / d.t)} omzet, ${nf(x.n)} transaksi, rata-rata ${rp(x.t / x.n)}` })), rs)}</div>
<div class="card">${kpl('Transaksi dibatalkan', '', `${nf(d.v)} transaksi, ${pct(vr(d), 1)} dari semua, nilainya ${rs(d.vt)}.`)}${d.batal.length ? bilah(d.batal.map(x => ({ n: x.r, v: x.n, k: rs(x.t) })), v => nf(v) + ' kali') : '<p class="mut">Tidak ada transaksi yang dibatalkan.</p>'}</div></div>
<div class="card">${kpl('Kinerja kasir', '', 'Selisih kas dihitung dari shift yang sudah ditutup pada periode ini.')}${wide() ? `<div class="scroll"><table class="hov"><thead><tr><th>Kasir</th><th>Transaksi</th><th>Omzet</th><th>Per transaksi</th><th>Diskon</th><th>Dibatalkan</th><th>Shift</th><th>Selisih kas</th></tr></thead><tbody>${K.map(x => `<tr><td><b>${esc(x.by)}</b></td><td>${nf(x.n)}</td><td>${rp(x.t)}</td><td>${x.n ? rp(x.t / x.n) : '-'}</td><td>${x.disc ? rp(x.disc) : '-'}</td><td>${x.v ? nf(x.v) + ' (' + pct(vr(x), 1) + ')' : '-'}</td><td>${nf(x.sh)}</td><td>${sl(x)}</td></tr>`).join('')}</tbody></table></div>`
        : '<ul class="rows">' + K.map(x => `<li><div class="r"><b>${esc(x.by)}</b><b>${rs(x.t)}</b></div><p class="mut sm">${nf(x.n)} transaksi${x.n ? ', rata-rata ' + rs(x.t / x.n) : ''}</p><p class="mut sm">Diskon ${rs(x.disc)}, batal ${nf(x.v)} (${pct(vr(x), 1)})</p><div class="r sm tengah"><span class="mut">Selisih kas ${x.sh} shift</span>${sl(x)}</div></li>`).join('') + '</ul>'}</div>`;
    }
  };

  /* kalimat pendek dari angka yang ada; tidak menebak penyebab */
  function sorotan() {
    const L = [], hh = Object.entries(kini.hari).sort((a, b) => b[1].t - a[1].t), P = Object.entries(kini.prod).sort((a, b) => b[1].t - a[1].t), d = sv.d; if (!P.length) return [['Penjualan', 'Belum ada penjualan pada periode ini.']];
    if (okp && lalu.t) { const s = kini.t - lalu.t; let t = `Omzet ${s >= 0 ? 'naik' : 'turun'} ${rs(Math.abs(s))} dari periode sebelumnya.`; if (S.out === 'all' && X.OUT.length > 1) { const T = X.lapToko(o => kini.toko[o] || lalu.toko[o]).map(([o, n]) => [n, (kini.toko[o]?.t || 0) - (lalu.toko[o]?.t || 0)]).sort((a, b) => s >= 0 ? b[1] - a[1] : a[1] - b[1])[0]; if (T && T[1] * s > 0) t += ` Perubahan terbesar di ${esc(T[0])}, ${s >= 0 ? 'naik' : 'turun'} ${rs(Math.abs(T[1]))}.`; } L.push(['Omzet', t]); }
    L.push(['Hari terbaik', `${HARI[dt(hh[0][0]).getDay()]}, ${tgy(hh[0][0])}, dengan omzet ${rs(hh[0][1].t)}.`]);
    if (d?.jam.length) { const J = {}; for (const x of d.jam) J[x.h] = (J[x.h] || 0) + x.t; const [h, t] = Object.entries(J).sort((a, b) => b[1] - a[1])[0]; L.push(['Jam tersibuk', `Pukul ${String(h).padStart(2, '0')}.00–${String(+h + 1).padStart(2, '0')}.00 menyumbang ${pct(t / d.t)} omzet kasir.`]); }
    L.push(['Produk utama', `${esc(nama(P[0][0]))} menyumbang ${pct(P[0][1].t / kini.t, 1)} omzet.`]);
    if (okp) { const G = Object.keys({ ...kini.prod, ...lalu.prod }).map(p => [p, (kini.prod[p]?.t || 0) - (lalu.prod[p]?.t || 0)]).sort((a, b) => a[1] - b[1]); if (G[0]?.[1] < 0) L.push(['Perlu dilihat', `Penjualan ${esc(nama(G[0][0]))} paling banyak turun, berkurang ${rs(-G[0][1])}.`]); }
    const m = P.slice(0, 10).filter(x => x[1].c && x[1].t).sort((a, b) => a[1].g / a[1].t - b[1].g / b[1].t)[0]; if (m && P.length > 3) L.push(['Margin tertipis', `Di antara 10 produk terlaris, ${esc(nama(m[0]))} paling tipis, ${pct(m[1].g / m[1].t, 1)}.`]);
    if (d?.pasangan.length) L.push(['Dibeli bersama', `${esc(nama(d.pasangan[0].a))} dan ${esc(nama(d.pasangan[0].b))} ada di ${nf(d.pasangan[0].n)} struk yang sama.`]);
    return L;
  }

  /* ---- rangka dan aksi ---- */
  function gambar() {
    const k = X.sub('analitik'), E = $('an-' + k); if (!E) return; const buka = [...E.querySelectorAll('details')].map(x => x.open), fk = document.activeElement?.closest?.('#an-' + k + ' [data-a=an]')?.dataset, per = $('anp');
    per.querySelectorAll('button').forEach(b => b.setAttribute('aria-pressed', b.dataset.id === A.per)); $('antgl').hidden = A.per !== 'atur';
    if (!R) { $('ank').textContent = ''; E.innerHTML = `<div class="card">${hampa('Belum ada data untuk dianalisis', 'Analitik muncul setelah ada penjualan pertama, dari kasir atau dari impor.')}</div>`; return; }
    if (A.per === 'atur') { $('ana').value = A.a; $('ane').value = A.e; }
    $('ank').textContent = `${tgy(R.a)} – ${tgy(R.e)}. ` + (okp ? `Dibandingkan dengan ${tgy(R.pa)} – ${tgy(R.pe)}.` : 'Belum ada periode pembanding yang lengkap.');
    GR.clear(); E.innerHTML = LK[k](); E.querySelectorAll('details').forEach((x, i) => { if (buka[i]) x.open = true; }); for (const id of GR.keys()) lukis(id);
    if (fk) E.querySelector(`[data-a=an][data-v="${fk.v}"]${fk.id ? `[data-id="${fk.id}"]` : ''}`)?.focus({ preventScroll: true });
    const pt = $('peta'); if (pt) { const tip = pt.lastElementChild, lh = e => { const b = e.target.closest?.('.kt'); if (!b) { tip.hidden = true; return; } const c = document.createElement('b'), q = document.createElement('span'); c.textContent = b.dataset.n; q.textContent = b.dataset.t; const w = document.createElement('div'); w.append(c, q); tip.replaceChildren(w); tip.hidden = false; const r = pt.getBoundingClientRect(), z = b.getBoundingClientRect(); tip.style.left = Math.max(0, Math.min(r.width - tip.offsetWidth, z.left - r.left + z.width / 2 - tip.offsetWidth / 2)) + 'px'; tip.style.top = z.top - r.top - tip.offsetHeight - 6 + 'px'; }; pt.onpointerover = lh; pt.onclick = lh; pt.onpointerleave = () => { tip.hidden = true; }; }
  }
  function isi() {
    R = rentang(); if (R) { kini = olah(R.a, R.e); lalu = olah(R.pa, R.pe); const n = Object.keys(kini.hari).length; okp = n > 0 && R.pa >= add(today(), -JAUH - 1) && Object.keys(lalu.hari).length >= n * .8; muat(); }
    gambar();
  }
  function unduh() {
    const q = s => { s = String(s ?? ''); if (/^[=+\-@]/.test(s) && isNaN(s)) s = "'" + s; return '"' + s.replace(/"/g, '""') + '"'; }, b = x => String(Math.round(x * 100) / 100).replace('.', ',');
    const T = [['Produk', 'Satuan', 'Terjual', 'Omzet', 'Laba kotor', 'Margin (%)', 'Omzet periode sebelumnya'], ...Object.entries(kini.prod).sort((x, y) => y[1].t - x[1].t).map(([p, z]) => [nama(p), unit(p), b(z.q), b(z.t), z.c ? b(z.g) : '', z.c && z.t ? b(z.g / z.t * 100) : '', okp ? b(lalu.prod[p]?.t || 0) : ''])];
    const l = document.createElement('a'); l.href = URL.createObjectURL(new Blob(['\ufeff' + T.map(r => r.map(q).join(';')).join('\r\n')], { type: 'text/csv' })); l.download = `${Identitas.berkas()}-produk-${R.a}-${R.e}.csv`; l.click(); setTimeout(() => URL.revokeObjectURL(l.href), 5e3);
  }
  return {
    isi, lukis: () => { for (const id of GR.keys()) lukis(id); },
    alat: () => `<div class="alt"><div class="per" id="anp" role="group" aria-label="Periode">${PER.map(([k, n]) => `<button data-a="an" data-v="per" data-id="${k}" aria-pressed="${A.per === k}">${n}</button>`).join('')}</div><div id="antgl" ${A.per === 'atur' ? '' : 'hidden'}><label>Dari<input type="date" id="ana" min="${add(today(), -JAUH)}" max="${today()}"></label><label>Sampai<input type="date" id="ane" min="${add(today(), -JAUH)}" max="${today()}"></label></div></div><p class="mut sm" id="ank" aria-live="polite"></p>`,
    klik(v, id) {
      if (v === 'ulang') { muat(true); return gambar(); } if (v === 'csv') return unduh(); if (v === 'semua') { A.semua = !A.semua; return gambar(); }
      if (v === 'per') { if (id === 'atur' && A.per !== 'atur') { A.a = R?.a || add(today(), -29); A.e = R?.e || today(); if (A.a < add(today(), -JAUH)) A.a = add(today(), -JAUH); } A.per = id; return isi(); }
      A[v] = id; gambar();
    },
    ubah(t) { const k = t.id === 'ana' ? 'a' : 'e', min = add(today(), -JAUH); if (!t.value || t.value < min || t.value > today()) { t.value = A[k]; return; } A[k] = t.value; if (A.a > A.e) A[k === 'a' ? 'e' : 'a'] = t.value; isi(); }
  };
};
