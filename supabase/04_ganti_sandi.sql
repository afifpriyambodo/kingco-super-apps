-- Dipakai kalau kasir lupa kata sandi. Ganti email dan kata sandi sementara, lalu jalankan di SQL Editor.
-- Minta kasir menggantinya sendiri setelah masuk (ketuk nama di kanan atas).
update auth.users
set encrypted_password = extensions.crypt('SandiSementara123', extensions.gen_salt('bf')), updated_at = now()
where lower(email) = lower('email-kasir@contoh.com');
