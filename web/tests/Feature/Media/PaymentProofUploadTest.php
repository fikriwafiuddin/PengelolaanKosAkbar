<?php

namespace Tests\Feature\Media;

use App\Models\Booking;
use App\Models\Invoice;
use App\Models\Payment;
use App\Models\Resident;
use App\Models\Room;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class PaymentProofUploadTest extends TestCase
{
    use RefreshDatabase;

    public function test_proof_is_stored_on_the_local_public_disk()
    {
        Storage::fake('public');
        [$user, $invoice] = $this->residentWithUnpaidInvoice();

        Sanctum::actingAs($user);

        $response = $this->postJson(route('api.v1.payments.store', $invoice), $this->paymentData())
            ->assertCreated();

        $payment = Payment::query()->firstOrFail();

        Storage::disk('public')->assertExists($payment->proof_path);
        $this->assertSame('/storage/'.$payment->proof_path, $response->json('data.proof_url'));
    }

    public function test_proof_is_stored_on_supabase_and_served_through_a_temporary_url()
    {
        Storage::fake('public');
        Storage::fake('supabase-payments');
        config()->set('filesystems.disks.supabase-payments.driver', 's3');
        config()->set('media.disks.proofs', 'supabase-payments');
        [$user, $invoice] = $this->residentWithUnpaidInvoice();

        Sanctum::actingAs($user);

        $response = $this->postJson(route('api.v1.payments.store', $invoice), $this->paymentData())
            ->assertCreated();

        $payment = Payment::query()->firstOrFail();

        Storage::disk('supabase-payments')->assertExists($payment->proof_path);
        Storage::disk('public')->assertMissing($payment->proof_path);
        $this->assertStringContainsString(
            $payment->proof_path.'?expiration=',
            (string) $response->json('data.proof_url'),
        );
    }

    public function test_cash_payments_have_no_proof_url()
    {
        Storage::fake('public');
        [$user, $invoice] = $this->residentWithUnpaidInvoice();

        Sanctum::actingAs($user);

        $response = $this->postJson(route('api.v1.payments.store', $invoice), [
            'amount' => 500000,
            'method' => 'tunai',
        ])->assertCreated()->assertJsonPath('data.status', 'pending');

        // Tunai (tanpa bukti): kunci tetap ada dengan nilai null.
        $this->assertArrayHasKey('proof_url', $response->json('data'));
        $this->assertNull($response->json('data.proof_url'));
    }

    /**
     * Satu penghuni aktif dengan tagihan bulan ini yang belum dibayar.
     *
     * @return array{0: User, 1: Invoice}
     */
    private function residentWithUnpaidInvoice(): array
    {
        $user = User::factory()->create(['status' => User::STATUS_ACTIVE]);

        $room = Room::query()->create([
            'room_number' => '101',
            'type' => 'Lantai 1 - AC',
            'price_monthly' => 600000,
            'status' => 'terisi',
        ]);

        $resident = Resident::query()->create([
            'user_id' => $user->id,
            'full_name' => $user->name,
        ]);

        $booking = Booking::query()->create([
            'resident_id' => $resident->id,
            'room_id' => $room->id,
            'start_date' => now()->startOfMonth(),
            'duration_months' => 12,
            'status' => 'aktif',
        ]);

        $invoice = Invoice::query()->create([
            'booking_id' => $booking->id,
            'period' => now()->format('Y-m'),
            'amount' => $room->price_monthly,
            'due_date' => now()->copy()->day(25),
            'status' => 'belum_bayar',
        ]);

        return [$user, $invoice];
    }

    /**
     * @return array<string, mixed>
     */
    private function paymentData(): array
    {
        return [
            'amount' => 500000,
            'method' => 'transfer',
            'proof' => UploadedFile::fake()->image('bukti.jpg'),
        ];
    }
}
