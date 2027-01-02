import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/app_models.dart';
import 'chat_blocks_view.dart';
import 'message_feedback.dart';
import '../../../core/state/app_controller.dart';
import '../../../core/state/chat_progress.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/notice.dart';
import '../../../shared/widgets/send_revo_message.dart';

/// Shown with every REVO answer: answers may be AI-generated and are
/// educational, not personalized financial advice.
const revoAnswerDisclaimer =
    'Answers can be wrong. Educational only, not financial advice. Verify '
    'current terms with the issuer.';

class RevoScreen extends ConsumerStatefulWidget {
  const RevoScreen({super.key});

  @override
  ConsumerState<RevoScreen> createState() => _RevoScreenState();
}

class _RevoScreenState extends ConsumerState<RevoScreen> {
  final controller = TextEditingController();
  final scrollController = ScrollController();
  final latestKey = GlobalKey();
  bool submitting = false;
  int lastVisibleItemCount = -1;
  bool nearBottom = true;
  bool forceNextScroll = false;
  bool answered = false;

  /// Send and Stop share a place. For a moment after sending, a second tap is
  /// the end of a double tap and not a wish to stop.
  Timer? sendGrace;

  /// The sign-in the text in the box was typed under.
  late int session;

  @override
  void initState() {
    super.initState();
    session = ref.read(appControllerProvider.notifier).sessionGeneration;
    scrollController.addListener(_trackScrollPosition);
  }

  @override
  void dispose() {
    sendGrace?.cancel();
    controller.dispose();
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appControllerProvider).data!;
    final config = ref.watch(appConfigProvider);
    final product = context.product;
    final progress = ref.watch(chatProgressProvider);
    final sending = progress.waiting;
    final error = progress.error;
    ref.listen(appControllerProvider, (_, _) {
      final now = ref.read(appControllerProvider.notifier).sessionGeneration;
      if (now == session) return;
      // What one person typed is not for the next one on this phone.
      session = now;
      controller.clear();
    });
    ref.listen(chatProgressProvider, (before, now) {
      if (now.waiting && before?.waiting != true) {
        sendGrace?.cancel();
        sendGrace = Timer(const Duration(milliseconds: 600), () {});
        // A question just asked is always brought into view.
        forceNextScroll = true;
      }
      if (now.answers != (before?.answers ?? 0)) answered = true;
    });
    final visibleItemCount = data.messages.length + (sending ? 1 : 0);
    // The answer usually takes the place of the "thinking" row, so the count
    // alone does not tell that it arrived.
    final showAnswer = answered && !sending;
    if (showAnswer || visibleItemCount != lastVisibleItemCount) {
      lastVisibleItemCount = visibleItemCount;
      final shouldScroll = nearBottom || forceNextScroll;
      forceNextScroll = false;
      if (!sending) answered = false;
      // Someone who scrolled up to read meanwhile is left where they are.
      if (shouldScroll) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => showAnswer ? _showAnswerStart() : _scrollToLatest(),
        );
      }
    }
    // On small phones, large text or with the keyboard open, the header gives
    // its space to the conversation and composer.
    final media = MediaQuery.of(context);
    final keyboardOpen = media.viewInsets.bottom > 0;
    final shortScreen =
        media.size.height - media.viewInsets.bottom <
        640 * media.textScaler.scale(1).clamp(1.0, 2.0);
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  product.pagePadding,
                  keyboardOpen ? 8 : product.pagePadding,
                  product.pagePadding,
                  keyboardOpen ? 8 : (product.compact ? 12 : 18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              'Ask REVO',
                              style: keyboardOpen
                                  ? Theme.of(context).textTheme.titleLarge
                                  : Theme.of(context).textTheme.headlineMedium,
                            ),
                          ),
                        ),
                        if (data.messages.isNotEmpty)
                          TextButton(
                            onPressed: submitting || sending
                                ? null
                                : _clearConversation,
                            child: const Text('Clear'),
                          ),
                      ],
                    ),
                    if (!keyboardOpen && !shortScreen) ...[
                      const SizedBox(height: 5),
                      Text(
                        !config.useMocks
                            ? 'Explains your cards, spending and plan.'
                            : 'Explains the demo wallet and plan.',
                        style: TextStyle(color: product.muted),
                      ),
                    ],
                    if (!keyboardOpen) ...[
                      const SizedBox(height: 14),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final prompts = data.quickPrompts
                              .map(
                                (prompt) => _QuickPromptButton(
                                  label: Text(prompt),
                                  onPressed: submitting || sending
                                      ? null
                                      : () => _submit(prompt),
                                ),
                              )
                              .toList();
                          if (constraints.maxWidth < 600) {
                            return SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (
                                    var index = 0;
                                    index < prompts.length;
                                    index++
                                  ) ...[
                                    if (index > 0) const SizedBox(width: 12),
                                    prompts[index],
                                  ],
                                ],
                              ),
                            );
                          }
                          return Wrap(
                            spacing: 10,
                            runSpacing: 6,
                            children: prompts,
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
              Divider(height: 1, color: product.border),
              Expanded(
                child: data.messages.isEmpty && !sending
                    ? ListView(
                        padding: EdgeInsets.all(product.pagePadding),
                        children: [
                          Text(
                            'Meet your wallet guide',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Ask which card to use, what your plan means or what a card offers today.\nREVO explains your plan. It does not change it.',
                          ),
                          const SizedBox(height: 12),
                          Text(
                            revoAnswerDisclaimer,
                            style: TextStyle(color: product.muted),
                          ),
                        ],
                      )
                    // Newest first from the bottom up, so a long conversation
                    // opens on its latest message without measuring the rest.
                    : Align(
                        alignment: Alignment.topCenter,
                        child: ListView.builder(
                          key: const ValueKey('chat-history'),
                          controller: scrollController,
                          reverse: true,
                          shrinkWrap: true,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: EdgeInsets.all(product.pagePadding),
                          itemCount: visibleItemCount,
                          findChildIndexCallback: (key) {
                            final index = data.messages.indexWhere(
                              (message) => ValueKey(message.id) == key,
                            );
                            return index < 0
                                ? null
                                : visibleItemCount - 1 - index;
                          },
                          itemBuilder: (context, reversed) {
                            final index = visibleItemCount - 1 - reversed;
                            if (index == data.messages.length) {
                              return _ThinkingAnswer(label: progress.status!);
                            }
                            final message = data.messages[index];
                            return KeyedSubtree(
                              key: ValueKey(message.id),
                              child: _MessageDocument(
                                key: reversed == 0 ? latestKey : null,
                                message: message,
                                contextLabel: !config.useMocks
                                    ? 'Based on your cards, plan and ranking'
                                    : 'Based on the demo cards on screen',
                              ),
                            );
                          },
                        ),
                      ),
              ),
              if (error != null)
                Container(
                  width: double.infinity,
                  margin: EdgeInsets.symmetric(horizontal: product.pagePadding),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: product.danger.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(product.radius * .65),
                    border: Border.all(color: product.danger),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.error_outline, color: product.danger),
                          const SizedBox(width: 9),
                          Expanded(child: Text(error)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 4,
                        children: [
                          TextButton(
                            onPressed: submitting
                                ? null
                                : () => _submit(
                                    progress.prompt ?? controller.text,
                                  ),
                            child: const Text('Try again'),
                          ),
                          TextButton(
                            onPressed: () =>
                                ref.read(chatProgressProvider.notifier).clear(),
                            child: const Text('Dismiss'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              Container(
                padding: EdgeInsets.fromLTRB(
                  product.pagePadding,
                  10,
                  product.pagePadding,
                  12,
                ),
                decoration: BoxDecoration(
                  color: product.canvas,
                  border: Border(top: BorderSide(color: product.border)),
                ),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Semantics(
                            label: 'Ask REVO',
                            // With a real keyboard Enter sends and Shift+Enter
                            // starts a new line. A phone's return key does not.
                            child: CallbackShortcuts(
                              bindings: {
                                if (_desktop)
                                  const SingleActivator(
                                    LogicalKeyboardKey.enter,
                                  ): () =>
                                      _submit(controller.text),
                              },
                              child: TextField(
                                key: const ValueKey('revo-composer'),
                                controller: controller,
                                minLines: 1,
                                maxLines: 4,
                                // The server's limit. The counter only
                                // shows when the end is near.
                                maxLength: 4000,
                                buildCounter:
                                    (
                                      context, {
                                      required currentLength,
                                      required isFocused,
                                      required maxLength,
                                    }) => currentLength < 3600
                                    ? null
                                    : Text(
                                        currentLength >= maxLength!
                                            ? 'Messages can be 4,000 characters. Longer text is cut off.'
                                            : '${maxLength - currentLength} characters left',
                                      ),
                                textInputAction: TextInputAction.newline,
                                decoration: const InputDecoration(
                                  hintText:
                                      'Ask about your wallet or next move',
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        IconButton.filled(
                          key: const ValueKey('revo-send'),
                          tooltip: sending ? 'Stop' : 'Send message',
                          onPressed: sending
                              ? () {
                                  if (sendGrace?.isActive ?? false) return;
                                  ref
                                      .read(appControllerProvider.notifier)
                                      .cancelPendingMessage();
                                }
                              : submitting
                              ? null
                              : () => _submit(controller.text),
                          padding: const EdgeInsets.all(15),
                          icon: Icon(sending ? Icons.stop : Icons.arrow_upward),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit(String value) async {
    final prompt = value.trim();
    if (prompt.isEmpty ||
        submitting ||
        ref.read(chatProgressProvider).waiting) {
      return;
    }
    final draft = controller.text.trim();
    final askedIn = session;
    setState(() {
      submitting = true;
      // A suggestion never replaces something already being typed.
      if (draft.isEmpty || draft == prompt) controller.text = prompt;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToLatest());
    // The question moves into the chat once it is on its way, and comes back
    // to be changed when it was not answered.
    final onItsWay = ref.listenManual(chatProgressProvider, (_, progress) {
      if (progress.waiting && controller.text.trim() == prompt) {
        controller.clear();
      }
    });
    try {
      final sent = await sendRevoMessage(context, ref, prompt);
      if (mounted &&
          !sent &&
          askedIn == session &&
          controller.text.trim().isEmpty) {
        controller.text = prompt;
      }
    } finally {
      onItsWay.close();
      if (mounted) setState(() => submitting = false);
    }
  }

  static bool get _desktop => switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    _ => false,
  };

  Future<void> _clearConversation() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear conversation?'),
        content: const Text('This removes the messages in this conversation.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear conversation'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(appControllerProvider.notifier).clearChat();
    } catch (_) {
      if (mounted) {
        showNotice(
          context,
          'Could not clear the conversation. Please try again.',
        );
      }
    }
  }

  void _scrollToLatest() {
    if (!mounted || !scrollController.hasClients) return;
    scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
  }

  /// A new answer is read from its first line, so a long one is scrolled to
  /// its start instead of its end.
  void _showAnswerStart() {
    if (!mounted || !scrollController.hasClients) return;
    scrollController.jumpTo(0);
    final answer = latestKey.currentContext;
    if (answer == null) return;
    Scrollable.ensureVisible(
      answer,
      alignment: 1,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
  }

  void _trackScrollPosition() {
    if (!scrollController.hasClients) return;
    nearBottom = scrollController.position.pixels < 140;
  }
}

class _MessageDocument extends StatelessWidget {
  const _MessageDocument({
    required this.message,
    required this.contextLabel,
    super.key,
  });
  final ChatMessage message;
  final String contextLabel;

  @override
  Widget build(BuildContext context) {
    final user = message.role == MessageRole.user;
    final product = context.product;
    if (user) {
      final bubbles =
          product.chatTreatment == ChatTreatment.bubbles ||
          product.chatTreatment == ChatTreatment.wallet;
      return Align(
        alignment: bubbles ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(maxWidth: bubbles ? 620 : 760),
          margin: const EdgeInsets.only(bottom: 24),
          padding: bubbles
              ? const EdgeInsets.symmetric(horizontal: 18, vertical: 14)
              : const EdgeInsets.only(bottom: 16),
          decoration: switch (product.chatTreatment) {
            ChatTreatment.bubbles => BoxDecoration(
              color: product.userQuery,
              borderRadius: BorderRadius.circular(product.radius),
            ),
            ChatTreatment.editorial => BoxDecoration(
              border: Border(bottom: BorderSide(color: product.ink, width: 1)),
            ),
            ChatTreatment.console => BoxDecoration(
              color: product.userQuery,
              border: Border.all(color: product.border),
            ),
            ChatTreatment.wallet => BoxDecoration(
              color: product.userQuery,
              borderRadius: BorderRadius.circular(product.radius),
            ),
            ChatTreatment.document => BoxDecoration(
              border: Border(bottom: BorderSide(color: product.border)),
            ),
          },
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!bubbles)
                SizedBox(
                  width: product.chatTreatment == ChatTreatment.console
                      ? 72
                      : 48,
                  child: Text(
                    product.chatTreatment == ChatTreatment.console
                        ? '> USER'
                        : 'YOU',
                    style: TextStyle(
                      color: product.muted,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                    ),
                  ),
                ),
              Expanded(
                child: SelectionArea(
                  child: Text(
                    message.content,
                    semanticsLabel: 'You asked: ${message.content}',
                    style: TextStyle(color: product.ink, height: 1.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final assistantDecoration = switch (product.chatTreatment) {
      ChatTreatment.document => null,
      ChatTreatment.bubbles => BoxDecoration(
        color: product.surface,
        borderRadius: BorderRadius.circular(product.radius),
      ),
      ChatTreatment.editorial => BoxDecoration(
        color: product.surface,
        border: Border(left: BorderSide(color: product.action, width: 3)),
      ),
      ChatTreatment.console => BoxDecoration(
        color: product.subtle.withValues(alpha: .55),
        border: Border.all(color: product.action.withValues(alpha: .5)),
      ),
      ChatTreatment.wallet => BoxDecoration(
        color: product.surface,
        border: Border.all(color: product.border),
        borderRadius: BorderRadius.circular(product.radius),
        boxShadow: [
          BoxShadow(
            color: product.ink.withValues(alpha: .04),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
    };
    return Container(
      constraints: const BoxConstraints(maxWidth: 760),
      margin: EdgeInsets.only(bottom: product.compact ? 24 : 34),
      padding: product.chatTreatment == ChatTreatment.document
          ? const EdgeInsets.symmetric(horizontal: 2)
          : const EdgeInsets.all(16),
      decoration: assistantDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome, size: 16, color: product.action),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  product.chatTreatment == ChatTreatment.console
                      ? 'REVO::OUTPUT'
                      : product.chatTreatment == ChatTreatment.editorial
                      ? 'REVO explanation'
                      : 'REVO ANSWER',
                  style: TextStyle(
                    color: product.muted,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            ],
          ),
          // Short answers from the plan already say so themselves.
          if (message.isBasic &&
              !message.blocks.any(
                (block) =>
                    block.type == 'note' &&
                    block.text.startsWith('Basic answer'),
              ))
            Text(
              'Basic answer (no AI)',
              style: TextStyle(color: product.muted, fontSize: 11),
            ),
          const SizedBox(height: 10),
          ChatBlocksView(
            blocks: message.blocks,
            fallbackText: message.content,
            ink: product.ink,
            muted: product.muted,
            accent: product.action,
            surface: product.chatTreatment == ChatTreatment.bubbles
                ? product.surface
                : product.surface,
            bodySize: product.chatTreatment == ChatTreatment.document ? 16 : 14,
          ),
          if (RegExp(
            r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
          ).hasMatch(message.id))
            MessageFeedback(key: ValueKey(message.id), messageId: message.id),
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(Icons.inventory_2_outlined, size: 13, color: product.muted),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  contextLabel,
                  style: TextStyle(color: product.muted, fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            revoAnswerDisclaimer,
            key: const ValueKey('revo-answer-disclaimer'),
            style: TextStyle(color: product.muted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _QuickPromptButton extends StatelessWidget {
  const _QuickPromptButton({required this.label, required this.onPressed});

  final Widget label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor: context.product.action,
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      side: BorderSide(color: context.product.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
    ),
    child: label,
  );
}

class _ThinkingAnswer extends StatelessWidget {
  const _ThinkingAnswer({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        const SizedBox(
          width: 17,
          height: 17,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label, style: TextStyle(color: context.product.muted)),
        ),
      ],
    ),
  );
}
