import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../chat/presentation/providers/chat_provider.dart';
import '../models/chat_thread.dart';

/// Maps realtime Firestore conversations (`chats`) onto Provider Inbox threads.
final messagesProvider = Provider<List<RenterMessageThread>>((ref) {
  final chats = ref.watch(chatConversationsProvider).value ?? const [];
  return [
    for (var i = 0; i < chats.length; i++)
      RenterMessageThread(
        id: chats[i].id,
        renterName: chats[i].userName,
        renterAvatar: chats[i].userAvatar,
        productTag: chats[i].productTitle,
        useLavenderTag: i.isOdd,
        lastMessage: chats[i].lastMessage,
        timeLabel: chats[i].lastTimeLabel,
        unreadCount: chats[i].unreadCount,
        messages: const [],
      ),
  ];
});
