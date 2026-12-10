<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Kuitansi {{ $payment['receipt_no'] ?? $payment['id'] }}</title>
    <style>
        body { font-family: system-ui, -apple-system, sans-serif; background: #f5f5f4; color: #1c1917; margin: 0; padding: 16px; }
        .card { max-width: 520px; margin: 0 auto; background: #fff; border: 1px solid #d6d3d1; border-radius: 10px; padding: 24px; box-shadow: 0 2px 8px rgba(0,0,0,0.05); }
        .header { text-align: center; border-bottom: 2px solid #1c1917; padding-bottom: 12px; margin-bottom: 16px; }
        .header h1 { margin: 0; font-size: 20px; letter-spacing: 0.5px; }
        .header p { margin: 4px 0 0; font-size: 12px; color: #57534e; }
        .badge { display: inline-block; margin-top: 8px; padding: 3px 10px; border-radius: 999px; font-size: 11px; font-weight: 700; background: #ccfbf1; color: #0f766e; }
        table { width: 100%; border-collapse: collapse; font-size: 13px; }
        td { padding: 6px 0; vertical-align: top; }
        td.label { width: 42%; color: #57534e; }
        td.val { font-weight: 600; text-align: right; }
        .total-box { margin-top: 16px; padding: 12px 16px; background: #f5f5f4; border-radius: 8px; display: flex; justify-content: space-between; align-items: center; }
        .total-box span { font-size: 13px; color: #44403c; font-weight: 600; }
        .total-box strong { font-size: 18px; color: #0f766e; }
        .footer { margin-top: 20px; text-align: center; font-size: 11px; color: #78716c; border-top: 1px dashed #d6d3d1; padding-top: 12px; }
    </style>
</head>
<body>
    <div class="card">
        <div class="header">
            <h1>KOST AKBAR KEDIRI</h1>
            <p>Jl. Mastrip No.130, Sukorame, Kec. Mojoroto, Kota Kediri</p>
            <span class="badge">KUITANSI PEMBAYARAN RESMI</span>
        </div>

        <table>
            <tr>
                <td class="label">No. Kuitansi</td>
                <td class="val">{{ $payment['receipt_no'] ?? '-' }}</td>
            </tr>
            <tr>
                <td class="label">Diterima Dari</td>
                <td class="val">{{ $payment['resident_name'] ?? '-' }}</td>
            </tr>
            <tr>
                <td class="label">Kamar</td>
                <td class="val">Kamar {{ $payment['room_number'] ?? '-' }}</td>
            </tr>
            <tr>
                <td class="label">Periode</td>
                <td class="val">{{ $payment['invoice']['period_label'] ?? $payment['invoice']['period'] ?? '-' }}</td>
            </tr>
            <tr>
                <td class="label">Metode</td>
                <td class="val">{{ $payment['method_label'] ?? '-' }}</td>
            </tr>
            <tr>
                <td class="label">Tanggal Bayar</td>
                <td class="val">{{ $payment['paid_at_formatted'] ?? '-' }}</td>
            </tr>
            <tr>
                <td class="label">Diverifikasi Oleh</td>
                <td class="val">{{ $payment['verifier_name'] ?? '-' }}</td>
            </tr>
        </table>

        <div class="total-box">
            <span>Jumlah Diterima</span>
            <strong>{{ $payment['amount_formatted'] ?? '-' }}</strong>
        </div>

        <div class="footer">
            Dicetak: {{ $printedAt }} · Kuitansi {{ $payment['receipt_no'] ?? '' }}
        </div>
    </div>
</body>
</html>

