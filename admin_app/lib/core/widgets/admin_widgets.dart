import 'package:material_ui/material_ui.dart';

import '../i18n/admin_strings.dart';
import '../theme/admin_theme.dart';

/// Animated Rentiq logo loader (zero generic spinners where brand loading fits).
class RentiqAdminLoader extends StatefulWidget {
  const RentiqAdminLoader({super.key, this.label});

  final String? label;

  @override
  State<RentiqAdminLoader> createState() => _RentiqAdminLoaderState();
}

class _RentiqAdminLoaderState extends State<RentiqAdminLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _ctrl,
            builder: (_, child) {
              final s = 0.92 + (_ctrl.value * 0.14);
              return Transform.scale(scale: s, child: child);
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.asset(
                'assets/images/rentiq_logo.png',
                width: 60,
                height: 60,
                fit: BoxFit.cover,
              ),
            ),
          ),
          if (widget.label != null) ...[
            const SizedBox(height: 12),
            Text(
              widget.label!,
              style: const TextStyle(
                fontSize: 15,
                color: AdminColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Colored status label with plain wording AND a matching icon (never color alone).
class PlainStatusChip extends StatelessWidget {
  const PlainStatusChip({
    super.key,
    required this.rawStatus,
    required this.strings,
  });

  final String rawStatus;
  final AdminStrings strings;

  @override
  Widget build(BuildContext context) {
    final key = rawStatus.trim().toLowerCase();
    final label = strings.t('status.$key', rawStatus.replaceAll('_', ' '));
    Color bg = AdminColors.neutralBg;
    Color fg = AdminColors.neutral;
    IconData icon = Icons.circle_outlined;

    if ({'verified', 'approved', 'live', 'active', 'resolved', 'completed'}
        .contains(key)) {
      bg = AdminColors.successBg;
      fg = AdminColors.success;
      icon = Icons.check_circle_rounded;
    } else if ({'pending', 'pending_review', 'open', 'investigating', 'in_progress'}
        .contains(key)) {
      bg = AdminColors.warningBg;
      fg = AdminColors.warning;
      icon = Icons.schedule_rounded;
    } else if ({'rejected', 'blocked', 'suspended', 'banned', 'cancelled'}
        .contains(key)) {
      bg = AdminColors.dangerBg;
      fg = AdminColors.danger;
      icon = Icons.error_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AdminEmptyCard extends StatelessWidget {
  const AdminEmptyCard({
    super.key,
    required this.message,
    this.icon = Icons.check_circle_outline_rounded,
  });

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: AdminColors.success),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AdminColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AdminErrorCard extends StatelessWidget {
  const AdminErrorCard({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off_rounded, size: 40, color: AdminColors.danger),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15.5, color: AdminColors.textPrimary),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

void showAdminSnack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 15)),
        backgroundColor: error ? AdminColors.danger : AdminColors.navyTop,
        behavior: SnackBarBehavior.floating,
      ),
    );
}
