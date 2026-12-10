<?php

use App\Http\Controllers\Web\ChatController;
use App\Http\Controllers\Web\DashboardController;
use App\Http\Controllers\Web\FinanceController;
use App\Http\Controllers\Web\PaymentController;
use App\Http\Controllers\Web\ResidentController;
use App\Http\Controllers\Web\RoomController;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| Rute Web Admin (Dashboard)
|--------------------------------------------------------------------------
| Dashboard web khusus admin (pengelola kos). Penghuni menggunakan
| aplikasi mobile yang terhubung melalui REST API.
*/

Route::redirect('/', '/dashboard');

// Kuitansi publik untuk WebView aplikasi mobile penghuni
Route::get('receipt/{payment}', [PaymentController::class, 'publicReceipt'])
    ->whereNumber('payment')
    ->name('payments.public-receipt');

Route::middleware(['auth', 'verified', 'admin'])->group(function () {
    Route::get('dashboard', [DashboardController::class, 'index'])->name('dashboard');

    // Data kamar: CRUD + cetak katalog
    Route::get('rooms/print', [RoomController::class, 'print'])->name('rooms.print');
    Route::resource('rooms', RoomController::class)->except(['create', 'edit', 'show']);

    // Data penghuni: direktori biodata + validasi akun baru
    Route::get('residents', [ResidentController::class, 'index'])->name('residents.index');
    Route::put('residents/{user}/validation', [ResidentController::class, 'updateStatus'])
        ->whereNumber('user')
        ->name('residents.validation.update');

    // Verifikasi pembayaran sewa + cetak kuitansi (Sprint 2)
    Route::get('payments', [PaymentController::class, 'index'])->name('payments.index');
    Route::get('payments/{payment}/receipt', [PaymentController::class, 'receipt'])
        ->whereNumber('payment')
        ->name('payments.receipt');
    Route::put('payments/{payment}/verification', [PaymentController::class, 'update'])
        ->whereNumber('payment')
        ->name('payments.verification.update');

    // Data Tunggakan Penghuni (Menu Baru)
    Route::get('arrears', [\App\Http\Controllers\Web\ArrearsController::class, 'index'])->name('arrears.index');

    // Chat grup & pengumuman resmi (Sprint 3)
    Route::get('chat', [ChatController::class, 'index'])->name('chat.index');
    Route::post('chat/rooms', [ChatController::class, 'storeRoom'])->name('chat.rooms.store');
    Route::post('chat/rooms/{room}/messages', [ChatController::class, 'storeMessage'])
        ->whereNumber('room')
        ->name('chat.messages.store');
    Route::put('chat/messages/{message}/complaint-status', [ChatController::class, 'updateComplaintStatus'])
        ->whereNumber('message')
        ->name('chat.messages.complaint-status');

    // Laporan keuangan: rekap kas, laba + ekspor & cetak PDF (Sprint 4)
    Route::get('finance', [FinanceController::class, 'index'])->name('finance.index');
    Route::get('finance/export', [FinanceController::class, 'export'])->name('finance.export');
    Route::get('finance/print', [FinanceController::class, 'print'])->name('finance.print');

    // Pengeluaran operasional: halaman sendiri (Rev-2)
    Route::get('expenses', [FinanceController::class, 'expenseIndex'])->name('expenses.index');
    Route::post('expenses', [FinanceController::class, 'storeExpense'])->name('expenses.store');
    Route::delete('expenses/{expense}', [FinanceController::class, 'destroyExpense'])
        ->whereNumber('expense')
        ->name('expenses.destroy');

    // Alias lama agar link lama (mis. dari flash redirect) tetap bekerja
    Route::post('finance/expenses', [FinanceController::class, 'storeExpense'])->name('finance.expenses.store');
    Route::delete('finance/expenses/{expense}', [FinanceController::class, 'destroyExpense'])
        ->whereNumber('expense')
        ->name('finance.expenses.destroy');
});

require __DIR__.'/settings.php';
