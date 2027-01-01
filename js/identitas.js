'use strict';
/* Identitas aplikasi: nama, logo, ikon, dan warna yang diatur pemilik di Pengaturan > Identitas aplikasi.
   Dipasang dari salinan di perangkat lebih dulu supaya tidak berkedip, lalu dicocokkan dengan server.
   Dipakai aplikasi, halaman masuk, halaman depan, dan demo. Tanpa pengaturan, semuanya memakai BAWAAN. */
window.Identitas = (() => {
  const demo = 'demo' in document.currentScript.dataset, KUNCI = 'kingco.identitas', KLOGO = 'kingco.logo', akar = document.documentElement;
  const BAWAAN = { ver: '', nama: 'Kingco', usaha: 'Kingco Management', kalimat: '', tampilNama: true, logo: null, ikon: null, warna: '', aksen: '', judul: '', pembuka: '', wa: '', email: '', ig: '' };
  const KALIMAT = 'Kasir, stok, dan laporan semua toko dalam satu tempat.';
  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const baca = k => { if (demo) return null; try { return JSON.parse(localStorage.getItem(k)); } catch { return null; } };
  const tulis = (k, v) => { if (!demo) try { v ? localStorage.setItem(k, JSON.stringify(v)) : localStorage.removeItem(k); } catch { } };
  let kini = { ...BAWAAN, ...baca(KUNCI) }, siap, logo = baca(KLOGO) || {};

  /* ---------- warna: diturunkan dari satu warna pilihan, dan digeser sampai tulisannya terbaca ---------- */
  const lin = v => v <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4, gam = v => v <= .0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - .055;
  const rgb = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255);
  const terang = h => { const [r, g, b] = rgb(h).map(lin); return .2126 * r + .7152 * g + .0722 * b; };
  const kontras = (a, b) => { const x = terang(a), y = terang(b); return (Math.max(x, y) + .05) / (Math.min(x, y) + .05); };
  function lch(h) {
    const [r, g, b] = rgb(h).map(lin), l = Math.cbrt(.4122214708 * r + .5363325363 * g + .0514459929 * b), m = Math.cbrt(.2119034982 * r + .6806995451 * g + .1073969566 * b), s = Math.cbrt(.0883024619 * r + .2817188376 * g + .6299787005 * b);
    const A = 1.9779984951 * l - 2.428592205 * m + .4505937099 * s, B = .0259040371 * l + .7827717662 * m - .808675766 * s; return [.2104542553 * l + .793617785 * m - .0040720468 * s, Math.hypot(A, B), Math.atan2(B, A)];
  }
  function hex(L, C, H) {
    for (; ; C -= .004) {
      const a = Math.max(0, C) * Math.cos(H), b = Math.max(0, C) * Math.sin(H), l = (L + .3963377774 * a + .2158037573 * b) ** 3, m = (L - .1055613458 * a - .0638541728 * b) ** 3, s = (L - .0894841775 * a - 1.291485548 * b) ** 3;
      const v = [4.0767416621 * l - 3.3077115913 * m + .2309699292 * s, -1.2684380046 * l + 2.6097574011 * m - .3413193965 * s, -.0041960863 * l - .7034186147 * m + 1.707614701 * s];
      if (C <= 0 || v.every(x => x >= -.0005 && x <= 1.0005)) return '#' + v.map(x => Math.round(Math.min(1, Math.max(0, gam(Math.max(0, x)))) * 255).toString(16).padStart(2, '0')).join('');
    }
  }
  const geser = (L, C, H, d, ok) => { let h = hex(L, C, H); while (!ok(h) && (d < 0 ? L > .02 : L < .99)) h = hex(L += d, C, H); return [h, L]; };
  const VAR = ['--hd', '--hd2', '--hdm', '--hdg', '--bar', '--bar2', '--on', '--lembut', '--fok', '--wk', '--lain', '--k1', '--k2', '--k3', '--k4', '--k5', '--aks', '--aks2', '--aksi'];
  function tema(warna, aksen) {
    const T = {}, ld = (a, b) => `light-dark(${a},${b})`; let hd = '#0b3b2e';
    if (warna) {
      const [L, C, H] = lch(warna), c = x => Math.min(C, x), [bar, lb] = geser(Math.min(L, .66), C, H, -.01, h => kontras(h, '#ffffff') >= 4.6), [bg, lg] = geser(Math.max(L, .74), c(.16), H, .01, h => kontras(h, '#181d1b') >= 7);
      hd = hex(Math.max(.2, Math.min(L, .33)), c(.12), H);
      Object.assign(T, { '--hd': hd, '--hd2': hex(Math.max(.2, Math.min(L, .33)) + .09, c(.12), H), '--hdm': hex(.86, c(.04), H), '--hdg': hex(.8, c(.12), H), '--bar': ld(bar, bg), '--bar2': ld(hex(lb - .07, C, H), hex(Math.min(.95, lg + .05), c(.13), H)), '--on': ld('#fff', hex(.2, c(.04), H)),
        '--lembut': ld(hex(.95, c(.028), H), hex(.3, c(.045), H)), '--fok': hex(.68, c(.13), H), '--wk': ld(hex(.89, c(.045), H), hex(.38, c(.05), H)), '--lain': ld(hex(.8, c(.07), H), hex(.5, c(.08), H)),
        '--k1': ld(hex(.93, c(.03), H), hex(.32, c(.04), H)), '--k2': ld(hex(.84, c(.07), H), hex(.42, c(.07), H)), '--k3': ld(hex(.73, c(.11), H), hex(.53, c(.1), H)), '--k4': ld(hex(.6, c(.15), H), hex(.66, c(.13), H)), '--k5': ld(hex(.42, c(.16), H), hex(.85, c(.11), H)) });
      if (!aksen) aksen = hex(.9, c(.1), H);
    }
    if (aksen) { const [L, C, H] = lch(aksen), [a, l] = geser(L, C, H, .01, h => kontras(h, hd) >= 3), g = hex(.24, Math.min(C, .06), H); Object.assign(T, { '--aks': a, '--aks2': hex(Math.min(.98, l + .04), C * .8, H), '--aksi': kontras(g, a) >= 4.5 ? g : kontras('#ffffff', a) > kontras('#000000', a) ? '#ffffff' : '#000000' }); }
    return T;
  }

  /* ---------- tanda merek ---------- */
  const inisial = n => ([...String(n).trim()][0] || 'K').toUpperCase();
  const isiTanda = () => inisial(kini.nama) === 'K' ? '<path d="M176 128v256M334 128 184 262l160 122"/>' : `<text x="256" y="354" text-anchor="middle">${esc(inisial(kini.nama))}</text>`;
  const tanda = () => kini.logo ? `<img class="logo gbr" src="${esc(kini.logo)}" alt="${kini.tampilNama ? '' : esc(kini.nama)}">` : `<svg class="logo" viewBox="0 0 512 512" aria-hidden="true"><rect width="512" height="512" rx="120"/>${isiTanda()}</svg>`;
  const merek = () => tanda() + (kini.logo && !kini.tampilNama ? '' : esc(kini.nama));
  const ubahan = () => !!(kini.logo || kini.ikon || kini.warna || kini.aksen || kini.nama !== BAWAAN.nama);
  const svgIkon = () => { const T = tema(kini.warna, kini.aksen), a = T['--aks'] || '#c6f27a'; return 'data:image/svg+xml,' + encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512"><rect width="512" height="512" fill="${T['--hd'] || '#0b3b2e'}"/>${inisial(kini.nama) === 'K' ? `<path d="M176 128v256M334 128 184 262l160 122" fill="none" stroke="${a}" stroke-width="54"/>` : `<text x="256" y="354" text-anchor="middle" font-family="Plus Jakarta Sans,Inter,Arial,sans-serif" font-weight="800" font-size="280" fill="${a}">${esc(inisial(kini.nama))}</text>`}</svg>`); };

  /* ---------- gambar ---------- */
  const muatGambar = u => new Promise((ok, no) => { const i = new Image(); i.onload = () => ok(i); i.onerror = no; i.src = u; });
  function kanvas(i, w, h, W = w, H = h, latar) { const c = document.createElement('canvas'), g = c.getContext('2d', { willReadFrequently: true }); c.width = Math.round(W); c.height = Math.round(H); if (latar) { g.fillStyle = latar; g.fillRect(0, 0, c.width, c.height); } g.imageSmoothingQuality = 'high'; g.drawImage(i, (c.width - w) / 2, (c.height - h) / 2, w, h); return c; }
  async function persegi(u, sisi = 256) { const i = await muatGambar(u), w = i.naturalWidth || 512, h = i.naturalHeight || 512, k = sisi * .9 / Math.max(w, h); return (w === h ? kanvas(i, sisi, sisi, sisi, sisi, '#fff') : kanvas(i, w * k, h * k, sisi, sisi, '#fff')).toDataURL('image/png'); }
  /* Kecilkan di perangkat sebelum dikirim. Hasil: {url, gelap} atau {error}. Logo terang tanpa latar diberi latar gelap supaya terlihat. */
  async function kecilkan(file, { sisi = 512, maks = 180000, kotak = false } = {}) {
    if (!/^image\/(png|jpeg|webp|svg\+xml|gif)$/.test(file.type)) return { error: 'Pilih gambar PNG, JPG, WebP, atau SVG.' };
    if (file.size > 10e6) return { error: 'Gambar terlalu besar. Pakai yang di bawah 10 MB.' };
    try {
      const u = await new Promise((ok, no) => { const r = new FileReader(); r.onload = () => ok(r.result); r.onerror = no; r.readAsDataURL(file); }), i = await muatGambar(u), svg = /svg/.test(file.type), w = i.naturalWidth || 512, h = i.naturalHeight || 512;
      if (Math.max(w, h) / Math.min(w, h) > 8) return { error: 'Gambar terlalu panjang. Pakai logo yang lebih ringkas.' };
      if (!svg && Math.max(w, h) < 48) return { error: 'Gambar terlalu kecil. Pakai yang sisinya minimal 48 piksel.' };
      const k = 64 / Math.max(w, h), c = kanvas(i, Math.max(1, w * k), Math.max(1, h * k)), px = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let bening = 0, n = 0, t = 0;
      for (let p = 0; p < px.length; p += 4) { if (px[p + 3] < 200) bening++; if (px[p + 3] > 100) { n++; t += .2126 * px[p] + .7152 * px[p + 1] + .0722 * px[p + 2]; } }
      if (!n) return { error: 'Gambar ini kosong atau tembus pandang seluruhnya.' };
      const tembus = bening > px.length / 4 * .02, gelap = tembus && t / n > 205;
      for (let s = Math.min(sisi, svg ? sisi : Math.max(w, h)); s >= 48; s *= .8) {
        const q = s * (gelap ? .84 : 1) / Math.max(w, h), W = kotak ? s : w * q + (gelap ? s * .16 : 0), H = kotak ? s : h * q + (gelap ? s * .16 : 0), z = kanvas(i, w * q, h * q, W, H, gelap ? '#14201b' : '');
        for (const [j, m] of kotak ? [['image/png']] : [['image/png'], ['image/webp', .9], ...(tembus && !gelap ? [] : [['image/jpeg', .88]])]) { const d = z.toDataURL(j, m); if (d.startsWith('data:' + j) && d.length <= maks) return { url: d, gelap }; }
      }
      return { error: 'Gambar tidak bisa dikecilkan. Coba gambar lain.' };
    } catch { return { error: 'Gambar tidak terbaca. Coba simpan ulang sebagai PNG atau JPG.' }; }
  }

  /* ---------- pasang ke halaman ---------- */
  const judul = document.title, asal = {}, taut = r => document.querySelector(`link[rel="${r}"]`);
  const setel = (r, u) => { const l = taut(r); if (!l) return; asal[r] ??= [l.getAttribute('href'), l.getAttribute('type')]; const [h, t] = u ? [u, u.match(/^data:(image\/[a-z+]+)/)?.[1]] : asal[r]; if (l.getAttribute('href') === h) return; t ? l.setAttribute('type', t) : l.removeAttribute('type'); l.setAttribute('href', h); };
  let ke = 0;
  async function pasang() {
    const T = tema(kini.warna, kini.aksen), n = ++ke; for (const v of VAR) T[v] ? akar.style.setProperty(v, T[v]) : akar.style.removeProperty(v);
    document.title = kini.nama === BAWAAN.nama ? judul : (demo ? 'Demo ' : '') + kini.nama;
    const mt = document.querySelector('meta[name="theme-color"]:not([media])'); if (mt) mt.content = T['--hd'] || '#0b3b2e';
    if (document.body) isi();
    if (!ubahan()) { for (const r of ['icon', 'apple-touch-icon', 'manifest']) setel(r); return; }
    let kotak = kini.ikon; try { if (!kotak) { if (!kini.logo) setel('icon', svgIkon()); kotak = await persegi(kini.logo || svgIkon()); } } catch { return; }
    if (n !== ke) return; if (kini.ikon || kini.logo) setel('icon', kotak); setel('apple-touch-icon', kotak);
    const sisi = (await muatGambar(kotak).catch(() => null))?.naturalWidth || 256; if (n !== ke) return;
    /* nama dan ikon saat aplikasi diinstal; alamatnya harus lengkap karena manifest ini tidak punya alamat sendiri */
    const abs = p => new URL(p, location.href).href, w = T['--hd'] || '#0b3b2e';
    setel('manifest', 'data:application/manifest+json,' + encodeURIComponent(JSON.stringify({ name: kini.nama, short_name: kini.nama, lang: 'id', id: abs('/'), start_url: abs('app.html'), scope: abs('./'), display: 'standalone', background_color: w, theme_color: w, icons: [{ src: kotak, sizes: sisi + 'x' + sisi, type: 'image/png' }] })));
  }
  function isi(E = document) { for (const x of E.querySelectorAll('[data-merek]')) x.innerHTML = merek(); for (const x of E.querySelectorAll('[data-nama]')) x.textContent = kini.nama; for (const x of E.querySelectorAll('[data-usaha]')) x.textContent = kini.usaha; }

  /* ---------- server ---------- */
  const cfg = () => window.KINGCO || {};
  const minta = async (f, b) => { const c = cfg(); if (!c.url || !c.key) return null; const r = await fetch(c.url + '/rest/v1/rpc/' + f, { method: 'POST', headers: { apikey: c.key, 'Content-Type': 'application/json' }, body: JSON.stringify(b) }); if (r.status === 404) siap = false; return r.ok ? r.json() : null; };
  async function muat() {
    let j; try { if (demo) await Data.rpc('identitas', {}, x => { j = x; }); else j = await minta('identitas', { p_ver: kini.ver }); } catch { }
    if (!j) return false; siap = true; if (j.sama || !j.ver && !kini.ver) return false;
    kini = { ...BAWAAN, ...j }; tulis(KUNCI, j.ver ? j : null); pasang(); api.saat?.(); return true;
  }
  /* logo toko disimpan menurut versinya, jadi hanya diunduh sekali; ambil(versi) memberi {versi: gambar} */
  async function muatLogo(V, ambil = v => minta('logo_toko', { p_ver: v })) {
    V = [...new Set(V.filter(Boolean))]; const k = V.filter(v => !logo[v]); if (!k.length) return false;
    let j; try { j = await ambil(k); } catch { } if (!j || !Object.keys(j).length) return false; logo = { ...logo, ...j }; if (Object.keys(logo).length > 30) logo = Object.fromEntries(V.filter(v => logo[v]).map(v => [v, logo[v]])); tulis(KLOGO, logo); return true;
  }
  const api = { BAWAAN, KALIMAT, demo, get kini() { return kini; }, get siap() { return siap; }, ubahan, tanda, merek, tema, kecilkan, isi, muat, muatLogo, logoToko: v => logo[v] || null,
    get ikon() { return kini.ikon || kini.logo || (ubahan() ? svgIkon() : 'ikon/ikon.svg'); }, berkas: () => kini.nama.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '') || 'aplikasi' };
  pasang(); return api;
})();
