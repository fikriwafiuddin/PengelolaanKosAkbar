<?php

use App\Services\PiiEncryptionService;
use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('payments', function (Blueprint $table) {
            if (Schema::hasColumn('payments', 'encrypted_data')) {
                $table->dropColumn('encrypted_data');
            }
            $table->text('amount')->change();
            $table->string('method', 255)->change();
            $table->string('receipt_no', 255)->nullable()->change();
        });

        Schema::table('invoices', function (Blueprint $table) {
            $table->string('period', 255)->change();
            $table->text('amount')->change();
            $table->string('due_date', 255)->change();
            $table->string('status', 255)->change();
        });

        // Enkripsi data existing di tabel payments
        DB::table('payments')->orderBy('id')->chunkById(100, function ($rows) {
            foreach ($rows as $row) {
                DB::table('payments')->where('id', $row->id)->update([
                    'amount' => PiiEncryptionService::encryptAes((string) $row->amount),
                    'method' => PiiEncryptionService::encryptAes((string) $row->method),
                    'receipt_no' => $row->receipt_no !== null
                        ? PiiEncryptionService::encryptAes((string) $row->receipt_no)
                        : null,
                ]);
            }
        });

        // Enkripsi data existing di tabel invoices
        DB::table('invoices')->orderBy('id')->chunkById(100, function ($rows) {
            foreach ($rows as $row) {
                DB::table('invoices')->where('id', $row->id)->update([
                    'period' => PiiEncryptionService::encryptAes((string) $row->period),
                    'amount' => PiiEncryptionService::encryptAes((string) $row->amount),
                    'due_date' => PiiEncryptionService::encryptAes((string) $row->due_date),
                    'status' => PiiEncryptionService::encryptAes((string) $row->status),
                ]);
            }
        });
    }

    public function down(): void
    {
        // Tidak mengembalikan tipe kolom agar data tidak terpotong
    }
};

