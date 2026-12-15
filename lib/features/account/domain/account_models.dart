import 'dart:typed_data';

enum NotificationCategory { booking, delivery, refund, offer }

enum KycVerificationStatus { notSubmitted, pending, verified, rejected }

enum SavedPaymentKind { upi, card, netBanking }

class SavedPaymentMethod {
  const SavedPaymentMethod({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.kind,
    this.isPrimary = false,
  });

  final String id;
  final String title;
  final String subtitle;
  final SavedPaymentKind kind;
  final bool isPrimary;

  factory SavedPaymentMethod.fromMap(String id, Map<String, dynamic> map) {
    final kindRaw = map['kind']?.toString() ?? 'upi';
    final kind = switch (kindRaw) {
      'card' => SavedPaymentKind.card,
      'netBanking' => SavedPaymentKind.netBanking,
      _ => SavedPaymentKind.upi,
    };
    return SavedPaymentMethod(
      id: id,
      title: map['title']?.toString() ?? '',
      subtitle: map['subtitle']?.toString() ?? '',
      kind: kind,
      isPrimary: map['isPrimary'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'subtitle': subtitle,
        'kind': kind.name,
        'isPrimary': isPrimary,
      };

  SavedPaymentMethod copyWith({bool? isPrimary}) {
    return SavedPaymentMethod(
      id: id,
      title: title,
      subtitle: subtitle,
      kind: kind,
      isPrimary: isPrimary ?? this.isPrimary,
    );
  }
}

class NotificationPreferences {
  const NotificationPreferences({
    this.returnReminders = true,
    this.deliveryUpdates = true,
    this.promotionalAlerts = false,
    this.smsUpdates = true,
  });

  final bool returnReminders;
  final bool deliveryUpdates;
  final bool promotionalAlerts;
  final bool smsUpdates;

  factory NotificationPreferences.fromMap(Map<String, dynamic> map) {
    return NotificationPreferences(
      returnReminders: map['returnReminders'] as bool? ?? true,
      deliveryUpdates: map['deliveryUpdates'] as bool? ?? true,
      promotionalAlerts: map['promotionalAlerts'] as bool? ?? false,
      smsUpdates: map['smsUpdates'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toMap() => {
        'returnReminders': returnReminders,
        'deliveryUpdates': deliveryUpdates,
        'promotionalAlerts': promotionalAlerts,
        'smsUpdates': smsUpdates,
      };

  NotificationPreferences copyWith({
    bool? returnReminders,
    bool? deliveryUpdates,
    bool? promotionalAlerts,
    bool? smsUpdates,
  }) {
    return NotificationPreferences(
      returnReminders: returnReminders ?? this.returnReminders,
      deliveryUpdates: deliveryUpdates ?? this.deliveryUpdates,
      promotionalAlerts: promotionalAlerts ?? this.promotionalAlerts,
      smsUpdates: smsUpdates ?? this.smsUpdates,
    );
  }
}

/// Supported UI language options stored locally and in Firestore `users/{uid}.preferredLanguage`.
enum AppLanguageOption {
  english('English'),
  hindi('Hindi'),
  gujarati('Gujarati');

  const AppLanguageOption(this.label);
  final String label;

  static AppLanguageOption fromName(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return switch (normalized) {
      'hindi' => AppLanguageOption.hindi,
      'gujarati' => AppLanguageOption.gujarati,
      _ => AppLanguageOption.english,
    };
  }
}

/// KYC state retaining ONLY the last 4 digits of Aadhaar locally or from Firestore.
/// Production KYC verification should be routed through a licensed KYC provider.
class KycState {
  const KycState({
    this.aadhaarLast4 = '',
    this.aadhaarFrontBytes,
    this.selfieBytes,
    this.status = KycVerificationStatus.notSubmitted,
    this.rejectionReason = '',
    this.isSubmitting = false,
  });

  final String aadhaarLast4;
  final Uint8List? aadhaarFrontBytes;
  final Uint8List? selfieBytes;
  final KycVerificationStatus status;
  final String rejectionReason;
  final bool isSubmitting;

  String get maskedAadhaar {
    final digits = aadhaarLast4.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 4) return '';
    return 'XXXX XXXX ${digits.substring(digits.length - 4)}';
  }

  String get statusLabel {
    switch (status) {
      case KycVerificationStatus.notSubmitted:
        return 'Not submitted';
      case KycVerificationStatus.pending:
        return 'Pending';
      case KycVerificationStatus.verified:
        return 'Verified';
      case KycVerificationStatus.rejected:
        return 'Rejected';
    }
  }

  static KycVerificationStatus parseStatus(String? raw) {
    switch (raw) {
      case 'verified':
        return KycVerificationStatus.verified;
      case 'pending':
        return KycVerificationStatus.pending;
      case 'rejected':
        return KycVerificationStatus.rejected;
      default:
        return KycVerificationStatus.notSubmitted;
    }
  }

  KycState copyWith({
    String? aadhaarLast4,
    Uint8List? aadhaarFrontBytes,
    Uint8List? selfieBytes,
    KycVerificationStatus? status,
    String? rejectionReason,
    bool? isSubmitting,
  }) {
    return KycState(
      aadhaarLast4: aadhaarLast4 ?? this.aadhaarLast4,
      aadhaarFrontBytes: aadhaarFrontBytes ?? this.aadhaarFrontBytes,
      selfieBytes: selfieBytes ?? this.selfieBytes,
      status: status ?? this.status,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      isSubmitting: isSubmitting ?? this.isSubmitting,
    );
  }
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.timeLabel,
    required this.isToday,
    required this.category,
    this.isRead = false,
    this.targetRoute,
  });

  final String id;
  final String title;
  final String subtitle;
  final String timeLabel;
  final bool isToday;
  final NotificationCategory category;
  final bool isRead;
  final String? targetRoute;

  factory AppNotification.fromFirestore(String id, Map<String, dynamic> map) {
    final created = DateTime.tryParse(map['createdAt']?.toString() ?? '');
    final now = DateTime.now();
    final isToday = created != null &&
        created.year == now.year &&
        created.month == now.month &&
        created.day == now.day;

    final catRaw = map['category']?.toString() ?? 'booking';
    final cat = switch (catRaw) {
      'delivery' => NotificationCategory.delivery,
      'refund' => NotificationCategory.refund,
      'offer' => NotificationCategory.offer,
      _ => NotificationCategory.booking,
    };

    return AppNotification(
      id: id,
      title: map['title']?.toString() ?? 'Notification',
      subtitle: map['body']?.toString() ?? '',
      timeLabel: _timeLabel(created),
      isToday: isToday,
      category: cat,
      isRead: map['read'] as bool? ?? false,
      targetRoute: map['targetRoute']?.toString(),
    );
  }

  static String _timeLabel(DateTime? dt) {
    if (dt == null) return 'Recent';
    final diff = DateTime.now().toUtc().difference(dt.toUtc());
    if (diff.inMinutes < 2) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    return '${diff.inDays}d ago';
  }

  AppNotification copyWith({bool? isRead}) {
    return AppNotification(
      id: id,
      title: title,
      subtitle: subtitle,
      timeLabel: timeLabel,
      isToday: isToday,
      category: category,
      isRead: isRead ?? this.isRead,
      targetRoute: targetRoute,
    );
  }
}

class FaqItem {
  const FaqItem({
    required this.id,
    required this.question,
    required this.answer,
    this.sortOrder = 0,
  });

  final String id;
  final String question;
  final String answer;
  final int sortOrder;

  factory FaqItem.fromFirestore(String id, Map<String, dynamic> map) {
    return FaqItem(
      id: id,
      question: map['question']?.toString() ?? '',
      answer: map['answer']?.toString() ?? '',
      sortOrder: (map['sortOrder'] as num?)?.toInt() ?? 0,
    );
  }
}
