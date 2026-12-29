import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../../../../core/config/app_backend_config.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_shadows.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/product_image.dart';
import '../../../../core/widgets/rentiq_loader.dart';
import '../../../../routes.dart';

/// Parsed SSE payload chunk from `POST /ai/chat` (exposed for unit tests).
Map<String, dynamic>? parseSseDataLine(String line) {
  final trimmed = line.trim();
  if (!trimmed.startsWith('data:')) return null;
  final jsonStr = trimmed.substring(5).trim();
  if (jsonStr.isEmpty) return null;
  try {
    final decoded = jsonDecode(jsonStr);
    if (decoded is Map) {
      return decoded.cast<String, dynamic>();
    }
  } catch (_) {}
  return null;
}

/// Returns the LAST [maxCount] non-empty messages for conversation context
/// (fixes earlier `.take(8)` bug that forgot every turn after the 4th).
List<Map<String, String>> buildRecentAiHistory(
  List<Map<String, String>> messages, {
  int maxCount = 8,
}) {
  final nonEmpty =
      messages.where((m) => (m['text'] ?? '').trim().isNotEmpty).toList();
  if (nonEmpty.length <= maxCount) return nonEmpty;
  return nonEmpty.sublist(nonEmpty.length - maxCount);
}

/// Converts raw markdown lines (`**bold**`, `*italic*`, `` `code` ``, `## headings`,
/// `- bullet`) into styled Flutter [TextSpan]s without displaying raw markers.
List<InlineSpan> parseAiMarkdownSpans(String input, TextStyle baseStyle) {
  final spans = <InlineSpan>[];
  final lines = input.replaceAll('\r\n', '\n').split('\n');

  for (var li = 0; li < lines.length; li++) {
    var line = lines[li];
    var lineStyle = baseStyle;

    final headingMatch = RegExp(r'^\s{0,3}#{1,4}\s+(.*)$').firstMatch(line);
    if (headingMatch != null) {
      line = headingMatch.group(1) ?? '';
      lineStyle = baseStyle.copyWith(fontWeight: FontWeight.w700);
    } else if (RegExp(r'^\s*[-*]\s+').hasMatch(line)) {
      line = '• ${line.replaceFirst(RegExp(r'^\s*[-*]\s+'), '')}';
    }

    final tokenRe = RegExp(r'(\*\*[^*]+\*\*|\*[^*\n]+\*|`[^`]+`)');
    var cursor = 0;
    for (final match in tokenRe.allMatches(line)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: line.substring(cursor, match.start),
            style: lineStyle,
          ),
        );
      }
      final tok = match.group(0)!;
      if (tok.startsWith('**') && tok.endsWith('**')) {
        spans.add(
          TextSpan(
            text: tok.substring(2, tok.length - 2),
            style: lineStyle.copyWith(fontWeight: FontWeight.w700),
          ),
        );
      } else if (tok.startsWith('*') && tok.endsWith('*')) {
        spans.add(
          TextSpan(
            text: tok.substring(1, tok.length - 1),
            style: lineStyle.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      } else if (tok.startsWith('`') && tok.endsWith('`')) {
        spans.add(
          TextSpan(
            text: tok.substring(1, tok.length - 1),
            style: lineStyle.copyWith(fontFamily: 'monospace'),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < line.length) {
      spans.add(TextSpan(text: line.substring(cursor), style: lineStyle));
    }
    if (li < lines.length - 1) {
      spans.add(TextSpan(text: '\n', style: lineStyle));
    }
  }
  return spans;
}

class _AiChatBubble {
  _AiChatBubble({
    required this.role,
    required this.text,
    this.retryPrompt,
  });

  final String role;
  String text;
  String id = '';
  List<Map<String, dynamic>> cards = const [];
  List<Map<String, dynamic>> links = const [];
  String source = '';
  String? feedback;
  bool isError = false;
  String? retryPrompt;
}

/// Free-tier Rentiq AI Assistant chat screen (SSE streaming, markdown rendering,
/// saved history, account-switch isolation, retry, voice input & safe links).
class AiChatScreen extends ConsumerStatefulWidget {
  const AiChatScreen({super.key});

  @override
  ConsumerState<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends ConsumerState<AiChatScreen>
    with WidgetsBindingObserver {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final stt.SpeechToText _speech = stt.SpeechToText();

  final List<_AiChatBubble> _messages = [];
  String _sessionId = '';
  String _activeUid = '';
  int _requestSeq = 0;
  bool _isStreaming = false;
  bool _isWakingServer = false;
  bool _isListening = false;
  double _lastInsetBottom = 0;
  bool _hasText = false;
  http.Client? _activeClient;
  StreamSubscription<User?>? _authSub;

  static const _suggestedPrompts = [
    'Find a camera for 3 days',
    'Track my order',
    'Late return fee policy',
    'How does the deposit work?',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _inputCtrl.addListener(_syncHasText);
    _activeUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      final nextUid = user?.uid ?? '';
      if (nextUid != _activeUid && mounted) {
        _resetConversation(nextUid: nextUid);
      }
    });
    _warmServer();
  }

  void _syncHasText() {
    final next = _inputCtrl.text.trim().isNotEmpty;
    if (next != _hasText && mounted) {
      setState(() => _hasText = next);
    }
  }

  void _resetConversation({String? nextUid}) {
    _requestSeq++;
    _activeClient?.close();
    _activeClient = null;
    setState(() {
      _messages.clear();
      _sessionId = '';
      _isStreaming = false;
      if (nextUid != null) _activeUid = nextUid;
    });
  }

  Future<void> _warmServer() async {
    if (!mounted) return;
    setState(() => _isWakingServer = true);
    try {
      // Hit root `/health` (NOT `/api/v1/health` which returns 404).
      await http
          .get(Uri.parse(AppBackendConfig.healthUrl))
          .timeout(const Duration(seconds: 25));
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isWakingServer = false);
    }
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (!mounted) return;
    final view = View.of(context);
    final insetBottom = view.viewInsets.bottom / view.devicePixelRatio;
    if (insetBottom > _lastInsetBottom + 10) {
      _scrollToBottom(force: true);
    }
    _lastInsetBottom = insetBottom;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSub?.cancel();
    _requestSeq++;
    _activeClient?.close();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    if (_isListening) {
      _speech.stop();
    }
    super.dispose();
  }

  bool _isNearBottom() {
    if (!_scrollCtrl.hasClients) return true;
    final max = _scrollCtrl.position.maxScrollExtent;
    return (max - _scrollCtrl.offset) <= 120;
  }

  void _scrollToBottom({bool force = false}) {
    if (!force && !_isNearBottom()) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      final target = _scrollCtrl.position.maxScrollExtent;
      if (force) {
        _scrollCtrl.animateTo(
          target,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      } else {
        _scrollCtrl.jumpTo(target);
      }
    });
  }

  String _safeRoute(String raw) {
    final clean = raw.trim();
    if (clean == '/help-support') return AppRoutes.support;
    if (clean.startsWith('/')) return clean;
    return AppRoutes.support;
  }

  Future<void> _toggleVoiceInput() async {
    if (_isListening) {
      await _speech.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }
    try {
      final ok = await _speech.initialize(
        onStatus: (s) {
          if (s == 'done' || s == 'notListening') {
            if (mounted) setState(() => _isListening = false);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _isListening = false);
        },
      );
      if (!ok) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Voice input is unavailable or mic permission was denied.',
            ),
          ),
        );
        return;
      }
      setState(() => _isListening = true);
      await _speech.listen(
        onResult: (res) {
          if (!mounted) return;
          setState(() {
            _inputCtrl.text = res.recognizedWords;
            _inputCtrl.selection = TextSelection.collapsed(
              offset: _inputCtrl.text.length,
            );
          });
        },
      );
    } catch (_) {
      if (mounted) setState(() => _isListening = false);
    }
  }

  void _stopGenerating() {
    _requestSeq++;
    _activeClient?.close();
    _activeClient = null;
    if (mounted) setState(() => _isStreaming = false);
  }

  Future<void> _sendMessage(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || _isStreaming) return;
    HapticFeedback.lightImpact();
    _inputCtrl.clear();

    final historyPayload = buildRecentAiHistory(
      _messages
          .where((m) => !m.isError)
          .map((m) => {'role': m.role, 'text': m.text})
          .toList(),
      maxCount: 8,
    );

    final mySeq = ++_requestSeq;
    final aiMsg = _AiChatBubble(role: 'assistant', text: '', retryPrompt: text);
    setState(() {
      _messages.add(_AiChatBubble(role: 'user', text: text));
      _messages.add(aiMsg);
      _isStreaming = true;
    });
    _scrollToBottom(force: true);

    final client = http.Client();
    _activeClient = client;

    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken() ?? '';
      if (mySeq != _requestSeq || !mounted) return;

      final base = AppBackendConfig.apiBaseUrl.replaceAll(RegExp(r'/$'), '');
      final req = http.Request('POST', Uri.parse('$base/ai/chat'));
      req.headers.addAll({
        'Content-Type': 'application/json',
        'Accept': 'text/event-stream',
        if (token.isNotEmpty) 'Authorization': 'Bearer $token',
      });
      req.body = jsonEncode({
        'message': text,
        if (_sessionId.isNotEmpty) 'sessionId': _sessionId,
        'history': historyPayload,
      });

      final streamed =
          await client.send(req).timeout(const Duration(seconds: 25));
      if (mySeq != _requestSeq || !mounted) return;

      if (streamed.statusCode != 200) {
        setState(() {
          aiMsg.isError = true;
          aiMsg.text = streamed.statusCode == 429
              ? 'The assistant is busy, please try again in a few minutes.'
              : 'Unable to reach Rentiq Assistant right now. Tap Retry or Talk to Support.';
          aiMsg.links = const [
            {'label': 'Talk to Support', 'route': AppRoutes.support},
          ];
        });
        return;
      }

      var lineBuffer = '';
      await for (final chunk in streamed.stream
          .transform(utf8.decoder)
          .timeout(const Duration(seconds: 20))) {
        if (mySeq != _requestSeq || !mounted) break;
        lineBuffer += chunk;
        final lines = lineBuffer.split('\n');
        lineBuffer = lines.removeLast();
        for (final line in lines) {
          final parsed = parseSseDataLine(line);
          if (parsed == null) continue;
          final type = parsed['type']?.toString() ?? '';
          if (type == 'meta') {
            _sessionId = parsed['sessionId']?.toString() ?? _sessionId;
          } else if (type == 'delta') {
            setState(() {
              aiMsg.text += parsed['text']?.toString() ?? '';
            });
            _scrollToBottom();
          } else if (type == 'error') {
            setState(() {
              aiMsg.isError = true;
              aiMsg.text = parsed['text']?.toString() ??
                  'The assistant is temporarily unavailable. Please retry.';
              aiMsg.links = const [
                {'label': 'Talk to Support', 'route': AppRoutes.support},
              ];
            });
            _scrollToBottom();
          } else if (type == 'done') {
            setState(() {
              aiMsg.source = parsed['source']?.toString() ?? '';
              aiMsg.id = parsed['messageId']?.toString() ?? '';
              aiMsg.cards = ((parsed['cards'] as List?) ?? const [])
                  .whereType<Map>()
                  .map((m) => m.cast<String, dynamic>())
                  .toList();
              aiMsg.links = ((parsed['links'] as List?) ?? const [])
                  .whereType<Map>()
                  .map((m) => m.cast<String, dynamic>())
                  .toList();
            });
            _scrollToBottom();
          }
        }
      }
      if (mySeq == _requestSeq && mounted && aiMsg.text.trim().isEmpty) {
        setState(() {
          aiMsg.isError = true;
          aiMsg.text = 'No response received. Please tap Retry or try again.';
          aiMsg.links = const [
            {'label': 'Talk to Support', 'route': AppRoutes.support},
          ];
        });
      }
    } catch (_) {
      if (mySeq != _requestSeq || !mounted) return;
      setState(() {
        aiMsg.isError = true;
        if (aiMsg.text.isEmpty) {
          aiMsg.text =
              'Connection timed out or offline. Check your internet and tap Retry.';
        } else {
          aiMsg.text += '\n\n(Connection interrupted — tap Retry to try again.)';
        }
        aiMsg.links = const [
          {'label': 'Talk to Support', 'route': AppRoutes.support},
        ];
      });
    } finally {
      client.close();
      if (mySeq == _requestSeq) {
        _activeClient = null;
        if (mounted) setState(() => _isStreaming = false);
      }
    }
  }

  Future<void> _openHistorySheet() async {
    try {
      final res = await ref.read(apiClientProvider).get('/ai/sessions');
      if (!mounted) return;
      final sessions = ((res['sessions'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();

      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheetCtx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Saved Chats', style: AppTypography.sectionTitle()),
                const SizedBox(height: 10),
                if (sessions.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'No previous conversations yet.',
                      style: AppTypography.bodySmall(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: sessions.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final s = sessions[i];
                        final sid = (s['id'] ?? s['sessionId'] ?? '').toString();
                        final title =
                            (s['title']?.toString().trim() ?? '').isNotEmpty
                                ? s['title'].toString().trim()
                                : 'Conversation';
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            color: AppColors.primaryBlue,
                          ),
                          title: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.cardTitle(),
                          ),
                          onTap: () {
                            Navigator.of(sheetCtx).pop();
                            _loadSession(sid);
                          },
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load saved chats right now.')),
      );
    }
  }

  Future<void> _loadSession(String sessionId) async {
    if (sessionId.isEmpty) return;
    _requestSeq++;
    try {
      final res = await ref
          .read(apiClientProvider)
          .get('/ai/sessions/${Uri.encodeComponent(sessionId)}/messages');
      if (!mounted) return;
      final loaded = ((res['messages'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) {
        final b = _AiChatBubble(
          role: m['role']?.toString() ?? 'assistant',
          text: m['text']?.toString() ?? '',
        );
        b.id = m['id']?.toString() ?? '';
        b.source = m['source']?.toString() ?? '';
        b.feedback = m['feedback']?.toString();
        b.cards = ((m['cards'] as List?) ?? const [])
            .whereType<Map>()
            .map((c) => c.cast<String, dynamic>())
            .toList();
        b.links = ((m['links'] as List?) ?? const [])
            .whereType<Map>()
            .map((l) => l.cast<String, dynamic>())
            .toList();
        return b;
      }).toList();
      setState(() {
        _sessionId = sessionId;
        _messages
          ..clear()
          ..addAll(loaded);
      });
      _scrollToBottom(force: true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open that conversation.')),
      );
    }
  }

  Future<void> _sendFeedback(_AiChatBubble msg, String rating) async {
    setState(() => msg.feedback = rating);
    if (_sessionId.isEmpty || msg.id.isEmpty) return;
    try {
      await ref.read(apiClientProvider).post(
        '/ai/feedback',
        body: {
          'sessionId': _sessionId,
          'messageId': msg.id,
          'rating': rating,
        },
      );
    } catch (_) {}
  }

  Future<void> _deleteHistory() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Delete AI chat history?'),
        content: const Text(
          'This removes all your past conversations with Rentiq Assistant.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Delete',
              style: TextStyle(color: AppColors.dangerRed),
            ),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await ref.read(apiClientProvider).delete('/ai/history');
      if (!mounted) return;
      _resetConversation();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('AI chat history deleted.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not delete chat history right now.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.pageBg,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => popOrGo(context, AppRoutes.home),
        ),
        title: Row(
          children: [
            SvgPicture.asset(AppAssets.aiSparkleSvg, width: 22, height: 22),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Rentiq Assistant',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.cardTitle().copyWith(fontSize: 15.5),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.accentPurpleTint,
                borderRadius: AppRadius.brPill,
              ),
              child: Text(
                'AI',
                style: AppTypography.caption(color: AppColors.accentPurple)
                    .copyWith(fontSize: 10, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Chat options',
            onSelected: (val) {
              if (val == 'history' && !_isStreaming) _openHistorySheet();
              if (val == 'new' && !_isStreaming) _resetConversation();
              if (val == 'support') context.push(AppRoutes.support);
              if (val == 'delete') _deleteHistory();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'history',
                enabled: !_isStreaming,
                child: const Text('Chat history'),
              ),
              PopupMenuItem(
                value: 'new',
                enabled: !_isStreaming,
                child: const Text('New chat'),
              ),
              const PopupMenuItem(
                value: 'support',
                child: Text('Talk to Support'),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: Text('Delete my chat history'),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            color: AppColors.lavenderPayable,
            child: Row(
              children: [
                const Icon(
                  Icons.privacy_tip_outlined,
                  size: 14,
                  color: AppColors.primaryBlue,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _isWakingServer
                        ? 'Waking up assistant… Don\'t share personal details.'
                        : 'Don\'t share personal details. AI answers can be wrong.',
                    style: AppTypography.caption(color: AppColors.textPrimary)
                        .copyWith(fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _messages.isEmpty
                ? ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.all(20),
                    children: [
                      const SizedBox(height: 18),
                      Center(
                        child: Container(
                          width: 62,
                          height: 62,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.policyCardBorder,
                              width: 1.6,
                            ),
                            boxShadow: AppShadows.cardSubtle,
                          ),
                          child: SvgPicture.asset(AppAssets.aiSparkleSvg),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Ask Rentiq Assistant',
                        textAlign: TextAlign.center,
                        style: AppTypography.headlineMedium()
                            .copyWith(fontSize: 19),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Products, pricing, orders, late fees, wallet & help in English, Hindi or Hinglish.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodySmall(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          for (final prompt in _suggestedPrompts)
                            ActionChip(
                              label: Text(
                                prompt,
                                softWrap: true,
                              ),
                              backgroundColor: AppColors.surface,
                              side: const BorderSide(
                                color: AppColors.policyCardBorder,
                              ),
                              onPressed: () => _sendMessage(prompt),
                            ),
                        ],
                      ),
                    ],
                  )
                : ListView.separated(
                    controller: _scrollCtrl,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.all(AppSpacing.screenH),
                    itemCount: _messages.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, idx) {
                      final msg = _messages[idx];
                      final isUser = msg.role == 'user';
                      return _MessageBubbleWidget(
                        msg: msg,
                        isUser: isUser,
                        isTyping: _isStreaming &&
                            idx == _messages.length - 1 &&
                            msg.text.isEmpty,
                        onCopy: () {
                          Clipboard.setData(ClipboardData(text: msg.text));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Copied')),
                          );
                        },
                        onRetry: msg.isError && msg.retryPrompt != null
                            ? () => _sendMessage(msg.retryPrompt!)
                            : null,
                        onFeedback: (rating) => _sendFeedback(msg, rating),
                        onOpenRoute: (route) =>
                            context.push(_safeRoute(route)),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.borderLight)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: _isListening ? 'Stop listening' : 'Voice input',
                    onPressed: _toggleVoiceInput,
                    icon: Icon(
                      _isListening ? Icons.mic_rounded : Icons.mic_none_rounded,
                      color: _isListening
                          ? AppColors.dangerRed
                          : AppColors.primaryBlue,
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 800,
                      buildCounter: (
                        _, {
                        required currentLength,
                        required isFocused,
                        maxLength,
                      }) =>
                          null,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _sendMessage,
                      decoration: InputDecoration(
                        hintText: 'Ask anything about Rentiq…',
                        hintStyle: AppTypography.bodySmall(
                          color: AppColors.textMuted,
                        ).copyWith(fontSize: 13),
                        filled: true,
                        fillColor: AppColors.pageBg,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: AppRadius.brPill,
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_isStreaming)
                    Semantics(
                      button: true,
                      label: 'Stop generating',
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Material(
                          color: AppColors.dangerRed,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: _stopGenerating,
                            child: const Icon(
                              Icons.stop_rounded,
                              color: AppColors.surface,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    Semantics(
                      button: true,
                      enabled: _hasText,
                      label: 'Send message',
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Material(
                          color: _hasText
                              ? AppColors.primaryBlue
                              : AppColors.surfaceTile,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: _hasText
                                ? () => _sendMessage(_inputCtrl.text)
                                : null,
                            child: Icon(
                              Icons.arrow_upward_rounded,
                              color: _hasText
                                  ? AppColors.surface
                                  : AppColors.textMuted,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubbleWidget extends StatelessWidget {
  const _MessageBubbleWidget({
    required this.msg,
    required this.isUser,
    required this.isTyping,
    required this.onCopy,
    required this.onRetry,
    required this.onFeedback,
    required this.onOpenRoute,
  });

  final _AiChatBubble msg;
  final bool isUser;
  final bool isTyping;
  final VoidCallback onCopy;
  final VoidCallback? onRetry;
  final ValueChanged<String> onFeedback;
  final ValueChanged<String> onOpenRoute;

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final bubbleMaxW = math.min(screenW * 0.84, 520.0);
    final baseStyle = AppTypography.body(
      color: isUser
          ? AppColors.surface
          : (msg.isError ? AppColors.dangerRed : AppColors.textPrimary),
    ).copyWith(fontSize: 13.5, height: 1.4);

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: bubbleMaxW),
        child: Column(
          crossAxisAlignment:
              isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: isUser
                    ? AppColors.primaryBlue
                    : (msg.isError ? AppColors.dangerSoft : AppColors.surface),
                borderRadius: BorderRadius.circular(18),
                border: isUser
                    ? null
                    : Border.all(
                        color: msg.isError
                            ? AppColors.dangerRed.withValues(alpha: 0.35)
                            : AppColors.policyCardBorder,
                      ),
                boxShadow: AppShadows.cardSubtle,
              ),
              child: isTyping
                  ? const RentiqLoader.immediate(size: 24, showLogo: false)
                  : (isUser
                      ? SelectableText(msg.text, style: baseStyle)
                      : SelectableText.rich(
                          TextSpan(
                            children: parseAiMarkdownSpans(msg.text, baseStyle),
                          ),
                        )),
            ),
            if (!isUser && msg.cards.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...msg.cards.map((card) {
                final type = card['type']?.toString() ?? '';
                if (type == 'product') {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.policyCardBorder),
                    ),
                    child: InkWell(
                      onTap: () => onOpenRoute(
                        card['route']?.toString() ?? AppRoutes.home,
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: ProductImage(
                              source: card['imageUrl']?.toString(),
                              width: 52,
                              height: 52,
                              fit: BoxFit.contain,
                              backgroundColor: AppColors.surface,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  card['title']?.toString() ?? 'Product',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.cardTitle()
                                      .copyWith(fontSize: 13),
                                ),
                                Text(
                                  'From ${CurrencyFormatter.format((card['pricePerDay'] as num?)?.toInt() ?? 0)}/day',
                                  style: AppTypography.caption(
                                    color: AppColors.primaryBlue,
                                  ).copyWith(fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                    ),
                  );
                }
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.policyCardBorder),
                  ),
                  child: InkWell(
                    onTap: () => onOpenRoute(
                      card['route']?.toString() ?? AppRoutes.bookings,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.local_shipping_outlined,
                          color: AppColors.primaryBlue,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${card['orderCode'] ?? ''} · ${card['productTitle'] ?? ''}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.cardTitle()
                                    .copyWith(fontSize: 13),
                              ),
                              Text(
                                'Status: ${card['stage'] ?? 'confirmed'}',
                                style: AppTypography.caption(
                                  color: AppColors.walletBadgeAccent,
                                ).copyWith(fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  ),
                );
              }),
            ],
            if (!isUser && (msg.links.isNotEmpty || onRetry != null)) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (onRetry != null)
                    ActionChip(
                      avatar: const Icon(
                        Icons.refresh_rounded,
                        size: 16,
                        color: AppColors.dangerRed,
                      ),
                      label: const Text('Retry'),
                      backgroundColor: AppColors.surface,
                      side: const BorderSide(color: AppColors.dangerRed),
                      labelStyle: AppTypography.caption(
                        color: AppColors.dangerRed,
                      ).copyWith(fontWeight: FontWeight.w700),
                      onPressed: onRetry,
                    ),
                  for (final link in msg.links)
                    ActionChip(
                      label: Text(
                        link['label']?.toString() ?? 'Open',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      backgroundColor: AppColors.surface,
                      side: const BorderSide(color: AppColors.primaryBlue),
                      labelStyle: AppTypography.caption(
                        color: AppColors.primaryBlue,
                      ).copyWith(fontWeight: FontWeight.w700),
                      onPressed: () => onOpenRoute(
                        link['route']?.toString() ?? AppRoutes.support,
                      ),
                    ),
                ],
              ),
            ],
            if (!isUser && !isTyping && !msg.isError && msg.text.isNotEmpty)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    iconSize: 15,
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Copy',
                    onPressed: onCopy,
                    icon: const Icon(
                      Icons.copy_rounded,
                      color: AppColors.textMuted,
                    ),
                  ),
                  IconButton(
                    iconSize: 15,
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Helpful',
                    onPressed: () => onFeedback('up'),
                    icon: Icon(
                      msg.feedback == 'up'
                          ? Icons.thumb_up_rounded
                          : Icons.thumb_up_outlined,
                      color: msg.feedback == 'up'
                          ? AppColors.walletBadgeAccent
                          : AppColors.textMuted,
                    ),
                  ),
                  IconButton(
                    iconSize: 15,
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Not helpful',
                    onPressed: () => onFeedback('down'),
                    icon: Icon(
                      msg.feedback == 'down'
                          ? Icons.thumb_down_rounded
                          : Icons.thumb_down_outlined,
                      color: msg.feedback == 'down'
                          ? AppColors.dangerRed
                          : AppColors.textMuted,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
