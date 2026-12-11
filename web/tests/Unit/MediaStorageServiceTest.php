<?php

namespace Tests\Unit;

use App\Services\MediaStorageService;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

/**
 * Disk & URL yang dipilih MediaStorageService di kedua mode (lokal dan
 * Supabase). Penandaan tangan URL presigned bersifat lokal, jadi tidak
 * ada koneksi jaringan sama sekali.
 */
class MediaStorageServiceTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();

        config()->set('media.disks.rooms', 'public');
        config()->set('media.disks.proofs', 'public');
        Storage::forgetDisk(['supabase-rooms', 'supabase-payments']);
    }

    public function test_local_disks_return_relative_urls()
    {
        $this->assertSame('/storage/rooms/abc.png', MediaStorageService::roomsUrl('rooms/abc.png'));
        $this->assertSame('/storage/payments/abc.jpg', MediaStorageService::temporaryProofUrl('payments/abc.jpg'));
    }

    public function test_empty_paths_return_null()
    {
        $this->assertNull(MediaStorageService::roomsUrl(null));
        $this->assertNull(MediaStorageService::roomsUrl(''));
        $this->assertNull(MediaStorageService::temporaryProofUrl(null));
    }

    public function test_supabase_room_photos_are_served_from_the_public_cdn_url()
    {
        $this->useSupabaseDisks();

        $this->assertSame(
            'https://proj.supabase.co/storage/v1/object/public/kost-rooms/rooms/abc.png',
            MediaStorageService::roomsUrl('rooms/abc.png'),
        );
    }

    public function test_supabase_payment_proofs_use_presigned_urls()
    {
        $this->useSupabaseDisks();
        config()->set('media.signed_url_minutes', 60);

        $url = MediaStorageService::temporaryProofUrl('payments/abc.jpg');

        $this->assertNotNull($url);
        $this->assertStringStartsWith(
            'https://proj.supabase.co/storage/v1/s3/kost-payment-proofs/payments/abc.jpg?',
            $url,
        );

        parse_str((string) parse_url($url, PHP_URL_QUERY), $query);

        $this->assertSame('AWS4-HMAC-SHA256', $query['X-Amz-Algorithm'] ?? null);
        $this->assertSignedFor(3600, $query['X-Amz-Expires'] ?? null);
    }

    public function test_signed_url_lifetime_is_capped_at_the_supabase_maximum()
    {
        $this->useSupabaseDisks();
        config()->set('media.signed_url_minutes', 60 * 24 * 30); // 30 hari

        parse_str((string) parse_url((string) MediaStorageService::temporaryProofUrl('payments/abc.jpg'), PHP_URL_QUERY), $query);

        // 7 hari, bukan 30 hari.
        $this->assertSignedFor(604800, $query['X-Amz-Expires'] ?? null);
    }

    public function test_demo_assets_are_copied_to_the_active_supabase_disk()
    {
        Storage::fake('public');
        Storage::fake('supabase-rooms', ['url' => 'https://cdn.test/kost-rooms']);
        Storage::disk('public')->put('rooms/room-1.png', 'png');
        config()->set('filesystems.disks.supabase-rooms.driver', 's3');
        config()->set('media.disks.rooms', 'supabase-rooms');

        MediaStorageService::ensureDemoAsset(MediaStorageService::ROOMS, 'rooms/room-1.png');

        Storage::disk('supabase-rooms')->assertExists('rooms/room-1.png', 'png');
        Storage::disk('public')->assertExists('rooms/room-1.png');
    }

    public function test_demo_assets_are_left_alone_in_local_mode()
    {
        Storage::fake('public');
        Storage::disk('public')->put('rooms/room-1.png', 'png');

        // No-op: tidak melempar exception walau disk Supabase tidak ada.
        MediaStorageService::ensureDemoAsset(MediaStorageService::ROOMS, 'rooms/room-1.png');

        Storage::disk('public')->assertExists('rooms/room-1.png');
    }

    /**
     * Umur presign dihitung dari selisih dua jam (Carbon vs time() SDK),
     * jadi boleh lebih beberapa detik dari nilai yang diminta.
     */
    private function assertSignedFor(int $expectedSeconds, ?string $actual): void
    {
        $this->assertNotNull($actual);
        $this->assertGreaterThanOrEqual($expectedSeconds - 5, (int) $actual);
        $this->assertLessThanOrEqual($expectedSeconds, (int) $actual);
    }

    /**
     * Aktifkan disk Supabase dengan kredensial dummy.
     */
    private function useSupabaseDisks(): void
    {
        config()->set('filesystems.disks.supabase-rooms', [
            'driver' => 's3',
            'key' => 'testing-key',
            'secret' => 'testing-secret',
            'region' => 'ap-southeast-1',
            'bucket' => 'kost-rooms',
            'endpoint' => 'https://proj.supabase.co/storage/v1/s3',
            'use_path_style_endpoint' => true,
            'url' => 'https://proj.supabase.co/storage/v1/object/public/kost-rooms',
            'visibility' => 'public',
            'throw' => true,
        ]);

        config()->set('filesystems.disks.supabase-payments', [
            'driver' => 's3',
            'key' => 'testing-key',
            'secret' => 'testing-secret',
            'region' => 'ap-southeast-1',
            'bucket' => 'kost-payment-proofs',
            'endpoint' => 'https://proj.supabase.co/storage/v1/s3',
            'use_path_style_endpoint' => true,
            'visibility' => 'private',
            'throw' => true,
        ]);

        config()->set('media.disks.rooms', 'supabase-rooms');
        config()->set('media.disks.proofs', 'supabase-payments');

        Storage::forgetDisk(['supabase-rooms', 'supabase-payments']);
    }
}
