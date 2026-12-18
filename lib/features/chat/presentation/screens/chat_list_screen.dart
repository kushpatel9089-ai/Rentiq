import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../routes.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/chat_provider.dart';

/// Conversation list screen connecting renters with product providers & support.
class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key});

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentUid = ref.watch(authProvider.select((s) => s.currentUser.id));
    final chatsAsync = ref.watch(chatConversationsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: Responsive.clampWidth(context),
            ),
            child: Column(
              children: [
                AppHeaderBar(
                  title: 'Chat',
                  onBack: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.support);
                    }
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    4,
                    AppSpacing.screenHorizontal,
                    12,
                  ),
                  child: CustomTextField(
                    controller: _searchCtrl,
                    hintText: 'Search conversations...',
                    prefixIcon: Icons.search_rounded,
                    verticalPadding: 12,
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                Expanded(
                  child: chatsAsync.when(
                    data: (conversations) {
                      final q = _query.trim().toLowerCase();
                      final filtered = q.isEmpty
                          ? conversations
                          : conversations.where((c) {
                              final name =
                                  c.displayNameFor(currentUid).toLowerCase();
                              return name.contains(q) ||
                                  c.productTitle.toLowerCase().contains(q) ||
                                  c.lastMessage.toLowerCase().contains(q);
                            }).toList();

                      if (filtered.isEmpty) {
                        return const EmptyStateView(
                          icon: Icons.chat_bubble_outline_rounded,
                          title: 'No conversations found',
                          subtitle:
                              'Messages with rental providers will appear here.',
                        );
                      }

                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenHorizontal,
                          0,
                          AppSpacing.screenHorizontal,
                          16,
                        ),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const Divider(
                          height: 1,
                          color: AppColors.border,
                        ),
                        itemBuilder: (context, index) {
                          final conv = filtered[index];
                          final name = conv.displayNameFor(currentUid);
                          final avatar = conv.displayAvatarFor(currentUid);
                          return InkWell(
                            onTap: () {
                              ref
                                  .read(chatRepositoryProvider)
                                  .markConversationRead(
                                    conversationId: conv.id,
                                    currentUid: currentUid,
                                  );
                              context.push('/chat/${conv.id}');
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Row(
                                children: [
                                  ClipOval(
                                    child: Container(
                                      width: 48,
                                      height: 48,
                                      color: AppColors.surfaceTile,
                                      alignment: Alignment.center,
                                      child: avatar.isNotEmpty
                                          ? HighQualityImage(
                                              source: avatar,
                                              width: 48,
                                              height: 48,
                                              fit: BoxFit.cover,
                                            )
                                          : Text(
                                              name.isNotEmpty
                                                  ? name[0].toUpperCase()
                                                  : 'R',
                                              style: AppTypography.cardTitle()
                                                  .copyWith(
                                                color: AppColors.primaryDark,
                                              ),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      name,
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: AppTypography.cardTitle()
                                                          .copyWith(fontSize: 14.5),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  StatusBadge(
                                                    label: conv.peerRoleLabelFor(currentUid),
                                                    tone: StatusBadgeTone.neutral,
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              conv.lastTimeLabel,
                                              style: AppTypography.caption(
                                                color: AppColors.textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            Flexible(
                                              child: StatusBadge(
                                                label: conv.productTitle,
                                                tone: StatusBadgeTone.mint,
                                              ),
                                            ),
                                            const Spacer(),
                                            if (conv.unreadCount > 0)
                                              Container(
                                                width: 20,
                                                height: 20,
                                                alignment: Alignment.center,
                                                decoration: const BoxDecoration(
                                                  color: AppColors.emerald,
                                                  shape: BoxShape.circle,
                                                ),
                                                child: Text(
                                                  '${conv.unreadCount}',
                                                  style: AppTypography.caption(
                                                    color:
                                                        AppColors.textOnDark,
                                                  ).copyWith(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          conv.lastMessage.isEmpty
                                              ? 'Tap to start chatting'
                                              : conv.lastMessage,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.bodySmall(
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                    loading: () => const ListSkeletonView(
                      itemCount: 5,
                      itemHeight: 72,
                    ),
                    error: (_, _) => ErrorStateView(
                      message: 'Unable to load chats right now.',
                      onRetry: () => ref.invalidate(chatConversationsProvider),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
