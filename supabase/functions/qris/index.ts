// Edge function "qris": membuat QRIS di Midtrans, mengecek status, dan menerima notifikasi pembayaran.
// Rahasia yang harus diisi di Supabase > Edge Functions > Secrets:
//   MIDTRANS_SERVER_KEY   kunci server dari Midtrans
//   MIDTRANS_PROD         isi "ya" kalau sudah memakai akun produksi. Kosong = sandbox (uji coba)
// Matikan "Verify JWT" untuk function ini, karena Midtrans memanggilnya tanpa login.
// Pengguna tetap diperiksa di bawah, dan notifikasi diperiksa tanda tangannya.
const env = (k: string) => Deno.env.get(k) ?? "";
const kunci = (baru: string, lama: string) => { try { const v = JSON.parse(env(baru)); return v.default ?? Object.values(v)[0]; } catch { return env(lama); } };
const URL_DB = env("SUPABASE_URL") + "/rest/v1";
const PUBLIK = kunci("SUPABASE_PUBLISHABLE_KEYS", "SUPABASE_ANON_KEY") as string;
const RAHASIA = kunci("SUPABASE_SECRET_KEYS", "SUPABASE_SERVICE_ROLE_KEY") as string;
const SERVER_KEY = env("MIDTRANS_SERVER_KEY");
const MIDTRANS = env("MIDTRANS_URL") || (env("MIDTRANS_PROD") === "ya" ? "https://api.midtrans.com" : "https://api.sandbox.midtrans.com");
const CORS = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const balas = (b: unknown, status = 200) => new Response(JSON.stringify(b), { status, headers: { ...CORS, "Content-Type": "application/json" } });
class Salah extends Error { constructor(m: string, public status = 400) { super(m); } }

async function db(jalur: string, auth: string | null, body?: unknown) {
  const h: Record<string, string> = { "Content-Type": "application/json", apikey: auth ? PUBLIK : RAHASIA };
  if (auth) h.Authorization = auth; else if (RAHASIA.startsWith("eyJ")) h.Authorization = "Bearer " + RAHASIA;
  const r = await fetch(URL_DB + jalur, { method: body === undefined ? "GET" : "POST", headers: h, body: body === undefined ? undefined : JSON.stringify(body) });
  const t = await r.text(), d = t ? JSON.parse(t) : null;
  if (!r.ok) throw new Salah(d?.code === "P0001" ? d.message : r.status === 401 || r.status === 403 ? "Sesi berakhir atau tidak punya izin." : "Database bermasalah.", r.status);
  return d;
}
async function midtrans(jalur: string, body?: unknown) {
  if (!SERVER_KEY) throw new Salah("MIDTRANS_SERVER_KEY belum diisi.", 500);
  const r = await fetch(MIDTRANS + jalur, { method: body === undefined ? "GET" : "POST", headers: { Accept: "application/json", "Content-Type": "application/json", Authorization: "Basic " + btoa(SERVER_KEY + ":") }, body: body === undefined ? undefined : JSON.stringify(body), signal: AbortSignal.timeout(15000) });
  return await r.json();
}
const sha512 = async (s: string) => [...new Uint8Array(await crypto.subtle.digest("SHA-512", new TextEncoder().encode(s)))].map((b) => b.toString(16).padStart(2, "0")).join("");
const sama = (a: string, b: string) => { let x = a.length ^ b.length; for (let i = 0; i < a.length; i++) x |= a.charCodeAt(i) ^ b.charCodeAt(i % (b.length || 1)); return x === 0; };
const STATUS: Record<string, string> = { settlement: "lunas", cancel: "batal", expire: "kedaluwarsa", deny: "gagal", failure: "gagal" };
const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;

// deno-lint-ignore no-explicit-any
async function terapkan(m: any): Promise<string> {
  const s = STATUS[m.transaction_status]; if (!s) return "menunggu";
  return await db("/rpc/qris_hasil", null, { p_id: m.order_id, p_status: s, p_amount: Number(m.gross_amount), p_ref: m.transaction_id ?? null });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  try {
    if (req.method !== "POST") throw new Salah("Metode tidak didukung.", 405);
    const b = await req.json().catch(() => { throw new Salah("Isi permintaan tidak valid."); });

    // ---- notifikasi dari Midtrans ----
    if (b.signature_key) {
      if (!SERVER_KEY || !sama(String(b.signature_key), await sha512(`${b.order_id}${b.status_code}${b.gross_amount}${SERVER_KEY}`))) throw new Salah("Tanda tangan salah.", 403);
      if (!UUID.test(b.order_id)) return balas({ ok: true });          // notifikasi uji dari dashboard
      return balas({ ok: true, status: await terapkan(b) });
    }

    // ---- permintaan dari kasir ----
    const auth = req.headers.get("Authorization") ?? "";
    if (!/^Bearer .+\..+\..+/.test(auth)) throw new Salah("Masuk dulu.", 401);
    if (b.aksi === "buat") {
      const m = await db("/rpc/qris_mulai", auth, { p: b.p });          // hak akses dan total diperiksa database
      if (m.qr) return balas(m);
      if (m.status && m.status !== "menunggu") throw new Salah("QR ini sudah tidak berlaku. Buat transaksi baru.");
      const id = b.p.id;
      const c = await midtrans("/v2/charge", { payment_type: "qris", transaction_details: { order_id: id, gross_amount: m.amount }, qris: { acquirer: "gopay" } }).catch((e) => { if (e instanceof Salah) throw e; throw new Salah("Midtrans tidak bisa dihubungi. Pakai cara bayar lain.", 502); });
      if (c.status_code !== "201" || !c.qr_string) {
        await db("/rpc/qris_hasil", null, { p_id: id, p_status: "gagal", p_amount: null, p_ref: null });
        console.error("charge", c.status_code, c.status_message);
        throw new Salah("QRIS ditolak Midtrans: " + (c.status_message ?? "tidak diketahui"), 502);
      }
      const exp = new Date(Date.now() + 15 * 60000).toISOString();     // masa berlaku bawaan Midtrans 15 menit
      await db("/rpc/qris_simpan", null, { p_id: id, p_qr: c.qr_string, p_ref: c.transaction_id, p_exp: exp });
      return balas({ amount: m.amount, qr: c.qr_string, exp });
    }
    if (b.aksi === "cek" || b.aksi === "batal") {
      if (!UUID.test(b.id ?? "")) throw new Salah("Transaksi tidak valid.");
      const [q] = await db(`/qris_payments?id=eq.${b.id}&select=status,note`, auth);   // RLS: hanya tokonya sendiri
      if (!q) throw new Salah("Transaksi tidak ditemukan.", 404);
      if (q.status !== "menunggu") return balas(q);
      if (b.aksi === "batal") await midtrans(`/v2/${b.id}/cancel`, {});
      const s = await midtrans(`/v2/${b.id}/status`);                  // status asli selalu dari Midtrans
      return balas({ status: String(s.order_id) === b.id ? await terapkan(s) : "menunggu" });
    }
    throw new Salah("Aksi tidak dikenal.");
  } catch (e) {
    if (e instanceof Salah) return balas({ error: e.message }, e.status);
    console.error(e); return balas({ error: "Terjadi kesalahan di server." }, 500);
  }
});
