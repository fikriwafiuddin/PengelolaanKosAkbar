# Panduan Setup Supabase Storage — Kost Akbar

Penyimpanan gambar bersifat **opsional dengan fallback otomatis**:

| Fitur | Tanpa Supabase (default) | Dengan Supabase Storage |
|---|---|---|
| Foto kamar | disk lokal `storage/app/public` — URL relatif `/storage/...` | bucket **publik** — URL CDN |
| Bukti bayar | disk lokal — URL relatif `/storage/...` | bucket **privat** — URL bertanda tangan, kedaluwarsa (default 60 menit) |
| Cadangan & skala | disk server web | dikelola Supabase Storage |

Alur unggah **tidak berubah**: aplikasi mobile dan web admin tetap mengirim
gambar ke API Laravel, lalu server menulisnya ke Supabase lewat endpoint
S3-compatibility (`league/flysystem-aws-s3-v3`). Tidak ada kode Supabase di
aplikasi mobile dan tidak ada kunci di sisi klien.

Path yang tersimpan di database selalu relatif (`rooms/...`, `payments/...`)
dan identik di semua disk — berpindah disk tidak mengubah data sama sekali.

---

## 1. Buat project dan bucket

1. Buka <https://supabase.com/dashboard> → buat project (catat **project ref**
   dan **region**-nya, mis. `ap-southeast-1`).
2. **Storage → Create bucket**, buat dua bucket:
   - `kost-rooms` — **Public bucket** ✔ (foto kamar boleh dilihat publik)
   - `kost-payment-proofs` — **Public bucket** ✘ (bukti transfer bersifat privat)

   Nama bucket boleh berbeda — cukup samakan dengan `.env` di langkah 3.

> Bucket dibuat sekali dari Dashboard. Jangan pernah membuat bucket dari
> Laravel: header ACL pada CreateBucket bisa ikut menjadikan bucket publik.

## 2. Aktifkan protokol S3 dan buat access key

1. **Storage → Settings** (Konfigurasi) → aktifkan **S3 protocol** bila belum.
2. Buat **S3 access key** (isi deskripsi, mis. `kost-akbar-server`).
   **Secret key hanya ditampilkan sekali** — salin segera.
3. Halaman yang sama menampilkan **endpoint** dan **region** S3 — catat.
   Endpoint bisa berbentuk `https://<project-ref>.storage.supabase.co/storage/v1/s3`
   — salin persis apa adanya, jangan disamakan dengan URL project biasa.

> Kunci S3 berlaku untuk **SEMUA** bucket dan **melewati RLS**. Hanya boleh
> ada di `.env` backend — jangan pernah dipasang di aplikasi mobile.

## 3. Isi `.env` backend

Salin blok Supabase dari `.env.example` ke `web/.env` lalu sesuaikan:

```dotenv
MEDIA_ROOMS_DISK=public          # biarkan dulu — dialihkan di langkah 5
MEDIA_PROOFS_DISK=public
MEDIA_SIGNED_URL_MINUTES=60      # umur URL bukti bayar (batas Supabase: 7 hari)

SUPABASE_S3_ENDPOINT=https://<project-ref>.supabase.co/storage/v1/s3
SUPABASE_S3_REGION=ap-southeast-1
SUPABASE_S3_KEY=<access key id>
SUPABASE_S3_SECRET=<secret access key>
SUPABASE_BUCKET_ROOMS=kost-rooms
SUPABASE_BUCKET_PAYMENTS=kost-payment-proofs
# Basis URL publik bucket foto kamar — sudah termasuk nama bucket.
SUPABASE_PUBLIC_URL=https://<project-ref>.supabase.co/storage/v1/object/public/kost-rooms
```

`SUPABASE_PUBLIC_URL` **wajib diisi**: endpoint S3 selalu butuh tanda tangan,
sehingga URL foto kamar harus memakai jalur CDN `object/public` ini.

## 4. Salin gambar yang sudah ada

```bash
cd web
php artisan config:clear
php artisan media:migrate-to-supabase --dry-run   # lihat daftar berkas
php artisan media:migrate-to-supabase             # salin ke bucket
```

Perintah ini hanya **menyalin** (berkas lokal tetap ada sebagai jalur
rollback), idempoten (objek yang sudah ada dilewati; `--overwrite` untuk
unggah ulang), dan tidak menyentuh database. Cek hasilnya di Dashboard →
Storage: folder `rooms/` di `kost-rooms`, folder `payments/` + `bukti/` di
`kost-payment-proofs`.

## 5. Alihkan disk ke Supabase

```dotenv
MEDIA_ROOMS_DISK=supabase-rooms
MEDIA_PROOFS_DISK=supabase-payments
```

lalu:

```bash
php artisan config:clear        # dev
php artisan config:cache        # production
```

Jalankan langkah 4 **sebelum** langkah ini — bila disk dialihkan lebih dulu,
gambar lama 404 dan penghapusan gambar tidak berpengaruh.

## 6. Uji end-to-end

```bash
# 1. Backend
cd web && php artisan serve

# 2. Bentuk URL (tanpa koneksi jaringan):
php artisan tinker --execute="echo App\Services\MediaStorageService::roomsUrl('rooms/room-1.png');"
#    -> https://<project-ref>.supabase.co/storage/v1/object/public/kost-rooms/rooms/room-1.png
php artisan tinker --execute="echo App\Services\MediaStorageService::temporaryProofUrl('bukti/demo-transfer.png');"
#    -> https://<project-ref>.supabase.co/storage/v1/s3/kost-payment-proofs/bukti/demo-transfer.png?X-Amz-...

# 3. Web admin (admin@kostakbar.id) -> Data Kamar: ganti foto satu kamar.
#    - objek baru muncul di bucket kost-rooms, foto tampil di web & mobile.

# 4. Mobile: login penghuni yang belum bayar -> bayar (unggah bukti transfer).
#    - objek baru muncul di bucket kost-payment-proofs (privat);
#    - bukti tampil di Verifikasi Pembayaran (web) dan rincian tagihan (mobile);
#    - URL bukti yang sama berhenti berlaku setelah MEDIA_SIGNED_URL_MINUTES.
```

`php artisan db:seed` di mode Supabase juga otomatis menyalin aset demo
(foto 29 kamar + bukti transfer demo) dari disk lokal ke bucket.

## Struktur objek di bucket

```
kost-rooms (publik)
 └── rooms/
      └── <hash-40-karakter>.png|jpg|webp     foto unggahan admin
      └── room-<nomor>.png                   aset demo seeder

kost-payment-proofs (privat)
 └── payments/
 |    └── <hash-40-karakter>.png|jpg|webp     bukti bayar dari aplikasi mobile
 └── bukti/
      └── demo-transfer.png                  aset demo seeder
```

Nama kolom di database tidak berubah: `rooms.image_path` dan
`payments.proof_path` tetap berisi path relatif di atas.

## Catatan

- **Tanpa mengikuti panduan ini pun aplikasi tetap berjalan normal** di disk
  lokal — tidak ada langkah wajib.
- **ACL S3 tidak berlaku di Supabase** — publik/privat ditentukan setting
  bucket. Karena itu di disk `supabase-*` jangan memanggil
  `setVisibility()` / `getVisibility()` maupun `Storage::copy()` / `move()`
  antar-objek (ditolak endpoint Supabase). Gunakan `MediaStorageService`
  (unggah, hapus, URL) atau `media:migrate-to-supabase`.
- **URL bukti bayar bersifat sementara** dan baru setiap respons API/Inertia.
  Halaman yang dibiarkan terbuka lebih lama dari masa berlakunya hanya gagal
  saat memuat gambar *baru*. Batas umur Supabase: 7 hari.
- Kegagalan unggah ke bucket ditampilkan sebagai error validasi pada field
  `image` / `proof` (bukan error 500); kegagalan hapus hanya dicatat di log.
- Penghapusan gambar di bucket bersifat permanen.

## Rollback

Set kembali `MEDIA_ROOMS_DISK=public` dan `MEDIA_PROOFS_DISK=public`, lalu
`php artisan config:clear`. Berkas lokal tidak dihapus oleh migrasi. Gambar
yang diunggah **selama** mode Supabase hanya ada di bucket — salin kembali
dengan `rclone` atau `aws s3 sync` bila diperlukan.

## Troubleshooting

| Gejala | Penyebab |
|---|---|
| `SignatureDoesNotMatch` | `SUPABASE_S3_REGION`/`SUPABASE_S3_ENDPOINT` tidak sesuai, atau konfigurasi masih ter-cache → `php artisan config:clear` |
| `AccessDenied` / `InvalidAccessKeyId` | protokol S3 belum diaktifkan, atau key/secret salah |
| `NoSuchBucket` / 404 | nama bucket di `.env` berbeda dengan bucket di project |
| Bukti tampil, foto kamar tidak | `SUPABASE_PUBLIC_URL` kosong (URL jatuh ke endpoint S3 yang butuh tanda tangan) |
| `Gagal terhubung ke disk supabase-*` saat migrasi | kredensial/region/bucket belum benar — perintah memeriksa koneksi sebelum menyalin |
