# Panduan pasang Kingco super app

Isi paket:

- `supabase/`: `pasang_semua.sql` untuk pemasangan baru (gabungan `01`, `02`, `05`, `06`, dan `07`), 2 file bantu, dan `functions/qris` untuk QRIS otomatis
- `situs/`: website-nya, tinggal diunggah ke hosting

Mulai dari satu toko dulu. Aplikasi kasir lama tetap dipakai sampai hitungan kas dan stok di aplikasi ini cocok beberapa hari berturut-turut.

## Sudah memasang versi pertama?

Jalankan `supabase/02_fitur_tambahan.sql` satu kali, lalu unggah ulang isi folder `situs/` **kecuali** `js/config.js`. Selesai. Jangan jalankan `01_skema.sql` lagi. Setelah itu jalankan juga `supabase/05_manajemen_toko.sql`, `supabase/06_analitik.sql`, dan `supabase/07_identitas.sql`, berurutan, masing-masing satu kali.

## 1. Siapkan database

1. Buat **project Supabase baru yang kosong**, khusus Kingco. Jangan digabung dengan database kantor atau project lain.
2. Buka **SQL Editor**, tempel seluruh isi `supabase/pasang_semua.sql`, lalu Run. Jalankan satu kali saja. Kalau ada kesalahan, tidak ada yang tersimpan setengah jalan.
3. Buka **Authentication > Sign In / Providers > Email**, matikan **Confirm email**. Pendaftaran tetap aman karena butuh kode undangan yang cocok dengan emailnya.

Jam toko sudah diatur ke WIB.

## 2. Buat akun pemilik

1. Buka **Authentication > Users > Add user**. Isi email dan kata sandi Anda.
2. Buka `supabase/03_jadikan_pemilik.sql`, ganti email dan namanya, lalu jalankan di SQL Editor.

## 3. Pasang website di Vercel

1. Di Supabase, buka **Project Settings**. Salin alamat project (`https://....supabase.co`) dari Data API dan kunci **publishable** dari API Keys.
2. Di komputer, ekstrak `kingco-web.zip`, buka `situs/js/config.js` dengan Notepad, tempel keduanya di antara tanda kutip, lalu simpan. **Jangan pernah** memakai kunci `secret` atau `service_role`.
3. Masuk ke akun Vercel Anda, lalu buka **vercel.com/drop**.
4. Seret folder **`situs`** saja ke halaman itu. Jangan seret folder `kingco-web`, karena berisi file database.
5. Pilih tim, beri nama project (misalnya `kingco`), lalu tekan **Deploy**. Alamatnya langsung https.
6. Buka alamatnya. Halaman depan berisi informasi umum; tekan **Masuk pegawai** (atau buka `/app.html`) untuk masuk dengan akun pemilik. Isi halaman depan diatur di **Pengaturan > Toko** dan **Pengaturan > Identitas aplikasi**.

**Memperbarui nanti:** buka project-nya di dashboard Vercel dan seret folder `situs` yang baru ke sana. Kalau diseret lagi ke vercel.com/drop, Vercel membuat project baru dengan alamat berbeda.

**Domain sendiri:** tambahkan di pengaturan Domains pada project Vercel. Lakukan sebelum kasir mulai dipakai, karena data yang belum terkirim dan aplikasi yang sudah diinstal terikat pada alamat lamanya.

**Paket Vercel:** paket Hobby hanya untuk pemakaian pribadi nonkomersial. Untuk toko, pakai paket Pro.

## 4. Isi data awal

1. Masuk sebagai pemilik. Beranda menampilkan langkah yang perlu dikerjakan. Di HP, menu Analitik, Pegawai, dan Pengaturan ada di **Lainnya**.
2. **Pengaturan > Impor**: masukkan laporan penjualan dari kasir lama. Daftar produk ikut terbuat.
3. **Stok**: periksa satuan (kg atau pcs), isi harga beli, harga jual, dan barcode.
4. **Stok > Catat stok > Hitung fisik (opname)** untuk tiap barang, setelah toko tutup.
5. **Pengaturan > Toko**: isi data tiap toko, pesan struk, dan batas diskon kasir. Lihat bagian Mengelola toko.
6. **Pengaturan > Pengguna dan peran > Tambah akun**: isi nama, email, peran, dan tokonya, lalu kirim data masuknya ke orangnya. Kalau ingin mereka membuat kata sandi sendiri, pakai **Undang dengan kode**; mereka membuka aplikasi, lalu memilih "Saya punya kode undangan".

## 5. Pakai di toko

- Buka `/app.html` di Chrome, lalu pilih **Instal aplikasi** atau **Tambahkan ke layar utama**.
- Pasang driver printer struk di komputer dan jadikan printer bawaan. Ketuk nama Anda di kanan atas untuk memilih kertas 58 atau 80 mm dan cetak otomatis.
- Kalau internet mati, kasir tetap bisa menjual dan mencetak. Transaksi terkirim sendiri saat internet kembali. Buka shift, tutup shift, dan kas keluar tetap butuh internet.
- **Jangan hapus data browser** selama masih ada tulisan "transaksi menunggu dikirim".

## Mengelola toko

Hanya pemilik yang bisa. Database yang dipasang sebelum fitur ini ada perlu menjalankan `supabase/05_manajemen_toko.sql` satu kali di SQL Editor. Pemasangan baru lewat `pasang_semua.sql` sudah memuatnya.

- **Tambah:** **Pengaturan > Toko > Tambah toko**. Setelah itu isi stok awal, target, pegawai, dan akunnya.
- **Ubah atau lengkapi data:** ketuk tokonya. Yang belum diisi ditulis di bawah namanya.
- **Halaman depan:** pilih **Tampilkan toko ini** supaya nama, yang dijual, alamat, jam buka, WhatsApp, dan peta tampil untuk umum. Selama belum ada toko yang ditampilkan, halaman depan memakai daftar di `js/info.js`.
- **Hapus:** ketuk tokonya, lalu **Hapus toko ini**. Toko yang belum pernah dipakai dihapus permanen. Toko yang sudah punya riwayat ditutup: hilang dari pilihan, tetapi laporan lamanya tetap ada, dan bisa dibuka lagi. Shift harus sudah ditutup, dan pegawai serta penggunanya dipindahkan atau dinonaktifkan dulu.

## Logo toko dan identitas aplikasi

Hanya pemilik yang bisa. Database yang dipasang sebelum fitur ini ada perlu menjalankan `supabase/07_identitas.sql` satu kali di SQL Editor. Pemasangan baru lewat `pasang_semua.sql` sudah memuatnya.

- **Logo toko:** **Pengaturan > Toko**, ketuk tokonya, lalu **Pilih gambar**. Logonya tampil di kasir, daftar toko, struk, dan halaman depan. Untuk struk bisa dimatikan lewat **Logo di struk**.
- **Identitas aplikasi:** **Pengaturan > Identitas aplikasi**. Yang bisa diganti: nama aplikasi, nama usaha, kalimat di halaman masuk, logo, ikon (favicon), warna, judul dan pembuka halaman depan, serta kontak umum.
- Gambar PNG, JPG, WebP, atau SVG dikecilkan otomatis sebelum disimpan. Kalau ikon dikosongkan, ikon dibuat dari logo.
- Perangkat lain ikut berganti dalam beberapa menit. Aplikasi yang sudah diinstal di HP mungkin perlu dihapus dan diinstal ulang supaya nama dan ikonnya berganti. Pastikan tidak ada transaksi yang menunggu dikirim sebelum menghapusnya.
- **Kembalikan ke bawaan** menghapus semua pengaturan identitas, tetapi tidak menyentuh data dan logo toko.
- Pratinjau tautan di WhatsApp atau media sosial memakai teks di `index.html`, jadi tidak ikut berganti.

## Analitik

Untuk pemilik dan manajer. Database yang dipasang sebelum fitur ini ada perlu menjalankan `supabase/06_analitik.sql` satu kali di SQL Editor. File ini hanya membaca data. Pemasangan baru lewat `pasang_semua.sql` sudah memuatnya.

- **Ringkasan:** omzet, laba kotor, jumlah dan rata-rata transaksi, diskon, dan pembatalan, dibandingkan dengan periode sebelumnya.
- **Produk:** omzet, laba, dan margin tiap produk, kelas A, B, C menurut sumbangan omzet, yang naik dan turun, yang sering dibeli bersama, dan stok yang tidak terjual. Bisa diunduh sebagai CSV.
- **Waktu:** jam dan hari paling ramai, serta omzet per bulan.
- **Toko:** perbandingan semua toko.
- **Kasir dan pembayaran:** cara bayar, alasan pembatalan, kinerja kasir, dan selisih kas.

Omzet dan laba dihitung dari semua penjualan, termasuk hasil impor. Jumlah transaksi, jam, cara bayar, dan kasir hanya dari transaksi yang dibuat di kasir aplikasi ini. Data yang bisa dilihat paling lama 190 hari ke belakang.

## 6. Absensi GPS dan selfie

1. Di toko, buka **Pengaturan > Toko**, pilih tokonya, tekan **Pakai lokasi saya sekarang**, lalu Simpan. Ulangi untuk tiap toko. Selama lokasi belum diatur, pegawai bisa absen dari mana saja.
2. Buatkan akun tiap pegawai di **Pengaturan > Pengguna dan peran**. Pegawai yang bukan kasir pakai peran **Staf**, yang hanya bisa absen dan melihat slip gajinya.
3. Isi jam masuk tiap pegawai di menu **Pegawai**. Lewat 10 menit dihitung telat.
4. Foto dan jaraknya terlihat di menu Pegawai. Foto dihapus otomatis setelah 60 hari.

Beri tahu pegawai bahwa foto dan lokasinya dicatat saat absen. GPS masih bisa dipalsukan dengan aplikasi tertentu, jadi sesekali cocokkan fotonya.

## 7. Gaji dan kasbon

1. Di menu **Pegawai**, pilih pegawai dan isi gaji pokok, uang harian, dan potongannya. Hanya pemilik yang bisa melihatnya.
2. Kasbon dicatat lewat tombol **Kasbon** dan bisa dipotong saat gajian.
3. Setelah bulan selesai, tekan **Hitung dan bayar**. Angka hadir, telat, dan alpa diambil dari absensi, jadi periksa absensinya dulu.
4. Gaji otomatis masuk Pengeluaran. Jangan dicatat lagi secara manual di **Keuangan > Pengeluaran**.

Aplikasi ini mencatat gaji, bukan mengirim uangnya. Pajak dan BPJS belum dihitung.

## 8. Hasil potong

Buka **Stok > Potong atau olah**. Pilih bahan (misalnya karkas), isi beratnya, lalu isi tiap hasilnya. Tulang atau lemak yang dijual juga dimasukkan sebagai hasil. Modal dibagi menurut harga jual, jadi isi harga jual tiap hasil lebih dulu.

## 9. QRIS otomatis (boleh menyusul)

Tanpa langkah ini, QRIS tetap bisa dicatat manual seperti biasa.

1. Daftar akun usaha di Midtrans dan minta QRIS diaktifkan. Mulai dari mode **Sandbox**.
2. Di Supabase, buka **Edge Functions**, buat function bernama persis `qris`, lalu tempel isi `supabase/functions/qris/index.ts` dan deploy.
3. Di pengaturan function itu, matikan **Verify JWT**. Penggunanya tetap diperiksa di dalam function.
4. Di **Edge Functions > Secrets**, tambahkan `MIDTRANS_SERVER_KEY` berisi kunci server dari Midtrans. Kunci ini hanya boleh ada di sini.
5. Di Midtrans, isi alamat notifikasi pembayaran dengan `https://ALAMAT-PROJECT.supabase.co/functions/v1/qris`.
6. Di aplikasi, buka **Pengaturan > Toko** dan ubah QRIS menjadi **Otomatis** untuk satu toko. Coba bayar dengan simulator Midtrans.
7. Kalau sudah lancar, ganti kuncinya dengan kunci **Production**, dan tambahkan rahasia `MIDTRANS_PROD` berisi `ya`.

Pembayaran tetap tercatat walaupun layar kasir tertutup atau HP mati. Kalau pembeli membayar setelah QR dibatalkan, transaksinya juga tercatat dan muncul di "perlu diperiksa".

Midtrans memotong biaya per transaksi dan mencairkan uangnya belakangan. Omzet di aplikasi adalah nilai sebelum potongan itu.

## Mode demo untuk presentasi

Buka `/demo.html`. Aplikasinya sama, tetapi berisi data contoh lima toko selama sekitar empat bulan, tanpa login dan tanpa tersambung ke database. Pilihan **Lihat sebagai** menampilkan aplikasi dari sisi pemilik, manajer, kasir, atau staf. Semua yang dicoba hilang saat halaman dimuat ulang atau **Mulai ulang** ditekan. Data contohnya dibuat di `js/demo.js`.

## Siapa bisa apa

| | Staf | Kasir | Manajer | Pemilik |
|---|---|---|---|---|
| Absen dan slip gaji sendiri | Ya | Ya | Ya | - |
| Jual, buka dan tutup shift | Tidak | 1 toko | 1 toko | Semua |
| Batal transaksi | Tidak | Miliknya, sebelum shift ditutup | Ya | Ya |
| Riwayat transaksi semua kasir | Tidak | Tidak | Tokonya | Semua |
| Stok, potong, produk, belanja | Tidak | Tidak | Ya | Ya |
| Analitik | Tidak | Tidak | Tokonya | Semua |
| Harga beli dan laba | Tidak | Tidak | Tokonya | Semua |
| Absensi pegawai dan pengeluaran | Tidak | Tidak | Tokonya | Semua |
| Gaji, kasbon, target, pengguna, toko | Tidak | Tidak | Tidak | Ya |

Produk dan harganya berlaku untuk semua toko, jadi perubahan oleh manajer ikut berlaku di toko lain.

Semua perubahan produk, stok, biaya, pembatalan, dan akses tercatat di tabel `audit_log`.

## Kalau ada masalah

- **Kasir lupa kata sandi**: jalankan `supabase/04_ganti_sandi.sql`.
- **Pegawai keluar**: Pengaturan > Pengguna dan peran > Ubah akses > Nonaktif. Aksesnya ke data langsung tertutup.
- **"Transaksi perlu diperiksa" di Beranda**: harga berbeda dari daftar, diskon lewat batas, jam perangkat salah, transaksi masuk setelah shift ditutup, atau QRIS dicatat manual padahal toko itu memakai QRIS otomatis. Ketuk peringatannya untuk membuka daftarnya.
- **Mencari struk lama**: Keuangan > Transaksi. Cari lewat nomor struk, atau saring menurut tanggal, cara bayar, dan status. Struk bisa dicetak ulang. Membatalkan transaksi dari shift yang sudah ditutup mengoreksi omzet dan stok, tetapi tidak mengubah hitungan kas shift itu.
- **Setelah mengunggah versi baru**: naikkan angka `VERSI` di `situs/sw.js`.

## Cadangan

Tombol unduh di **Pengaturan > Cadangan** hanya ringkasan, bukan cadangan penuh. Untuk cadangan database, pakai paket Supabase yang punya backup harian, atau jalankan `pg_dump` secara berkala.
