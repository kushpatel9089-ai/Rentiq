enum ProviderNotificationType {
  bookingRequest,
  paymentReceived,
  reviewReceived,
  productApproved,
  withdrawalUpdate,
}

/// Provider-side notification item backed by Firestore `notifications`.
class ProviderNotification {
  const ProviderNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.timeLabel,
    required this.isToday,
    required this.type,
    required this.isRead,
    required this.targetRoute,
  });

  final String id;
  final String title;
  final String message;
  final String timeLabel;
  final bool isToday;
  final ProviderNotificationType type;
  final bool isRead;
  final String targetRoute;

  factory ProviderNotification.fromFirestore(
    String id,
    Map<String, dynamic> map,
  ) {
    final cat = map['category']?.toString() ?? 'bookingRequest';
    final parsedType = switch (cat) {
      'payment' || 'paymentReceived' => ProviderNotificationType.paymentReceived,
      'review' || 'reviewReceived' => ProviderNotificationType.reviewReceived,
      'product' || 'productApproved' =>
        ProviderNotificationType.productApproved,
      'withdrawalUpdate' => ProviderNotificationType.withdrawalUpdate,
      _ => ProviderNotificationType.bookingRequest,
    };

    final created = DateTime.tryParse(map['createdAt']?.toString() ?? '');
    final now = DateTime.now();
    final local = created?.toLocal();
    final isToday = local != null &&
        local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;

    return ProviderNotification(
      id: id,
      title: map['title']?.toString() ?? '',
      message: map['body']?.toString() ?? map['message']?.toString() ?? '',
      timeLabel: _relativeTime(local),
      isToday: isToday,
      type: parsedType,
      isRead: map['read'] as bool? ?? false,
      targetRoute: map['targetRoute']?.toString() ?? '/dashboard',
    );
  }

  ProviderNotification copyWith({bool? isRead}) {
    return ProviderNotification(
      id: id,
      title: title,
      message: message,
      timeLabel: timeLabel,
      isToday: isToday,
      type: type,
      isRead: isRead ?? this.isRead,
      targetRoute: targetRoute,
    );
  }
}

String _relativeTime(DateTime? dt) {
  if (dt == null) return 'Recent';
  final diff = DateTime.now().difference(dt);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays == 1) return 'Yesterday';
  return '${diff.inDays}d ago';
}
