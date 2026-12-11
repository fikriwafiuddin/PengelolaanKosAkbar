<?php

namespace Tests\Feature\Media;

use Illuminate\Contracts\Filesystem\Filesystem;
use Illuminate\Support\Facades\Storage;
use Mockery;
use Mockery\MockInterface;
use RuntimeException;
use Tests\TestCase;

class MediaMigrateToSupabaseTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();

        Storage::fake('public');
        Storage::fake('supabase-rooms');
        Storage::fake('supabase-payments');
    }

    public function test_images_are_copied_to_the_matching_supabase_bucket()
    {
        Storage::disk('public')->put('rooms/room-1.png', 'png');
        Storage::disk('public')->put('payments/abc.jpg', 'jpg');
        Storage::disk('public')->put('bukti/demo-transfer.png', 'png');

        $this->artisan('media:migrate-to-supabase')
            ->expectsOutputToContain('3 disalin, 0 sudah ada, 0 gagal')
            ->assertSuccessful();

        Storage::disk('supabase-rooms')->assertExists('rooms/room-1.png');
        Storage::disk('supabase-rooms')->assertMissing('payments/abc.jpg');

        // Bukti bayar (termasuk aset demo folder bukti/) → bucket privat.
        Storage::disk('supabase-payments')->assertExists('payments/abc.jpg');
        Storage::disk('supabase-payments')->assertExists('bukti/demo-transfer.png');

        // Sumber tetap ada sebagai jalur rollback.
        Storage::disk('public')->assertExists('rooms/room-1.png');
    }

    public function test_existing_objects_are_skipped_unless_overwrite_is_passed()
    {
        Storage::disk('public')->put('rooms/room-1.png', 'baru');
        Storage::disk('supabase-rooms')->put('rooms/room-1.png', 'lama');

        $this->artisan('media:migrate-to-supabase')
            ->expectsOutputToContain('0 disalin, 1 sudah ada, 0 gagal')
            ->assertSuccessful();

        Storage::disk('supabase-rooms')->assertExists('rooms/room-1.png', 'lama');

        $this->artisan('media:migrate-to-supabase', ['--overwrite' => true])
            ->expectsOutputToContain('1 disalin, 0 sudah ada, 0 gagal')
            ->assertSuccessful();

        Storage::disk('supabase-rooms')->assertExists('rooms/room-1.png', 'baru');
    }

    public function test_dry_run_lists_the_files_without_copying_them()
    {
        Storage::disk('public')->put('rooms/room-1.png', 'png');

        $this->artisan('media:migrate-to-supabase', ['--dry-run' => true])
            ->expectsOutputToContain('[rooms] rooms/room-1.png')
            ->assertSuccessful();

        Storage::disk('supabase-rooms')->assertMissing('rooms/room-1.png');
    }

    public function test_nothing_is_copied_when_a_bucket_is_unreachable()
    {
        Storage::disk('public')->put('rooms/room-1.png', 'png');
        Storage::disk('public')->put('payments/abc.jpg', 'jpg');

        Storage::set('supabase-payments', Mockery::mock(Filesystem::class, function (MockInterface $mock) {
            $mock->shouldReceive('exists')->andThrow(new RuntimeException('bucket unreachable'));
        }));

        $this->artisan('media:migrate-to-supabase')
            ->expectsOutputToContain('Gagal terhubung ke disk supabase-payments')
            ->assertFailed();

        Storage::disk('supabase-rooms')->assertMissing('rooms/room-1.png');
        Storage::disk('public')->assertExists('payments/abc.jpg');
    }

    public function test_a_file_that_fails_to_copy_is_reported_and_fails_the_command()
    {
        Storage::disk('public')->put('rooms/room-1.png', 'png');
        Storage::disk('public')->put('rooms/room-2.png', 'png');

        Storage::set('supabase-rooms', Mockery::mock(Filesystem::class, function (MockInterface $mock) {
            $mock->shouldReceive('exists')->with('media-migrate-probe')->andReturnFalse();
            $mock->shouldReceive('exists')->with('rooms/room-1.png')->andThrow(new RuntimeException('timeout'));
            $mock->shouldReceive('exists')->with('rooms/room-2.png')->andReturnFalse();
            $mock->shouldReceive('writeStream')->with('rooms/room-2.png', Mockery::type('resource'))->andReturnTrue();
        }));

        $this->artisan('media:migrate-to-supabase')
            ->expectsOutputToContain('1 disalin, 0 sudah ada, 1 gagal')
            ->assertFailed();
    }
}
