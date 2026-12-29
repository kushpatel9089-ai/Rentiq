import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Security helper for Rentiq Admin:
/// - Requests Android `FLAG_SECURE` via MethodChannel on sensitive screens
/// - Tracks inactivity timeout (default 15 minutes)
/// - Provides explicit dangerous-action confirmation dialog
abstract final class AdminSecurity {
  static const _channel = MethodChannel('com.rentiq.admin/security');
  static const Duration defaultIdleTimeout = Duration(minutes: 15);

  static Future<void> setScreenSecure(bool secure) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('setSecure', {'secure': secure});
    } catch (_) {
      // Safe fallback when platform handler is unavailable (e.g., widget tests).
    }
  }

  /// Shows a clear, plain-language confirmation dialog for risky actions.
  /// Returns `true` only when the admin confirms (and enters a reason if required).
  static Future<({bool confirmed, String reason})> confirmAction(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    bool dangerous = false,
    bool requireReason = false,
    String reasonHint = 'Write a short, helpful reason...',
  }) async {
    final result = await showDialog<({bool confirmed, String reason})>(
      context: context,
      builder: (_) => _ConfirmActionDialog(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        dangerous: dangerous,
        requireReason: requireReason,
        reasonHint: reasonHint,
      ),
    );
    return result ?? (confirmed: false, reason: '');
  }
}

class _ConfirmActionDialog extends StatefulWidget {
  const _ConfirmActionDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.dangerous,
    required this.requireReason,
    required this.reasonHint,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final bool dangerous;
  final bool requireReason;
  final String reasonHint;

  @override
  State<_ConfirmActionDialog> createState() => _ConfirmActionDialogState();
}

class _ConfirmActionDialogState extends State<_ConfirmActionDialog> {
  late final TextEditingController _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.message, style: const TextStyle(fontSize: 15.5, height: 1.4)),
          if (widget.requireReason) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _ctrl,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: 'Reason (shown to user)',
                hintText: widget.reasonHint,
                errorText: _error,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop((confirmed: false, reason: '')),
          child: const Text('Keep as is'),
        ),
        ElevatedButton(
          style: widget.dangerous
              ? ElevatedButton.styleFrom(backgroundColor: const Color(0xFFC82D2B))
              : null,
          onPressed: () {
            if (widget.requireReason && _ctrl.text.trim().isEmpty) {
              setState(() => _error = 'Please write a short reason first.');
              return;
            }
            Navigator.of(context).pop((confirmed: true, reason: _ctrl.text.trim()));
          },
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

/// Pure helper returning true if an auth role/claim is allowed into Rentiq Admin.
bool isAllowedAdminClaims(Map<String, dynamic>? claims) {
  if (claims == null) return false;
  if (claims['admin'] == true) return true;
  const allowed = {
    'admin',
    'super_admin',
    'kyc_officer',
    'finance_ops',
    'support_lead',
  };
  final role = claims['role']?.toString().trim().toLowerCase() ?? '';
  return allowed.contains(role);
}
