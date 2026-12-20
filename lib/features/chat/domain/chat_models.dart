/// Domain models for real-time renter <-> provider messaging backed by Firestore `chats`.
class SupportChatMessage {
  const SupportChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderUid,
    required this.text,
    required this.timestampLabel,
    required this.isSentByUser,
    this.createdAt,
    this.deliveredTo = const [],
    this.readBy = const [],
    this.isDelivered = true,
    this.isRead = false,
  });

  final String id;
  final String conversationId;
  final String senderUid;
  final String text;
  final String timestampLabel;
  final bool isSentByUser;
  final DateTime? createdAt;
  final List<String> deliveredTo;
  final List<String> readBy;
  final bool isDelivered;
  final bool isRead;

  factory SupportChatMessage.fromFirestore(
    String id,
    String conversationId,
    Map<String, dynamic> map, {
    required String currentUid,
  }) {
    final senderUid = map['senderUid']?.toString() ?? '';
    final createdAt = DateTime.tryParse(map['createdAt']?.toString() ?? '');
    final deliveredTo = (map['deliveredTo'] as List?)
            ?.map((e) => e.toString())
            .toList() ??
        const <String>[];
    final readBy =
        (map['readBy'] as List?)?.map((e) => e.toString()).toList() ??
            const <String>[];

    final recipientHasRead =
        readBy.any((uid) => uid.isNotEmpty && uid != senderUid);

    return SupportChatMessage(
      id: id,
      conversationId: conversationId,
      senderUid: senderUid,
      text: map['text']?.toString() ?? '',
      createdAt: createdAt,
      timestampLabel: _formatMsgTime(createdAt),
      isSentByUser: senderUid == currentUid,
      deliveredTo: deliveredTo,
      readBy: readBy,
      isDelivered: deliveredTo.isNotEmpty || createdAt != null,
      isRead: recipientHasRead,
    );
  }

  SupportChatMessage copyWith({
    bool? isDelivered,
    bool? isRead,
  }) {
    return SupportChatMessage(
      id: id,
      conversationId: conversationId,
      senderUid: senderUid,
      text: text,
      timestampLabel: timestampLabel,
      isSentByUser: isSentByUser,
      createdAt: createdAt,
      deliveredTo: deliveredTo,
      readBy: readBy,
      isDelivered: isDelivered ?? this.isDelivered,
      isRead: isRead ?? this.isRead,
    );
  }
}

class SupportConversation {
  const SupportConversation({
    required this.id,
    required this.participants,
    required this.userId,
    required this.userName,
    required this.userAvatar,
    required this.providerId,
    required this.providerName,
    required this.providerAvatar,
    required this.productId,
    required this.productTitle,
    required this.bookingId,
    required this.lastMessage,
    required this.lastTimeLabel,
    required this.unreadCount,
    this.lastMessageAt,
    this.chatType = 'rental',
    this.moderationStatus = 'normal',
    this.isReported = false,
  });

  final String id;
  final List<String> participants;
  final String userId;
  final String userName;
  final String userAvatar;
  final String providerId;
  final String providerName;
  final String providerAvatar;
  final String productId;
  final String productTitle;
  final String bookingId;
  final String lastMessage;
  final String lastTimeLabel;
  final int unreadCount;
  final DateTime? lastMessageAt;
  final String chatType;
  final String moderationStatus;
  final bool isReported;

  bool get isSupportChat =>
      chatType.toLowerCase() == 'support' ||
      providerId == 'support' ||
      id.startsWith('support_');

  String displayNameFor(String currentUid) {
    if (isSupportChat && currentUid != providerId) {
      return 'Rentiq Support';
    }
    if (currentUid.isNotEmpty && currentUid == providerId) {
      return userName.isNotEmpty ? userName : 'Renter';
    }
    return providerName.isNotEmpty ? providerName : 'Rentiq Provider';
  }

  String displayRoleLabelFor(String currentUid) {
    if (isSupportChat && currentUid != providerId) {
      return 'Rentiq Support';
    }
    if (currentUid.isNotEmpty && currentUid == providerId) {
      return 'Renter';
    }
    return 'Provider';
  }

  String displayAvatarFor(String currentUid) {
    if (currentUid.isNotEmpty && currentUid == providerId) {
      return userAvatar;
    }
    return providerAvatar;
  }

  factory SupportConversation.fromFirestore(
    String id,
    Map<String, dynamic> map, {
    required String currentUid,
  }) {
    final unreadMap =
        (map['unreadCounts'] as Map?)?.cast<String, dynamic>() ?? const {};
    final unreadForMe = currentUid.isEmpty
        ? 0
        : (unreadMap[currentUid] as num?)?.toInt() ?? 0;
    final lastAt = DateTime.tryParse(map['lastMessageAt']?.toString() ?? '');
    return SupportConversation(
      id: id,
      participants: (map['participants'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const <String>[],
      userId: map['userId']?.toString() ?? '',
      userName: map['userName']?.toString() ?? 'Customer',
      userAvatar: map['userAvatar']?.toString() ?? '',
      providerId: map['providerId']?.toString() ?? '',
      providerName: map['providerName']?.toString() ?? 'Rentiq Provider',
      providerAvatar: map['providerAvatar']?.toString() ?? '',
      productId: map['productId']?.toString() ?? '',
      productTitle: map['productTitle']?.toString() ?? 'Rental Inquiry',
      bookingId: map['bookingId']?.toString() ?? '',
      lastMessage: map['lastMessage']?.toString() ?? '',
      lastMessageAt: lastAt,
      lastTimeLabel: _formatRelativeTime(lastAt),
      unreadCount: unreadForMe,
      chatType: map['chatType']?.toString() ?? map['type']?.toString() ?? 'rental',
      moderationStatus: map['moderationStatus']?.toString() ?? 'normal',
      isReported: map['isReported'] as bool? ?? false,
    );
  }
}

String _formatMsgTime(DateTime? dt) {
  if (dt == null) return '';
  final local = dt.toLocal();
  final h12 = local.hour == 0
      ? 12
      : (local.hour > 12 ? local.hour - 12 : local.hour);
  final min = local.minute.toString().padLeft(2, '0');
  final ampm = local.hour >= 12 ? 'PM' : 'AM';
  return '$h12:$min $ampm';
}

String _formatRelativeTime(DateTime? dt) {
  if (dt == null) return '';
  final diff = DateTime.now().difference(dt.toLocal());
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays == 1) return 'Yesterday';
  return '${diff.inDays}d';
}
