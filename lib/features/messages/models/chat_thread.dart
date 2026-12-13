/// Individual chat message inside a renter conversation.
class ChatMessage {
  const ChatMessage({
    required this.text,
    required this.isFromProvider,
    required this.timeLabel,
  });

  final String text;
  final bool isFromProvider;
  final String timeLabel;
}

/// Conversation thread row on Renter Messages (Screen 11).
class RenterMessageThread {
  const RenterMessageThread({
    required this.id,
    required this.renterName,
    required this.renterAvatar,
    required this.productTag,
    required this.useLavenderTag,
    required this.lastMessage,
    required this.timeLabel,
    required this.unreadCount,
    required this.messages,
  });

  final String id;
  final String renterName;
  final String renterAvatar;
  final String productTag;
  final bool useLavenderTag;
  final String lastMessage;
  final String timeLabel;
  final int unreadCount;
  final List<ChatMessage> messages;

  RenterMessageThread copyWith({
    String? lastMessage,
    String? timeLabel,
    int? unreadCount,
    List<ChatMessage>? messages,
  }) {
    return RenterMessageThread(
      id: id,
      renterName: renterName,
      renterAvatar: renterAvatar,
      productTag: productTag,
      useLavenderTag: useLavenderTag,
      lastMessage: lastMessage ?? this.lastMessage,
      timeLabel: timeLabel ?? this.timeLabel,
      unreadCount: unreadCount ?? this.unreadCount,
      messages: messages ?? this.messages,
    );
  }
}
