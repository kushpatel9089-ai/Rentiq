import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/services/admin_api_client.dart';
import '../../core/services/admin_security.dart';
import '../../core/theme/admin_theme.dart';
import '../../core/widgets/admin_widgets.dart';
import '../auth/admin_auth_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _loading = true;
  bool _maintenance = false;
  bool _demoReviews = false;
  final _latestVersionCtrl = TextEditingController();
  final _helplineCtrl = TextEditingController();
  final _minWdlCtrl = TextEditingController();
  final _maintMsgCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _latestVersionCtrl.dispose();
    _helplineCtrl.dispose();
    _minWdlCtrl.dispose();
    _maintMsgCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final api = ref.read(adminApiProvider);
      final res = await api.get('/settings');
      final flags = await api.get('/settings/public-flags').catchError((_) => <String, dynamic>{});
      final cfg = ((res['settings'] as Map?)?['appConfig'] as Map?) ?? const {};
      final controls = ((res['settings'] as Map?)?['platformControls'] as Map?) ?? const {};
      if (!mounted) return;
      setState(() {
        _maintenance = controls['emergencyMaintenance'] == true;
        _demoReviews = flags['showDemoReviews'] == true;
        _latestVersionCtrl.text = (cfg['latest_version'] ?? cfg['appVersion'] ?? '').toString();
        _helplineCtrl.text = (cfg['helplinePhone'] ?? '').toString();
        _minWdlCtrl.text = (cfg['minWithdrawalAmount'] ?? 500).toString();
        _maintMsgCtrl.text = (controls['maintenanceMessage'] ?? '').toString();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showAdminSnack(context, e.toString(), error: true);
    }
  }

  Future<void> _saveGeneral() async {
    try {
      await ref.read(adminApiProvider).send('PATCH', '/admin/app-config', body: {
        'latest_version': _latestVersionCtrl.text.trim(),
        'helplinePhone': _helplineCtrl.text.trim(),
        'minWithdrawalAmount': int.tryParse(_minWdlCtrl.text.trim()) ?? 500,
      });
      if (mounted) showAdminSnack(context, 'Settings saved.');
    } catch (e) {
      if (mounted) showAdminSnack(context, e.toString(), error: true);
    }
  }

  Future<void> _toggleMaintenance(bool next) async {
    final ok = await AdminSecurity.confirmAction(
      context,
      title: next ? 'Pause the app for maintenance?' : 'Bring the app back online?',
      message: next
          ? 'Renters and providers will see a friendly pause message until you turn this off.'
          : 'Everyone will be able to open and book in Rentiq again.',
      confirmLabel: next ? 'Pause app' : 'Turn back on',
      dangerous: next,
    );
    if (!ok.confirmed) return;
    try {
      await ref.read(adminApiProvider).send('PATCH', '/settings/controls', body: {
        'emergencyMaintenance': next,
        'maintenanceMessage': _maintMsgCtrl.text.trim(),
      });
      setState(() => _maintenance = next);
      if (mounted) showAdminSnack(context, next ? 'App paused for maintenance.' : 'App is back online.');
    } catch (e) {
      if (mounted) showAdminSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const RentiqAdminLoader(label: 'Loading settings...');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('App updates & support', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                TextField(
                  controller: _latestVersionCtrl,
                  decoration: const InputDecoration(labelText: 'Latest Android app version'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _helplineCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Support phone (10 digits)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _minWdlCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Smallest money request (₹)'),
                ),
                const SizedBox(height: 14),
                ElevatedButton(onPressed: _saveGeneral, child: const Text('Save changes')),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: SwitchListTile(
            title: const Text('Show sample reviews on Home', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Only used when no real reviews exist yet'),
            value: _demoReviews,
            onChanged: (v) async {
              try {
                await ref.read(adminApiProvider).send('PUT', '/settings/public-flags', body: {
                  'showDemoReviews': v,
                });
                setState(() => _demoReviews = v);
                if (mounted && this.context.mounted) {
                  showAdminSnack(this.context, v ? 'Sample reviews turned on.' : 'Sample reviews turned off.');
                }
              } catch (e) {
                if (mounted && this.context.mounted) {
                  showAdminSnack(this.context, e.toString(), error: true);
                }
              }
            },
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: ListTile(
            leading: const Icon(Icons.history_rounded, color: AdminColors.primary),
            title: const Text('Activity history', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('See who approved, changed, viewed, or blocked anything'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.go('/activity'),
          ),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AdminColors.warningBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFF5B400)),
          ),
          child: const Text(
            'Advanced settings — these affect everyone using Rentiq. Change only when needed.',
            style: TextStyle(color: AdminColors.warning, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pause the app for maintenance', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Shows a pause message to all renters and providers'),
                  value: _maintenance,
                  onChanged: _toggleMaintenance,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _maintMsgCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Pause message shown in app'),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: AdminColors.danger),
                  onPressed: () => ref.read(adminAuthProvider.notifier).signOut(),
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Sign out of Rentiq Admin'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
