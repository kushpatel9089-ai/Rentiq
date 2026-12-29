import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AdminStrings {
  AdminStrings(this._map);

  final Map<String, dynamic> _map;

  static AdminStrings empty() => AdminStrings(const {});

  String t(String path, [String fallback = '']) {
    final parts = path.split('.');
    dynamic cur = _map;
    for (final p in parts) {
      if (cur is Map && cur.containsKey(p)) {
        cur = cur[p];
      } else {
        return fallback.isNotEmpty ? fallback : path;
      }
    }
    return cur is String ? cur : (fallback.isNotEmpty ? fallback : path);
  }

  static String formatRupees(num? value) {
    final n = (value ?? 0).round();
    return NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 0,
    ).format(n);
  }

  static String formatPlainDate(dynamic raw) {
    if (raw == null) return '—';
    DateTime? dt;
    if (raw is DateTime) {
      dt = raw.toLocal();
    } else if (raw is String && raw.trim().isNotEmpty) {
      dt = DateTime.tryParse(raw.trim())?.toLocal();
    }
    if (dt == null) return '—';
    return DateFormat('d MMM yyyy, h:mm a').format(dt);
  }

  static String maskNumber(String? raw, {int visible = 4}) {
    final s = (raw ?? '').replaceAll(RegExp(r'\s+'), '');
    if (s.isEmpty) return 'Not added';
    if (s.length <= visible) return '••••$s';
    return '•••• ${s.substring(s.length - visible)}';
  }
}

class AdminLangNotifier extends Notifier<String> {
  static const _prefKey = 'rentiq_admin_lang';

  @override
  String build() {
    _restore();
    return 'en';
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'hi' || saved == 'en') state = saved!;
    } catch (_) {}
  }

  Future<void> setLang(String lang) async {
    final chosen = lang == 'hi' ? 'hi' : 'en';
    state = chosen;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, chosen);
    } catch (_) {}
  }
}

final adminLangProvider = NotifierProvider<AdminLangNotifier, String>(
  AdminLangNotifier.new,
);

final adminStringsProvider = FutureProvider<AdminStrings>((ref) async {
  final lang = ref.watch(adminLangProvider);
  final raw = await rootBundle.loadString('assets/i18n/strings_$lang.json');
  final decoded = jsonDecode(raw) as Map<String, dynamic>;
  return AdminStrings(decoded);
});
