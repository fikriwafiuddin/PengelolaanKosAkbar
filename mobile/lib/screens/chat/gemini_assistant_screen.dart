import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../data/api_client.dart';
import '../../data/services/gemini_service.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';

/// Layar chat interaktif dengan Asisten AI Kost Akbar (Gemini AI).
/// - Kredensial Gemini disimpan aman di server web Laravel (`POST /api/v1/ai/chat`).
/// - Riwayat percakapan disimpan di Cloud Firestore (`ai_chats/{userId}/messages`).
class GeminiAssistantScreen extends StatefulWidget {
  const GeminiAssistantScreen({super.key});

  @override
  State<GeminiAssistantScreen> createState() => _GeminiAssistantScreenState();
}

class _GeminiAssistantScreenState extends State<GeminiAssistantScreen> {
  late final GeminiService _gemini;
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  StreamSubscription<List<GeminiChatMessage>>? _firestoreSub;
  List<GeminiChatMessage> _messages = [];
  bool _sending = false;
  int? _userId;
  bool _usingFirestore = false;

  static const List<String> _quickPrompts = [
    'Kamar apa saja yang masih kosong dan berapa harganya?',
    'Cek ringkasan tagihan sewa saya saat ini',
    'Bagaimana cara memesan kamar dan bayar tagihan?',
    'Rekomendasikan kamar AC yang tersedia',
  ];

  @override
  void initState() {
    super.initState();
    _gemini = GeminiService(context.read<ApiClient>());
    final user = context.read<AuthProvider>().user;
    _userId = user?.id;
    _usingFirestore = _gemini.firestoreEnabled && _userId != null;

    if (_usingFirestore) {
      _firestoreSub = _gemini.messagesStream(_userId!).listen(
        (docs) {
          if (!mounted) return;
          setState(() => _messages = docs);
          _scrollToBottom();
        },
        onError: (_) {
          // Jika aturan Firestore atau koneksi gagal, lanjut mode lokal.
          if (!mounted) return;
          setState(() => _usingFirestore = false);
        },
      );
    }
  }

  @override
  void dispose() {
    _firestoreSub?.cancel();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String _welcomeText() {
    final user = context.read<AuthProvider>().user;
    final firstName =
        (user?.resident?.fullName ?? user?.name ?? 'Penghuni').split(' ').first;
    return 'Halo $firstName! Saya Asisten AI Kost Akbar (Gemini).\n'
        'Tanyakan apa saja soal kamar kosong, harga, fasilitas, '
        'tagihan Anda, atau panduan penggunaan aplikasi.';
  }

  Future<void> _resetChat() async {
    if (_sending) return;
    if (_usingFirestore && _userId != null) {
      try {
        await _gemini.clearHistory(_userId!);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menghapus riwayat: $e')),
        );
        return;
      }
    } else {
      setState(() => _messages = []);
    }
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _inputController.text).trim();
    if (text.isEmpty || _sending) return;

    if (preset == null) {
      _inputController.clear();
    }

    final historySnapshot = List<GeminiChatMessage>.from(_messages);
    setState(() => _sending = true);

    if (_usingFirestore && _userId != null) {
      try {
        await _gemini.saveMessageToFirestore(
          userId: _userId!,
          isUser: true,
          text: text,
        );
      } catch (_) {
        // Tetap lanjutkan kirim ke server web meski tulis Firestore gagal.
      }
    } else {
      setState(() {
        _messages = [
          ..._messages,
          GeminiChatMessage(
            isUser: true,
            text: text,
            timestamp: DateTime.now(),
          ),
        ];
      });
    }
    _scrollToBottom();

    try {
      final reply = await _gemini.ask(
        history: historySnapshot,
        prompt: text,
      );
      if (!mounted) return;

      if (_usingFirestore && _userId != null) {
        await _gemini.saveMessageToFirestore(
          userId: _userId!,
          isUser: false,
          text: reply,
        );
      } else {
        setState(() {
          _messages = [
            ..._messages,
            GeminiChatMessage(
              isUser: false,
              text: reply,
              timestamp: DateTime.now(),
            ),
          ];
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      final errorText = '⚠️ ${e.message}';
      if (_usingFirestore && _userId != null) {
        await _gemini.saveMessageToFirestore(
          userId: _userId!,
          isUser: false,
          text: errorText,
        );
      } else {
        setState(() {
          _messages = [
            ..._messages,
            GeminiChatMessage(
              isUser: false,
              text: errorText,
              timestamp: DateTime.now(),
            ),
          ];
        });
      }
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final displayed = _messages.isEmpty
        ? [
            GeminiChatMessage(
              isUser: false,
              text: _welcomeText(),
              timestamp: DateTime.now(),
            ),
          ]
        : _messages;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Asisten AI Kost Akbar'),
            Text(
              _usingFirestore
                  ? 'Gemini AI • Riwayat tersimpan di Firestore'
                  : 'Gemini AI • Terhubung ke Server Web',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Mulai ulang chat',
            onPressed: _sending ? null : _resetChat,
            icon: const Icon(Icons.delete_sweep_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Daftar pesan chat
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                itemCount: displayed.length + (_sending ? 1 : 0),
                itemBuilder: (context, index) {
                  if (_sending && index == displayed.length) {
                    return const _TypingBubble();
                  }
                  return _MessageBubble(message: displayed[index]);
                },
              ),
            ),

            // Saran pertanyaan cepat
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _quickPrompts.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final q = _quickPrompts[index];
                  return ActionChip(
                    label: Text(
                      q,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textDark,
                      ),
                    ),
                    backgroundColor: Colors.white,
                    side: BorderSide(
                      color: AppColors.terracotta.withValues(alpha: 0.25),
                    ),
                    onPressed: _sending ? null : () => _send(q),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),

            // Input pesan
            Container(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText: 'Tanya seputar kamar, harga, atau tagihan...',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton.filled(
                    onPressed: _sending ? null : () => _send(),
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.terracotta,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final GeminiChatMessage message;

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    final timeStr = DateFormat('HH:mm').format(message.timestamp);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            CircleAvatar(
              radius: 16,
              backgroundColor: AppColors.terracotta.withValues(alpha: 0.14),
              child: const Icon(
                Icons.auto_awesome_rounded,
                size: 18,
                color: AppColors.terracotta,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isUser ? AppColors.terracotta : Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isUser ? 16 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 16),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment:
                    isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    message.text,
                    style: TextStyle(
                      color: isUser ? Colors.white : AppColors.textDark,
                      fontSize: 13.5,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    timeStr,
                    style: TextStyle(
                      color: isUser
                          ? Colors.white.withValues(alpha: 0.75)
                          : AppColors.textMuted,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: AppColors.terracotta.withValues(alpha: 0.14),
            child: const Icon(
              Icons.auto_awesome_rounded,
              size: 18,
              color: AppColors.terracotta,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.terracotta,
                  ),
                ),
                SizedBox(width: 10),
                Text(
                  'Gemini sedang mengetik...',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
