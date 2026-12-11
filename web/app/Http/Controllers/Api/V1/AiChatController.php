<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Services\InvoiceService;
use App\Services\RoomService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Http;

/**
 * Endpoint Asisten AI Kost Akbar (Gemini AI) untuk aplikasi mobile.
 * API key disimpan aman di server (.env) sehingga tidak terekspos di klien.
 */
class AiChatController extends Controller
{
    public function __construct(
        private readonly RoomService $rooms,
        private readonly InvoiceService $invoices,
    ) {}

    /**
     * POST /api/v1/ai/chat — kirim prompt ke Gemini AI dengan konteks data Kost Akbar.
     */
    public function chat(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'prompt' => ['required', 'string', 'max:2000'],
            'history' => ['nullable', 'array', 'max:12'],
            'history.*.role' => ['required_with:history', 'in:user,model'],
            'history.*.text' => ['required_with:history', 'string', 'max:4000'],
        ]);

        $apiKey = (string) config('services.gemini.api_key');
        if (trim($apiKey) === '') {
            return response()->json([
                'message' => 'GEMINI_API_KEY belum dikonfigurasi di server web (.env).',
            ], 503);
        }

        $model = (string) config('services.gemini.model', 'gemini-2.5-flash');
        $systemContext = $this->buildSystemContext($request->user());

        $contents = [];
        foreach ($validated['history'] ?? [] as $item) {
            $contents[] = [
                'role' => $item['role'],
                'parts' => [['text' => $item['text']]],
            ];
        }
        $contents[] = [
            'role' => 'user',
            'parts' => [['text' => $validated['prompt']]],
        ];

        $endpoint = sprintf(
            'https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent?key=%s',
            $model,
            $apiKey,
        );

        try {
            $response = Http::timeout(30)
                ->acceptJson()
                ->post($endpoint, [
                    'systemInstruction' => [
                        'parts' => [['text' => $systemContext]],
                    ],
                    'contents' => $contents,
                    'generationConfig' => [
                        'temperature' => 0.4,
                        'maxOutputTokens' => 700,
                    ],
                ]);
        } catch (\Throwable $e) {
            return response()->json([
                'message' => 'Gagal menghubungi layanan Gemini AI. Silakan coba lagi.',
            ], 502);
        }

        if ($response->failed()) {
            $errorMsg = $response->json('error.message')
                ?? 'Permintaan ke Gemini AI gagal diproses.';

            return response()->json([
                'message' => $errorMsg,
            ], $response->status() >= 400 && $response->status() < 500 ? 422 : 502);
        }

        $parts = $response->json('candidates.0.content.parts', []);
        $reply = collect($parts)
            ->pluck('text')
            ->filter()
            ->implode('');

        $reply = trim($reply);
        if ($reply === '') {
            return response()->json([
                'message' => 'Gemini AI tidak mengembalikan jawaban. Silakan coba lagi.',
            ], 502);
        }

        return response()->json([
            'data' => [
                'reply' => $reply,
            ],
        ]);
    }

    private function buildSystemContext(User $user): string
    {
        $user->loadMissing('resident.activeBooking.room');

        $lines = [
            'Kamu adalah "Asisten Kost Akbar", asisten virtual resmi untuk aplikasi mobile Kost Akbar.',
            'Jawablah dalam bahasa Indonesia yang ramah, ringkas, jelas, dan akurat berdasarkan data berikut.',
            'Jika ada informasi yang tidak tercantum di data, sampaikan dengan jujur dan sarankan pengguna menghubungi pengelola lewat menu Chat.',
            '',
            '=== INFORMASI PENGGUNA ===',
            sprintf('- Nama: %s (%s)', $user->resident?->full_name ?? $user->name, $user->email),
        ];

        $activeRoom = $user->resident?->activeBooking?->room;
        if ($activeRoom) {
            $lines[] = sprintf('- Kamar aktif: Kamar %s (%s)', $activeRoom->room_number, $activeRoom->type);
        } else {
            $lines[] = '- Status sewa: Belum memiliki kamar aktif.';
        }

        // Data kamar dari database
        $rooms = $this->rooms->list([], 20);
        $availableCount = $rooms->getCollection()->where('status', 'kosong')->count();
        $lines[] = '';
        $lines[] = sprintf('=== DATA KAMAR KOST AKBAR (Total %d kamar, %d tersedia) ===', $rooms->total(), $availableCount);

        foreach ($rooms->getCollection() as $room) {
            $facilities = $room->relationLoaded('facilities')
                ? $room->facilities->pluck('name')->implode(', ')
                : '';
            $lines[] = sprintf(
                '- Kamar %s | Tipe: %s | Harga: Rp %s/bulan | Status: %s%s',
                $room->room_number,
                $room->type,
                number_format((float) $room->price_monthly, 0, ',', '.'),
                $room->statusLabel(),
                $facilities !== '' ? " | Fasilitas: $facilities" : '',
            );
        }

        // Data tagihan penghuni dari database
        ['invoices' => $invoices, 'summary' => $summary] = $this->invoices->listForUser($user);
        $lines[] = '';
        $lines[] = '=== DATA TAGIHAN PENGGUNA ===';
        $lines[] = sprintf('- Total tagihan: %d', $summary['total_count'] ?? 0);
        $lines[] = sprintf(
            '- Belum dibayar: %d tagihan (Rp %s)',
            $summary['unpaid_count'] ?? 0,
            number_format((float) ($summary['unpaid_amount'] ?? 0), 0, ',', '.'),
        );
        if (! empty($summary['next_due_date'])) {
            $lines[] = sprintf('- Jatuh tempo terdekat: %s', $summary['next_due_date']);
        }
        foreach ($invoices->take(5) as $inv) {
            $lines[] = sprintf(
                '  * %s (Kamar %s): Rp %s — %s%s',
                $inv->periodLabel(),
                $inv->booking?->room?->room_number ?? '-',
                number_format((float) $inv->amount, 0, ',', '.'),
                $inv->statusLabel(),
                $inv->isOverdue() ? ' [TERLAMBAT]' : '',
            );
        }

        $lines[] = '';
        $lines[] = '=== PANDUAN SINGKAT APLIKASI ===';
        $lines[] = '- Pemesanan kamar: Menu Beranda -> pilih kamar berstatus Kosong -> Ajukan Booking.';
        $lines[] = '- Pembayaran sewa: Menu Tagihan -> pilih tagihan -> Unggah Bukti Bayar (bisa foto langsung pakai CameraX) -> tunggu verifikasi admin.';
        $lines[] = '- Kuitansi resmi: Buka tombol Lihat Kuitansi (WebView) pada tagihan berstatus Lunas.';
        $lines[] = '- Lokasi kos: Bisa dilihat di peta OpenStreetMap dari halaman Beranda atau Detail Kamar.';

        return implode("\n", $lines);
    }
}

