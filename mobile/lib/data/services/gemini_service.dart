import 'package:cloud_firestore/cloud_firestore.dart';

import '../api_client.dart';
import 'push_service.dart';

/// Pesan pada percakapan Asisten AI Kost Akbar.
class GeminiChatMessage {
  const GeminiChatMessage({
    required this.isUser,
    required this.text,
    required this.timestamp,
  });

  factory GeminiChatMessage.fromFirestore(Map<String, dynamic> data) {
    final ts = data['created_at'];
    final date = ts is Timestamp ? ts.toDate() : DateTime.now();

    return GeminiChatMessage(
      isUser: data['is_user'] as bool? ?? false,
      text: data['text'] as String? ?? '',
      timestamp: date,
    );
  }

  final bool isUser;
  final String text;
  final DateTime timestamp;
}

/// Layanan Asisten AI Kost Akbar:
/// - Prompt dikirim ke backend Laravel (`POST /api/v1/ai/chat`) sehingga
///   kredensial `GEMINI_API_KEY` tersimpan aman di server web.
/// - Riwayat pesan disimpan di Cloud Firestore (`ai_chats/{userId}/messages`)
///   bila Firebase aktif.
class GeminiService {
  GeminiService(this._client);

  final ApiClient _client;

  bool get firestoreEnabled => PushService.firestoreEnabled;

  CollectionReference<Map<String, dynamic>> _messagesRef(int userId) =>
      FirebaseFirestore.instance
          .collection('ai_chats')
          .doc('$userId')
          .collection('messages');

  /// Stream real-time riwayat percakapan AI milik pengguna dari Firestore.
  Stream<List<GeminiChatMessage>> messagesStream(int userId) {
    return _messagesRef(userId)
        .orderBy('created_at', descending: false)
        .limitToLast(50)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => GeminiChatMessage.fromFirestore(doc.data()))
              .toList(),
        );
  }

  /// Simpan satu pesan ke Firestore (no-op bila Firebase nonaktif).
  Future<void> saveMessageToFirestore({
    required int userId,
    required bool isUser,
    required String text,
  }) async {
    if (!firestoreEnabled) return;

    await _messagesRef(userId).add({
      'is_user': isUser,
      'text': text,
      'created_at': FieldValue.serverTimestamp(),
    });
  }

  /// Hapus seluruh riwayat percakapan AI milik pengguna di Firestore.
  Future<void> clearHistory(int userId) async {
    if (!firestoreEnabled) return;

    final snap = await _messagesRef(userId).get();
    if (snap.docs.isEmpty) return;

    final batch = FirebaseFirestore.instance.batch();
    for (final doc in snap.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
  }

  /// Kirim prompt & riwayat singkat ke backend Laravel yang meneruskannya ke Gemini.
  Future<String> ask({
    required List<GeminiChatMessage> history,
    required String prompt,
  }) async {
    // Sertakan maksimal 10 pesan terakhir sebagai konteks percakapan.
    final recent = history.length > 10
        ? history.sublist(history.length - 10)
        : history;

    final json = await _client.post(
      '/api/v1/ai/chat',
      body: {
        'prompt': prompt,
        'history': [
          for (final msg in recent)
            {
              'role': msg.isUser ? 'user' : 'model',
              'text': msg.text,
            },
        ],
      },
    ) as Map<String, dynamic>;

    final data = json['data'] as Map<String, dynamic>?;
    final reply = (data?['reply'] as String? ?? '').trim();
    if (reply.isEmpty) {
      throw ApiException('Jawaban AI kosong. Silakan coba lagi.');
    }

    return reply;
  }
}
