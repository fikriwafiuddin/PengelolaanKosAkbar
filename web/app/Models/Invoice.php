<?php

namespace App\Models;

use App\Services\PiiEncryptionService;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Casts\Attribute;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Support\Carbon;

/**
 * Tagihan sewa bulanan per periode (YYYY-MM).
 *
 * @property int $id
 * @property int $booking_id
 * @property string $period
 * @property float $amount
 * @property Carbon $due_date
 * @property string $status belum_bayar|lunas
 * @property Carbon|null $created_at
 * @property Carbon|null $updated_at
 */
#[Fillable(['booking_id', 'period', 'amount', 'due_date', 'status'])]
class Invoice extends Model
{
    /** @use HasFactory<\Database\Factories\InvoiceFactory> */
    use HasFactory;

    protected function casts(): array
    {
        return [];
    }

    protected function period(): Attribute
    {
        return Attribute::make(
            get: fn ($value) => PiiEncryptionService::decryptAes($value) ?? $value,
            set: fn ($value) => PiiEncryptionService::encryptAes((string) $value),
        );
    }

    protected function amount(): Attribute
    {
        return Attribute::make(
            get: fn ($value) => (float) (PiiEncryptionService::decryptAes($value) ?? $value),
            set: fn ($value) => PiiEncryptionService::encryptAes((string) $value),
        );
    }

    protected function dueDate(): Attribute
    {
        return Attribute::make(
            get: fn ($value) => Carbon::parse(PiiEncryptionService::decryptAes($value) ?? $value),
            set: fn ($value) => PiiEncryptionService::encryptAes(
                $value instanceof Carbon ? $value->toDateString() : (string) $value
            ),
        );
    }

    protected function status(): Attribute
    {
        return Attribute::make(
            get: fn ($value) => PiiEncryptionService::decryptAes($value) ?? $value,
            set: fn ($value) => PiiEncryptionService::encryptAes((string) $value),
        );
    }

    /**
     * Pemesanan pemilik tagihan ini.
     */
    public function booking(): BelongsTo
    {
        return $this->belongsTo(Booking::class);
    }

    /**
     * Pembayaran-pembayaran untuk tagihan ini.
     */
    public function payments(): HasMany
    {
        return $this->hasMany(Payment::class);
    }

    /**
     * Label status dalam bahasa Indonesia untuk ditampilkan di UI.
     */
    public function statusLabel(): string
    {
        return match ($this->status) {
            'belum_bayar' => 'Belum Bayar',
            'lunas' => 'Lunas',
            default => $this->status,
        };
    }

    /**
     * Nama periode dalam bahasa Indonesia, mis. "Oktober 2026".
     */
    public function periodLabel(): string
    {
        return Carbon::parse($this->period.'-01')
            ->locale('id')
            ->translatedFormat('F Y');
    }

    /**
     * Apakah tagihan sudah lewat jatuh tempo tapi belum dibayar.
     */
    public function isOverdue(): bool
    {
        return $this->status === 'belum_bayar' && $this->due_date->isPast();
    }
}
