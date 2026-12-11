import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/api_client.dart';
import '../../data/models/chat_room.dart';
import '../../data/services/chat_service.dart';
import '../../theme/app_theme.dart';
import 'chat_room_screen.dart';
import 'gemini_assistant_screen.dart';

/// Tab Chat: daftar grup chat penghuni beserta badge belum dibaca
/// (Sprint 3 — mengikuti desain UI "Chat").
class ChatRoomsScreen extends StatefulWidget {
  const ChatRoomsScreen({super.key});

  @override
  State<ChatRoomsScreen> createState() => _ChatRoomsScreenState();
}

class _ChatRoomsScreenState extends State<ChatRoomsScreen> {
  late final ChatService _chat;
  ChatRoomList? _list;
  bool _loading = true;
  bool _blocked = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _chat = ChatService(context.read<ApiClient>());
    _fetch();
  }

  @override
  void dispose() {
    // Layar daftar dimuat ulang tiap dibuka (IndexedStack tidak dipakai),
    // jadi tidak perlu timer di sini.
    super.dispose();
  }

  Future<void> _fetch() async {
    setState(() {
      _error = null;
      _blocked = false;
    });

    try {
      final list = await _chat.rooms();
      setState(() => _list = list);
    } on ApiException catch (e) {
      // 403: chat hanya untuk penghuni yang sedang menyewa kamar.
      setState(() {
        _blocked = e.statusCode == 403;
        _error = e.message;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chat'),
        actions: [
          IconButton(
            tooltip: 'Asisten AI Kost Akbar',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const GeminiAssistantScreen(),
              ),
            ),
            icon: const Icon(
              Icons.auto_awesome_rounded,
              color: AppColors.terracotta,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.terracotta,
          onRefresh: _fetch,
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.terracotta))
              : _blocked
                  ? ListView(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 8),
                      children: const [
                        _GeminiAssistantCard(),
                        SizedBox(height: 140),
                        Icon(Icons.lock_outline,
                            size: 44, color: AppColors.textMuted),
                        SizedBox(height: 12),
                        Text(
                          'Chat grup hanya untuk penghuni yang sedang menyewa kamar.',
                          textAlign: TextAlign.center,
                          style:
                              TextStyle(color: AppColors.textDark, height: 1.6),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Silakan pesan kamar terlebih dahulu melalui menu Beranda, '
                          'atau gunakan Asisten AI di atas untuk bertanya.',
                          textAlign: TextAlign.center,
                          style:
                              TextStyle(color: AppColors.textMuted, height: 1.6),
                        ),
                      ])
                  : _error != null
                  ? ListView(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 8),
                      children: [
                        const _GeminiAssistantCard(),
                        SizedBox(height: MediaQuery.of(context).size.height / 4),
                        Text(_error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.textMuted)),
                        const SizedBox(height: 12),
                        Center(
                          child: OutlinedButton(
                              onPressed: _fetch, child: const Text('Coba Lagi')),
                        ),
                      ])
                  : list == null || list.rooms.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 8),
                          children: const [
                            _GeminiAssistantCard(),
                            SizedBox(height: 140),
                            Icon(Icons.chat_outlined,
                                size: 44, color: AppColors.textMuted),
                            SizedBox(height: 12),
                            Text(
                              'Belum ada grup chat.\nHubungi pengelola untuk info lebih lanjut.',
                              textAlign: TextAlign.center,
                              style:
                                  TextStyle(color: AppColors.textMuted, height: 1.6),
                            ),
                          ])
                      : ListView(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 8),
                          children: [
                            const _GeminiAssistantCard(),
                            for (final room in list.rooms)
                              _RoomTile(room: room),
                            const SizedBox(height: 20),
                          ],
                        ),
        ),
      ),
    );
  }
}

class _GeminiAssistantCard extends StatelessWidget {
  const _GeminiAssistantCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: AppColors.terracotta.withValues(alpha: 0.08),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.terracotta.withValues(alpha: 0.25)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const GeminiAssistantScreen(),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.terracotta,
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Asisten AI Kost Akbar',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: AppColors.textDark,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Tanya kamar kosong, harga, & tagihan (Gemini AI)',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.terracotta,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({required this.room});

  final ChatRoom room;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => ChatRoomScreen(roomId: room.id, roomName: room.name),
        )),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Stack(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.terracotta, Color(0xFFC2542C)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      room.name.trim().substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  if (room.unreadCount > 0)
                    Positioned(
                      right: -4,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: AppColors.terracotta,
                          shape: BoxShape.circle,
                        ),
                        constraints: const BoxConstraints(minWidth: 18),
                        child: Text(
                          '${room.unreadCount}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      room.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      room.lastMessage != null
                          ? (room.lastMessage!.isAnnouncement
                              ? '📢 ${room.lastMessage!.body}'
                              : room.lastMessage!.body)
                          : 'Belum ada pesan',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: room.unreadCount > 0
                            ? AppColors.textDark
                            : AppColors.textMuted,
                        fontWeight: room.unreadCount > 0
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${room.membersCount} anggota',
                    style: const TextStyle(
                        fontSize: 10.5, color: AppColors.textMuted),
                  ),
                  if (room.lastMessage?.sentAtFormatted != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      room.lastMessage!.sentAtFormatted!,
                      style: const TextStyle(
                          fontSize: 10, color: AppColors.textMuted),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
