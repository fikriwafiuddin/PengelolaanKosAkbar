/// Kriptografi AES/CBC/PKCS5Padding (PKCS7) untuk enkripsi & dekripsi
/// data pribadi (PII) pada aplikasi mobile Flutter, mengacu pada Modul 14
/// Kriptografi AES (AES-128/192/256 CBC dengan IV 16 byte & dummy prefix).
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Prefix dummy sesuai modul dosen: 16 karakter nol + pemisah ":;".
const String kAesDummyPrefix = '0000000000000000:;';

/// Panjang kunci AES yang valid (16 = AES-128, 24 = AES-192, 32 = AES-256).
const List<int> kValidAesKeyLengths = [16, 24, 32];

/// Kunci & IV default untuk komunikasi dengan backend Kost Akbar.
const String kDefaultAesKey = 'Qwertyui87651234';
const String kDefaultAesIv = '1234567890123456';

/// Validasi & konversi secret key string ke bytes.
/// Melempar [ArgumentError] bila panjang key bukan 16, 24, atau 32 karakter.
Uint8List generateAesSecretKey(String secret) {
  if (!kValidAesKeyLengths.contains(secret.length)) {
    throw ArgumentError('Panjang key harus 16/24/32 karakter');
  }
  return Uint8List.fromList(utf8.encode(secret));
}

/// Membuat Initialization Vector (IV) 16 byte acak (atau dari string 16 byte).
Uint8List generateAesInitVector([String? fixedIv]) {
  if (fixedIv != null) {
    final bytes = utf8.encode(fixedIv);
    if (bytes.length != 16) {
      throw ArgumentError('Panjang IV harus 16 byte');
    }
    return Uint8List.fromList(bytes);
  }
  final random = math.Random.secure();
  return Uint8List.fromList(
    List<int>.generate(16, (_) => random.nextInt(256)),
  );
}

/// Enkripsi [plainText] menggunakan AES/CBC/PKCS5Padding (PKCS7)
/// dengan [kAesDummyPrefix] di awal, lalu mengembalikan hasil Base64.
String encryptAes(
  String plainText, {
  String secretKey = kDefaultAesKey,
  String iv = kDefaultAesIv,
}) {
  final keyBytes = generateAesSecretKey(secretKey);
  final ivBytes = generateAesInitVector(iv);

  final cipher = PaddedBlockCipherImpl(
    PKCS7Padding(),
    CBCBlockCipher(AESEngine()),
  )..init(
      true,
      PaddedBlockCipherParameters<ParametersWithIV<KeyParameter>, Null>(
        ParametersWithIV<KeyParameter>(KeyParameter(keyBytes), ivBytes),
        null,
      ),
    );

  final inputBytes = Uint8List.fromList(utf8.encode('$kAesDummyPrefix$plainText'));
  final encryptedBytes = cipher.process(inputBytes);
  return base64.encode(encryptedBytes);
}

/// Dekripsi [encryptedText] (Base64) menggunakan AES/CBC/PKCS5Padding (PKCS7)
/// dan membuang [kAesDummyPrefix] (pemisah ":;") sesuai modul dosen.
String decryptAes(
  String encryptedText, {
  String secretKey = kDefaultAesKey,
  String iv = kDefaultAesIv,
}) {
  final keyBytes = generateAesSecretKey(secretKey);
  final ivBytes = generateAesInitVector(iv);

  final cipher = PaddedBlockCipherImpl(
    PKCS7Padding(),
    CBCBlockCipher(AESEngine()),
  )..init(
      false,
      PaddedBlockCipherParameters<ParametersWithIV<KeyParameter>, Null>(
        ParametersWithIV<KeyParameter>(KeyParameter(keyBytes), ivBytes),
        null,
      ),
    );

  final encryptedBytes = base64.decode(encryptedText);
  final decryptedBytes = cipher.process(encryptedBytes);
  final decrypted = utf8.decode(decryptedBytes);

  if (decrypted.contains(':;')) {
    final parts = decrypted.split(':;');
    if (parts.length > 1) {
      return parts.sublist(1).join(':;');
    }
  }
  return decrypted;
}
