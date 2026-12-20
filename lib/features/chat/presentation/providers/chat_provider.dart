import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/services/api_client.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/chat_repository.dart';
import '../../domain/chat_models.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return FirestoreApiChatRepository(ref.read(apiClientProvider));
});

final chatConversationsProvider = StreamProvider<List<SupportConversation>>((ref) {
  final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
  return ref.watch(chatRepositoryProvider).watchConversations(uid);
});

final chatConversationByIdProvider =
    StreamProvider.family<SupportConversation?, String>((ref, chatId) {
  final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
  return ref
      .watch(chatRepositoryProvider)
      .watchConversationById(chatId, currentUid: uid);
});

final chatMessagesProvider =
    StreamProvider.family<List<SupportChatMessage>, String>((ref, chatId) {
  final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
  return ref
      .watch(chatRepositoryProvider)
      .watchMessages(chatId, currentUid: uid);
});
