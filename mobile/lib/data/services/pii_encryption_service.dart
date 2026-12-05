import 'package:flutter/foundation.dart';

import '../api_client.dart';
import '../pii_crypto.dart';

/// Enkripsi banyak field PII sekaligus di isolate terpisah (compute)
/// menggunakan AES/CBC/PKCS5Padding (sesuai modul dosen).
/// Harus top-level: compute() tidak menerima closure/metode instance.
Map<String, String> _encryptAesFields(Map<String, String> fields) {
  return {
    for (final entry in fields.entries)
      entry.key: entry.value.isEmpty ? entry.value : encryptAes(entry.value),
  };
}

/// Enkripsi data pribadi (PII) sisi aplikasi mobile menggunakan metode AES
/// (AES-128-CBC + PKCS5/PKCS7 Padding) sesuai modul dosen.
class PiiEncryptionService {
  PiiEncryptionService(this._client);

  // Disimpan untuk kompatibilitas constructor dengan AuthService.
  // ignore: unused_field
  final ApiClient _client;

  /// Enkripsi field PII yang diberikan menggunakan AES/CBC/PKCS5Padding.
  /// Nilai kosong/null dilewatkan.
  Future<Map<String, String>> encryptFields(Map<String, String?> fields) async {
    final normalized = fields.map((key, value) => MapEntry(key, value ?? ''));

    return compute(_encryptAesFields, normalized);
  }
}
