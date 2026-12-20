import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/provider_bottom_nav.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/provider_input_field.dart';
import '../../../core/widgets/provider_pills.dart';
import '../../../core/widgets/provider_product_thumb.dart';
import '../../../core/widgets/state_views.dart';
import '../../../routes/app_router.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../../chat/presentation/providers/chat_provider.dart';
import '../models/chat_thread.dart';
import '../providers/messages_provider.dart';

/// 11 Renter Messages: Searchable inbox threads backed by Firestore `chats`.
class RenterMessagesScreen extends ConsumerStatefulWidget {
  const RenterMessagesScreen({super.key});

  @override
  ConsumerState<RenterMessagesScreen> createState() =>
      _RenterMessagesScreenState();
}

class _RenterMessagesScreenState extends ConsumerState<RenterMessagesScreen> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentUid = ref.watch(authProvider.select((s) => s.currentUser.id));
    final chatsAsync = ref.watch(chatConversationsProvider);
    final threads = ref.watch(messagesProvider);
    final query = _searchCtrl.text.trim().toLowerCase();
    final filtered = threads.where((t) {
      if (query.isEmpty) return true;
      return t.renterName.toLowerCase().contains(query) ||
          t.productTag.toLowerCase().contains(query) ||
          t.lastMessage.toLowerCase().contains(query);
    }).toList();

    return RootTabPopScope(
      isRootTab: true,
      child: Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Messages',
              onBack: () =>
                  navigateProviderTab(context, AppRoutes.providerDashboard),
            ),
            Padding(
              padding: AppSpacing.screenPadding.copyWith(top: 10, bottom: 8),
              child: ProviderSearchField(
                hint: 'Search renters or orders...',
                controller: _searchCtrl,
                fillColor: AppColors.surfaceMuted,
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(
              child: chatsAsync.when(
                loading: () => const ListSkeletonView(
                  itemCount: 4,
                  itemHeight: 76,
                ),
                error: (_, _) => ErrorStateView(
                  message: 'Unable to load renter conversations.',
                  onRetry: () => ref.invalidate(chatConversationsProvider),
                ),
                data: (_) {
                  if (filtered.isEmpty) {
                    return EmptyStateView(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: threads.isEmpty
                          ? 'No messages yet'
                          : 'No matching conversations',
                      subtitle:
                          'Messages sent by interested renters will appear here.',
                    );
                  }
                  return ListView.separated(
                    padding: AppSpacing.screenPadding.copyWith(bottom: 20),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const Divider(
                      height: 1,
                      color: AppColors.border,
                    ),
                    itemBuilder: (context, index) {
                      final thread = filtered[index];
                      return _MessageThreadTile(
                        thread: thread,
                        onTap: () {
                          ref
                              .read(chatRepositoryProvider)
                              .markConversationRead(
                                conversationId: thread.id,
                                currentUid: currentUid,
                              );
                          context.push('/chat/${thread.id}');
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: ProviderBottomNav(
        variant: ProviderNavVariant.walletTabs,
        activeIndex: 2,
        onSelectRoute: (route) => navigateProviderTab(context, route),
      ),
      ),
    );
  }
}

class _MessageThreadTile extends StatelessWidget {
  const _MessageThreadTile({
    required this.thread,
    required this.onTap,
  });

  final RenterMessageThread thread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProviderAvatar(
              assetPath: thread.renterAvatar,
              size: 46,
              nameFallback: thread.renterName,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          thread.renterName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.cardTitle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(thread.timeLabel, style: AppTextStyles.caption),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Flexible(
                        child: ProviderStatusPill(
                          label: thread.productTag,
                          backgroundColor: thread.useLavenderTag
                              ? AppColors.lavenderSoft
                              : AppColors.mintSoft,
                          textColor: thread.useLavenderTag
                              ? AppColors.lavenderDeep
                              : AppColors.mintDeep,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (thread.unreadCount > 0)
                        Container(
                          width: 20,
                          height: 20,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: AppColors.emerald,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${thread.unreadCount}',
                            style: AppTextStyles.caption.copyWith(
                              color: AppColors.surface,
                              fontVariations: const [FontVariation('wght', 700)],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    thread.lastMessage.isEmpty
                        ? 'Tap to open chat'
                        : thread.lastMessage,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.subtitle,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
