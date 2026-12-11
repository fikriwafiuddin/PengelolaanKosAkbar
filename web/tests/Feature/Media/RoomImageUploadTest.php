<?php

namespace Tests\Feature\Media;

use App\Models\Room;
use App\Models\User;
use Illuminate\Contracts\Filesystem\Filesystem;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use League\Flysystem\UnableToWriteFile;
use Mockery;
use Mockery\MockInterface;
use Tests\TestCase;

class RoomImageUploadTest extends TestCase
{
    use RefreshDatabase;

    public function test_room_photo_is_stored_on_the_local_public_disk()
    {
        Storage::fake('public');
        $this->actingAs(User::factory()->create(['role' => 'admin']));

        $this->post(route('rooms.store'), $this->roomData())
            ->assertSessionHasNoErrors()
            ->assertRedirect();

        $room = Room::query()->where('room_number', '101')->firstOrFail();

        Storage::disk('public')->assertExists($room->image_path);
        $this->assertSame('/storage/'.$room->image_path, $room->image_url);
    }

    public function test_room_photo_is_stored_on_supabase_and_served_from_the_cdn()
    {
        Storage::fake('public');
        Storage::fake('supabase-rooms', ['url' => 'https://cdn.test/kost-rooms']);
        config()->set('filesystems.disks.supabase-rooms.driver', 's3');
        config()->set('media.disks.rooms', 'supabase-rooms');
        $this->actingAs(User::factory()->create(['role' => 'admin']));

        $this->post(route('rooms.store'), $this->roomData())
            ->assertSessionHasNoErrors()
            ->assertRedirect();

        $room = Room::query()->where('room_number', '101')->firstOrFail();

        Storage::disk('supabase-rooms')->assertExists($room->image_path);
        Storage::disk('public')->assertMissing($room->image_path);
        $this->assertStringStartsWith('https://cdn.test/kost-rooms/rooms/', (string) $room->image_url);
    }

    public function test_replacing_the_room_photo_deletes_the_previous_file()
    {
        Storage::fake('public');
        Storage::disk('public')->put('rooms/lama.png', 'lama');

        $room = Room::query()->create([
            'room_number' => '101',
            'type' => 'Lantai 1 - AC',
            'price_monthly' => 600000,
            'status' => 'kosong',
            'image_path' => 'rooms/lama.png',
        ]);

        $this->actingAs(User::factory()->create(['role' => 'admin']));

        $this->put(route('rooms.update', $room), array_merge($this->roomData(), [
            'image' => UploadedFile::fake()->image('baru.png'),
        ]))->assertSessionHasNoErrors()->assertRedirect();

        $room->refresh();

        Storage::disk('public')->assertMissing('rooms/lama.png');
        Storage::disk('public')->assertExists($room->image_path);
    }

    public function test_deleting_the_room_deletes_its_photo()
    {
        Storage::fake('public');
        Storage::disk('public')->put('rooms/101.png', 'png');

        $room = Room::query()->create([
            'room_number' => '101',
            'type' => 'Lantai 1 - AC',
            'price_monthly' => 600000,
            'status' => 'kosong',
            'image_path' => 'rooms/101.png',
        ]);

        $this->actingAs(User::factory()->create(['role' => 'admin']));

        $this->delete(route('rooms.destroy', $room))->assertRedirect();

        $this->assertModelMissing($room);
        Storage::disk('public')->assertMissing('rooms/101.png');
    }

    public function test_failed_upload_is_a_validation_error_on_the_image_field()
    {
        config()->set('filesystems.disks.supabase-rooms.driver', 's3');
        config()->set('media.disks.rooms', 'supabase-rooms');

        // Disk yang gagal menyimpan (mis. bucket tidak terjangkau).
        Storage::set('supabase-rooms', Mockery::mock(Filesystem::class, function (MockInterface $mock) {
            $mock->shouldReceive('putFileAs')->andThrow(
                UnableToWriteFile::atLocation('rooms/x.png', 'bucket unreachable'),
            );
        }));

        $this->actingAs(User::factory()->create(['role' => 'admin']));

        $this->post(route('rooms.store'), $this->roomData())
            ->assertSessionHasErrors(['image']);

        $this->assertSame(0, Room::query()->count());
    }

    /**
     * @return array<string, mixed>
     */
    private function roomData(): array
    {
        return [
            'room_number' => '101',
            'type' => 'Lantai 1 - AC',
            'price_monthly' => 600000,
            'status' => 'kosong',
            'image' => UploadedFile::fake()->image('kamar.png'),
        ];
    }
}
