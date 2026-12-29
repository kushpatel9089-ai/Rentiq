import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/services/admin_api_client.dart';
import '../../core/services/admin_live_data.dart';
import '../../core/theme/admin_theme.dart';
import '../../core/widgets/admin_widgets.dart';

class ContentScreen extends ConsumerWidget {
  const ContentScreen({super.key});

  Future<void> _uploadBannerImage(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> banner,
  ) async {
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
      if (context.mounted) showAdminSnack(context, 'Banner picture updated.');
    } catch (e) {
      if (context.mounted) showAdminSnack(context, e.toString(), error: true);
    }
  }

  Future<void> _sendBroadcastDialog(BuildContext context, WidgetRef ref) async {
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
      if (context.mounted) showAdminSnack(context, 'Message sent to renters.');
    } catch (e) {
      if (context.mounted) showAdminSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final banners = ref.watch(liveBannersProvider).value ?? const [];
    final categories = ref.watch(liveCategoriesProvider).value ?? const [];
    final impactDoc = ref.watch(liveImpactDocProvider).value ?? const {};
    final impact = ((impactDoc['items'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            ElevatedButton.icon(
              onPressed: () => _sendBroadcastDialog(context, ref),
              icon: const Icon(Icons.campaign_rounded),
              label: const Text('Send a message'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text('Home banners (${banners.length})', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (banners.isEmpty)
          const AdminEmptyCard(message: 'No home banners added yet.')
        else
          ...banners.map(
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
                  onPressed: () => _uploadBannerImage(context, ref, b),
                  child: const Text('Change photo'),
                ),
              ),
            ),
          ),
        const SizedBox(height: 20),
        Text('Categories (${categories.length})', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (categories.isEmpty)
          const AdminEmptyCard(message: 'No categories added yet.')
        else
          ...categories.map(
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
                  } catch (e) {
                    if (context.mounted) showAdminSnack(context, e.toString(), error: true);
                  }
                },
              ),
            ),
          ),
        const SizedBox(height: 20),
        Text('Our Impact (${impact.length} slots)', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (impact.isEmpty)
          const AdminEmptyCard(message: 'Add real Our Impact numbers from the web admin Settings page.')
        else
          ...impact.map(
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
    );
  }
}
