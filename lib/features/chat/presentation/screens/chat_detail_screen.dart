import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../routes.dart';
import '../../../auth/domain/auth_state.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/chat_models.dart';
import '../providers/chat_provider.dart';

/// Realtime conversation detail screen with Firestore messages stream & moderation reporting.
class ChatDetailScreen extends ConsumerStatefulWidget {
  const ChatDetailScreen({
    super.key,
    required this.conversationId,
  });

  final String conversationId;

  @override
  ConsumerState<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends ConsumerState<ChatDetailScreen> {
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final FocusNode _msgFocus = FocusNode();
  bool _sending = false;
  int _lastMsgCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final uid = ref.read(authProvider).currentUser.id;
      ref.read(chatRepositoryProvider).markConversationRead(
            conversationId: widget.conversationId,
            currentUid: uid,
          );
    });
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    _msgFocus.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage(SupportConversation? conv) async {
    final text = _msgCtrl.text.trim();
    if (_sending || text.isEmpty) return;
    final uid = ref.read(authProvider).currentUser.id;
    if (uid.isEmpty) return;

    setState(() => _sending = true);
    _msgCtrl.clear();
    try {
      await ref.read(chatRepositoryProvider).sendMessage(
            conversationId: widget.conversationId,
            currentUid: uid,
            participants: conv?.participants ?? const [],
            text: text,
          );
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      _msgCtrl.text = text;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to send message: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _showReportDialog() async {
    final reasonCtrl = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Report Conversation', style: AppTypography.sectionTitle()),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'Briefly describe the issue...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: Text(
              'Cancel',
              style: AppTypography.bodySmall(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(true),
            child: Text(
              'Report',
              style: AppTypography.bodySmall(color: AppColors.danger)
                  .copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (submitted != true || reason.isEmpty) return;

    try {
      await ref.read(chatRepositoryProvider).reportChat(
            conversationId: widget.conversationId,
            reason: reason,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Conversation reported to moderation team.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to report conversation: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUid = ref.watch(authProvider.select((s) => s.currentUser.id));
    final chatsAsync = ref.watch(chatConversationsProvider);
    final messagesAsync =
        ref.watch(chatMessagesProvider(widget.conversationId));

    final listConv = chatsAsync.value
        ?.where((c) => c.id == widget.conversationId)
        .firstOrNull;
    final singleConvAsync = listConv == null
        ? ref.watch(chatConversationByIdProvider(widget.conversationId))
        : null;
    final conv = listConv ?? singleConvAsync?.value;
    final isHeaderLoading = conv == null &&
        (chatsAsync.isLoading || (singleConvAsync?.isLoading ?? false));
    final peerName = conv?.displayNameFor(currentUid) ??
        (isHeaderLoading ? 'Loading...' : 'Rentiq Support');
    final peerAvatar = conv?.displayAvatarFor(currentUid) ?? '';
    final roleLabel = conv?.displayRoleLabelFor(currentUid) ?? 'Support';
    final productLabel = conv?.productTitle ?? 'Rental Inquiry';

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
                Container(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    10,
                    AppSpacing.screenHorizontal,
                    10,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border(
                      bottom: BorderSide(color: AppColors.borderLight),
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: IconButton(
                          onPressed: () {
                            final isProvider =
                                ref.read(authProvider).currentUser.role ==
                                    UserRole.provider;
                            popOrGo(
                              context,
                              isProvider
                                  ? AppRoutes.providerMessages
                                  : AppRoutes.chats,
                            );
                          },
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 18,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      ClipOval(
                        child: Container(
                          width: 38,
                          height: 38,
                          color: AppColors.surfaceTile,
                          alignment: Alignment.center,
                          child: peerAvatar.isNotEmpty
                              ? HighQualityImage(
                                  source: peerAvatar,
                                  width: 38,
                                  height: 38,
                                  fit: BoxFit.cover,
                                )
                              : Text(
                                  peerName.isNotEmpty
                                      ? peerName[0].toUpperCase()
                                      : 'R',
                                  style: AppTypography.cardTitle().copyWith(
                                    color: AppColors.primaryDark,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              peerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.cardTitle()
                                  .copyWith(fontSize: 14.5),
                            ),
                            const SizedBox(height: 2),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                StatusBadge(
                                  label: roleLabel,
                                  tone: StatusBadgeTone.lavender,
                                ),
                                StatusBadge(
                                  label: productLabel,
                                  tone: StatusBadgeTone.mint,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Report conversation',
                        onPressed: _showReportDialog,
                        icon: Icon(
                          conv?.isReported == true
                              ? Icons.flag_rounded
                              : Icons.outlined_flag_rounded,
                          size: 20,
                          color: conv?.isReported == true
                              ? AppColors.danger
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: messagesAsync.when(
                    data: (messages) {
                      if (messages.length != _lastMsgCount) {
                        _lastMsgCount = messages.length;
                        _scrollToBottom();
                        if (messages.isNotEmpty &&
                            !messages.last.isSentByUser &&
                            !messages.last.readBy.contains(currentUid)) {
                          Future.microtask(() {
                            ref
                                .read(chatRepositoryProvider)
                                .markConversationRead(
                                  conversationId: widget.conversationId,
                                  currentUid: currentUid,
                                );
                          });
                        }
                      }

                      if (messages.isEmpty) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.mark_chat_unread_outlined,
                                  size: 38,
                                  color: AppColors.textMuted,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Start chatting with $peerName',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.cardTitle(),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Ask about pickup slots, accessories, or condition.',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.bodySmall(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      return ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenHorizontal,
                          14,
                          AppSpacing.screenHorizontal,
                          12,
                        ),
                        itemCount: messages.length,
                        itemBuilder: (context, index) => _ChatBubble(
                          message: messages[index],
                        ),
                      );
                    },
                    loading: () => const ListSkeletonView(
                      itemCount: 5,
                      itemHeight: 54,
                    ),
                    error: (_, _) => ErrorStateView(
                      message: 'Unable to load chat messages.',
                      onRetry: () => ref.invalidate(
                        chatMessagesProvider(widget.conversationId),
                      ),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    10,
                    AppSpacing.screenHorizontal,
                    12,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border(
                      top: BorderSide(color: AppColors.borderLight),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _msgCtrl,
                          focusNode: _msgFocus,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _sendMessage(conv),
                          minLines: 1,
                          maxLines: 3,
                          style: AppTypography.body(),
                          decoration: InputDecoration(
                            hintText: 'Type a message...',
                            hintStyle: AppTypography.body(
                              color: AppColors.textMuted,
                            ),
                            filled: true,
                            fillColor: AppColors.surfaceSubtle,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: const BorderSide(
                                color: AppColors.border,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: const BorderSide(
                                color: AppColors.border,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: const BorderSide(
                                color: AppColors.primaryDark,
                                width: 1.3,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: Material(
                          color: AppColors.primaryDark,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: _sending ? null : () => _sendMessage(conv),
                            child: _sending
                                ? const Center(
                                    child: SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.textOnDark,
                                      ),
                                    ),
                                  )
                                : const Icon(
                                    Icons.send_rounded,
                                    size: 20,
                                    color: AppColors.textOnDark,
                                  ),
                          ),
                        ),
                      ),
                    ],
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

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.message});

  final SupportChatMessage message;

  @override
  Widget build(BuildContext context) {
    final isMe = message.isSentByUser;
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.74,
        ),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isMe ? AppColors.primaryDark : AppColors.surfaceSubtle,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isMe ? 16 : 4),
              bottomRight: Radius.circular(isMe ? 4 : 16),
            ),
            border: isMe ? null : Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                message.text,
                style: AppTypography.body(
                  color: isMe ? AppColors.textOnDark : AppColors.textPrimary,
                ).copyWith(fontSize: 13.5),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    message.timestampLabel,
                    style: AppTypography.caption(
                      color: isMe
                          ? AppColors.textMutedOnDark
                          : AppColors.textMuted,
                    ).copyWith(fontSize: 10.5),
                  ),
                  if (isMe) ...[
                    const SizedBox(width: 4),
                    Icon(
                      message.isRead
                          ? Icons.done_all_rounded
                          : (message.isDelivered
                              ? Icons.done_all_rounded
                              : Icons.done_rounded),
                      size: 14,
                      color: message.isRead
                          ? AppColors.tealAccent
                          : AppColors.textMutedOnDark,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
