<?php

namespace App\Services;

use Illuminate\Contracts\Filesystem\Filesystem;
use Illuminate\Filesystem\FilesystemAdapter;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Illuminate\Validation\ValidationException;
use League\Flysystem\FilesystemException;

/**
 * Penyimpanan gambar (foto kamar & bukti bayar) pada disk yang dipilih
 * config/media.php: disk `public` lokal, atau bucket Supabase Storage lewat
 * endpoint S3. Path yang tersimpan di database selalu relatif
 * (rooms/… | payments/…) dan identik di semua mode, sehingga berpindah disk
 * tidak mengubah data sama sekali.
 */
class MediaStorageService
{
    /** Foto kamar — bucket publik, disajikan lewat URL CDN biasa. */
    public const ROOMS = 'rooms';

    /** Bukti bayar — bucket privat, disajikan lewat URL bertanda tangan. */
    public const PROOFS = 'proofs';

    /** Batas umur URL bertanda tangan Supabase: 7 hari (dalam detik). */
    private const MAX_SIGNED_SECONDS = 604800;

    /**
     * Disk aktif untuk foto kamar.
     */
    public static function roomsDisk(): Filesystem
    {
        return Storage::disk(self::diskName(self::ROOMS));
    }

    /**
     * Disk aktif untuk bukti bayar.
     */
    public static function proofsDisk(): Filesystem
    {
        return Storage::disk(self::diskName(self::PROOFS));
    }

    /**
     * Simpan berkas unggahan ke disk aktif dan kembalikan path relatifnya.
     *
     * @throws ValidationException
     */
    public static function store(string $kind, UploadedFile $file): string
    {
        try {
            $path = $file->store($kind === self::ROOMS ? 'rooms' : 'payments', self::diskName($kind));
        } catch (FilesystemException $e) {
            // Disk Supabase (throw=true): kegagalan unggah jadi error validasi
            // pada field yang sesuai, bukan error 500.
            report($e);
            $path = false;
        }

        if ($path === false) {
            throw ValidationException::withMessages([
                $kind === self::ROOMS ? 'image' : 'proof' => 'Berkas gagal disimpan. Coba lagi.',
            ]);
        }

        return $path;
    }

    /**
     * Hapus berkas dari disk aktif — aman dipanggil walau path kosong atau
     * objeknya sudah tiada; kegagalan hanya dilaporkan, tidak memblokir alur.
     */
    public static function delete(string $kind, ?string $path): void
    {
        if ($path === null || $path === '') {
            return;
        }

        try {
            Storage::disk(self::diskName($kind))->delete($path);
        } catch (\Throwable $e) {
            report($e);
        }
    }

    /**
     * URL foto kamar: relatif (/storage/…) di disk lokal, absolut (CDN
     * bucket publik) di Supabase. Null bila belum berfoto.
     */
    public static function roomsUrl(?string $path): ?string
    {
        return self::url(self::ROOMS, $path);
    }

    /**
     * URL bukti bayar: relatif (/storage/…) di disk lokal; absolut dan
     * bertanda tangan dengan umur terbatas (bucket privat) di Supabase.
     * Null bila tanpa bukti.
     */
    public static function temporaryProofUrl(?string $path): ?string
    {
        if ($path === null || $path === '') {
            return null;
        }

        $adapter = self::s3Adapter(self::PROOFS);

        if ($adapter === null) {
            return self::url(self::PROOFS, $path);
        }

        $minutes = max(1, (int) config('media.signed_url_minutes', 60));
        $seconds = min($minutes * 60, self::MAX_SIGNED_SECONDS);

        return $adapter->temporaryUrl($path, now()->addSeconds($seconds));
    }

    /**
     * Pastikan aset demo (hasil scripts/generate_*.py di disk lokal) tersedia
     * juga di disk Supabase aktif — dipanggil seeder. No-op di mode lokal.
     */
    public static function ensureDemoAsset(string $kind, string $path): void
    {
        $disk = self::diskName($kind);

        if (! self::isS3($disk) || Storage::disk($disk)->exists($path) || Storage::disk('public')->missing($path)) {
            return;
        }

        Storage::disk('public')->copyToDisk(Storage::disk($disk), $path);
    }

    /**
     * URL pada disk aktif. Disk lokal sengaja tetap RELATIF: klien mobile
     * menggabungkannya dengan base URL API-nya sendiri, sedangkan APP_URL
     * (localhost:8000) tidak terjangkau dari emulator / perangkat.
     */
    private static function url(string $kind, ?string $path): ?string
    {
        if ($path === null || $path === '') {
            return null;
        }

        return self::s3Adapter($kind)?->url($path) ?? '/storage/'.$path;
    }

    /**
     * Adapter disk aktif bila driver-nya S3 (Supabase). Dipilih lewat
     * konfigurasi driver, bukan jenis adapter, agar Storage::fake() di test
     * menempuh jalur kode yang sama.
     */
    private static function s3Adapter(string $kind): ?FilesystemAdapter
    {
        if (! self::isS3(self::diskName($kind))) {
            return null;
        }

        return Storage::disk(self::diskName($kind));
    }

    /**
     * Nama disk aktif untuk satu jenis gambar (config/media.php).
     */
    private static function diskName(string $kind): string
    {
        return (string) config("media.disks.{$kind}", 'public');
    }

    private static function isS3(string $disk): bool
    {
        return config("filesystems.disks.{$disk}.driver") === 's3';
    }
}
