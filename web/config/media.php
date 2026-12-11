<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Disk Penyimpanan Gambar
    |--------------------------------------------------------------------------
    |
    | Disk (config/filesystems.php) yang dipakai tiap jenis gambar: foto kamar
    | dan bukti bayar. Default disk `public` lokal; ganti ke `supabase-*`
    | SETELAH `php artisan media:migrate-to-supabase` (docs/SUPABASE_STORAGE.md).
    |
    */

    'disks' => [
        'rooms' => env('MEDIA_ROOMS_DISK', 'public'),
        'proofs' => env('MEDIA_PROOFS_DISK', 'public'),
    ],

    /*
    |--------------------------------------------------------------------------
    | Umur URL Bukti Bayar Bertanda Tangan
    |--------------------------------------------------------------------------
    |
    | Menit. Hanya berlaku pada disk Supabase (bucket privat) — batas
    | Supabase: 7 hari. Di disk lokal URL tetap relatif tanpa kadaluarsa.
    |
    */

    'signed_url_minutes' => (int) env('MEDIA_SIGNED_URL_MINUTES', 60),

];
