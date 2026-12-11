<?php

namespace App\Console\Commands;

use App\Services\MediaStorageService;
use Illuminate\Console\Command;
use Illuminate\Console\ConfirmableTrait;
use Illuminate\Support\Facades\Storage;

/**
 * Salin seluruh gambar (foto kamar, bukti bayar, aset demo) dari disk lokal
 * `public` ke bucket Supabase Storage:
 *
 *   php artisan media:migrate-to-supabase --dry-run
 *
 * Hanya menyalin — berkas lokal tetap ada sebagai jalur rollback, dan path
 * di database tidak berubah (relatif & identik di semua disk). Jalankan
 * SEBELUM mengganti MEDIA_*_DISK ke supabase-* (docs/SUPABASE_STORAGE.md).
 */
class MigrateMediaToSupabase extends Command
{
    use ConfirmableTrait;

    protected $signature = 'media:migrate-to-supabase
        {--dry-run : Hanya tampilkan berkas yang akan disalin}
        {--overwrite : Unggah ulang objek yang sudah ada di bucket}
        {--force : Tanpa konfirmasi di environment production}';

    protected $description = 'Salin gambar dari disk lokal public ke bucket Supabase Storage (foto kamar & bukti bayar)';

    /**
     * Disk tujuan per jenis gambar. Ditulis eksplisit karena perintah ini
     * dijalankan saat MEDIA_*_DISK masih menunjuk disk lokal.
     *
     * @var array<string, string>
     */
    private const TARGET_DISKS = [
        MediaStorageService::ROOMS => 'supabase-rooms',
        MediaStorageService::PROOFS => 'supabase-payments',
    ];

    /**
     * Folder di disk public → jenis gambar. Folder `bukti` adalah aset demo
     * ResidentSeeder (proof_path = bukti/demo-transfer.png).
     *
     * @var array<string, string>
     */
    private const FOLDERS = [
        'rooms' => MediaStorageService::ROOMS,
        'payments' => MediaStorageService::PROOFS,
        'bukti' => MediaStorageService::PROOFS,
    ];

    public function handle(): int
    {
        if (! $this->confirmToProceed('Seluruh gambar akan disalin ke bucket Supabase Storage.')) {
            return self::FAILURE;
        }

        // HeadObject untuk memastikan kredensial, region, dan bucket valid
        // sebelum menyalin satu per satu.
        foreach (self::TARGET_DISKS as $diskName) {
            try {
                Storage::disk($diskName)->exists('media-migrate-probe');
            } catch (\Throwable $e) {
                $this->error("Gagal terhubung ke disk {$diskName}: ".$e->getMessage());
                $this->line('Periksa SUPABASE_S3_* di .env lalu jalankan: php artisan config:clear');

                return self::FAILURE;
            }
        }

        if (empty(config('filesystems.disks.supabase-rooms.url'))) {
            $this->warn('SUPABASE_PUBLIC_URL kosong: foto kamar tidak akan tampil setelah disk dialihkan.');
        }

        $source = Storage::disk('public');
        $copied = 0;
        $skipped = 0;
        $failed = 0;
        $dryRun = (bool) $this->option('dry-run');

        foreach (self::FOLDERS as $folder => $kind) {
            $target = Storage::disk(self::TARGET_DISKS[$kind]);

            foreach ($source->allFiles($folder) as $path) {
                if ($dryRun) {
                    $this->line("  [{$kind}] {$path}");

                    continue;
                }

                try {
                    // Idempoten: objek yang sudah ada dilewati kecuali --overwrite.
                    if (! $this->option('overwrite') && $target->exists($path)) {
                        $skipped++;

                        continue;
                    }

                    $source->copyToDisk($target, $path) ? $copied++ : $failed++;
                } catch (\Throwable $e) {
                    $failed++;
                    $this->error("  gagal: {$path} — ".$e->getMessage());
                }
            }
        }

        if ($dryRun) {
            $this->info('Mode dry-run: tidak ada berkas yang disalin.');

            return self::SUCCESS;
        }

        $this->info("Selesai: {$copied} disalin, {$skipped} sudah ada, {$failed} gagal.");

        if ($failed === 0) {
            $this->newLine();
            $this->line('Langkah berikutnya:');
            $this->line('  1. Set di .env: MEDIA_ROOMS_DISK=supabase-rooms, MEDIA_PROOFS_DISK=supabase-payments');
            $this->line('  2. php artisan config:clear (atau config:cache di production)');
        }

        return $failed > 0 ? self::FAILURE : self::SUCCESS;
    }
}
