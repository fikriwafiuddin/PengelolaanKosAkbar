<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin \App\Models\Room
 */
class RoomResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'room_number' => $this->room_number,
            'type' => $this->type,
            'price_monthly' => (float) $this->price_monthly,
            'price_formatted' => 'Rp '.number_format((float) $this->price_monthly, 0, ',', '.'),
            'status' => $this->status,
            'status_label' => $this->statusLabel(),
            'description' => $this->description,
            // URL foto kamar dari aksesor Room::image_url: relatif
            // (/storage/rooms/xxx.png) di disk lokal — klien mobile menggabungkan
            // dengan base URL API-nya; absolut (CDN Supabase) di disk Supabase.
            'image_url' => $this->when($this->image_path, $this->image_url),
            // Koleksi di-resolve ke array polos: object AnonymousResourceCollection
            // yang lolos dari resolve() koleksi LUAR masih Responsable, dan
            // PropsResolver Inertia memprosesnya via toResponse() sehingga
            // terbungkus {'data': [...]} — .map() di klien web gagal (fix
            // error "facilities.map is not a function" di halaman cetak
            // katalog). Bentuk JSON jalur API tidak berubah.
            'facilities' => $this->whenLoaded(
                'facilities',
                fn ($facilities) => FacilityResource::collection($facilities)->resolve(),
            ),
        ];
    }
}
