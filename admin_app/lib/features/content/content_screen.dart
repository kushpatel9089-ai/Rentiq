import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/services/admin_api_client.dart';
import '../../core/theme/admin_theme.dart';
import '../../core/widgets/admin_widgets.dart';

class ContentScreen extends ConsumerStatefulWidget {
  const ContentScreen({super.key});

  @override
  ConsumerState<ContentScreen> createState() => _ContentScreenState();
}

class _ContentScreenState extends ConsumerState<ContentScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _banners = const [];
  List<Map<String, dynamic>> _categories = const [];
  List<Map<String, dynamic>> _impact = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _items(Map<String, dynamic> m) =>
      ((m['items'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(adminApiProvider);
      final res = await Future.wait([
        api.get('/admin/banners').catchError((_) => <String, dynamic>{'items': []}),
        api.get('/categories?limit=50').catchError((_) => <String, dynamic>{'items': []}),
        api.get('/settings/impact').catchError((_) => <String, dynamic>{'items': []}),
      ]);
      if (!mounted) return;
      setState(() {
        _banners = _items(res[0]);
        _categories = _items(res[1]);
        _impact = _items(res[2]);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _uploadBannerImage(Map<String, dynamic> banner) async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (file == null) return;
    try {
      final bytes = await file.readAsBytes();
      final api = ref.read(adminApiProvider);
      final url = await api.uploadImage(
        folder: 'banners',
        bytes: bytes,
        filename: file.name,
      );
      final id = (banner['id'] ?? '').toString();
      await api.send('PATCH', '/admin/banners/$id', body: {'imageUrl': url});
      if (mounted) showAdminSnack(context, 'Banner picture updated.');
      _load();
    } catch (e) {
      if (mounted) showAdminSnack(context, e.toString(), error: true);
    }
  }

  Future<void> _sendBroadcastDialog() async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send a message to users'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Short headline'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: bodyCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Message'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send message')),
        ],
      ),
    );
    final title = titleCtrl.text.trim();
    final body = bodyCtrl.text.trim();
    titleCtrl.dispose();
    bodyCtrl.dispose();
    if (ok != true || title.isEmpty || body.isEmpty) return;
    try {
      await ref.read(adminApiProvider).send('POST', '/notifications/broadcast', body: {
        'audience': 'all_users',
        'title': title,
        'body': body,
        'sendPush': true,
      });
      if (mounted) showAdminSnack(context, 'Message sent to renters.');
    } catch (e) {
      if (mounted) showAdminSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const RentiqAdminLoader(label: 'Loading content...');
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: AdminErrorCard(message: _error!, onRetry: _load),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                onPressed: _sendBroadcastDialog,
                icon: const Icon(Icons.campaign_rounded),
                label: const Text('Send a message'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Home banners (${_banners.length})', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          if (_banners.isEmpty)
            const AdminEmptyCard(message: 'No home banners added yet.')
          else
            ..._banners.map(
              (b) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(12),
                  leading: (b['imageUrl'] ?? '').toString().startsWith('http')
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(b['imageUrl'].toString(), width: 64, height: 42, fit: BoxFit.cover),
                        )
                      : const Icon(Icons.image_outlined, size: 36),
                  title: Text((b['title'] ?? 'Banner').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                  trailing: OutlinedButton(
                    onPressed: () => _uploadBannerImage(b),
                    child: const Text('Change photo'),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 20),
          Text('Categories (${_categories.length})', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          if (_categories.isEmpty)
            const AdminEmptyCard(message: 'No categories added yet.')
          else
            ..._categories.map(
              (c) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: SwitchListTile(
                  title: Text((c['name'] ?? 'Category').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(c['active'] == false ? 'Hidden from app' : 'Showing in app'),
                  value: c['active'] != false,
                  onChanged: (val) async {
                    final id = (c['id'] ?? '').toString();
                    try {
                      await ref.read(adminApiProvider).send('PATCH', '/categories/$id', body: {'active': val});
                      _load();
                    } catch (e) {
                      if (mounted && context.mounted) {
                        showAdminSnack(this.context, e.toString(), error: true);
                      }
                    }
                  },
                ),
              ),
            ),
          const SizedBox(height: 20),
          Text('Our Impact (${_impact.length} slots)', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          ..._impact.map(
            (m) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text((m['title'] ?? m['key'] ?? 'Impact').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  (m['value'] ?? '').toString().isEmpty
                      ? 'Not filled in yet (hidden on Home)'
                      : '${m['value']} ${m['unit'] ?? ''} — ${m['caption'] ?? ''}',
                ),
                trailing: Icon(
                  m['enabled'] == true ? Icons.visibility_rounded : Icons.visibility_off_outlined,
                  color: m['enabled'] == true ? AdminColors.success : AdminColors.textMuted,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
