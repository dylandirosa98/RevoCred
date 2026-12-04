import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/app_models.dart';
import 'chat_blocks_view.dart';
import 'message_feedback.dart';
import '../../../core/state/app_controller.dart';
import '../../../core/theme/app_theme.dart';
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
  bool sending = false;
  bool submitting = false;
  String? localError;
  String status = "REVO is thinking…";
  int lastVisibleItemCount = -1;
  bool nearBottom = true;
  bool forceNextScroll = false;

  @override
  void initState() {
    super.initState();
    scrollController.addListener(_trackScrollPosition);
  }

  @override
  void dispose() {
    controller.dispose();
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appControllerProvider).data!;
    final config = ref.watch(appConfigProvider);
    final product = context.product;
    final visibleItemCount = data.messages.length + (sending ? 1 : 0);
    if (visibleItemCount != lastVisibleItemCount) {
      lastVisibleItemCount = visibleItemCount;
      final shouldScroll = nearBottom || forceNextScroll;
      forceNextScroll = false;
      if (shouldScroll) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToLatest());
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
                          child: Text(
                            'Ask REVO',
                            style: keyboardOpen
                                ? Theme.of(context).textTheme.titleLarge
                                : Theme.of(context).textTheme.headlineMedium,
                          ),
                        ),
                        if (data.messages.isNotEmpty)
                          TextButton(
                            onPressed: submitting ? null : _clearConversation,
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
                                  onPressed: submitting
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
                            'Explain your cards, plan and purchases.\nLook up current card terms.\nRevoCred’s server picks cards; REVO only explains them.',
                          ),
                          const SizedBox(height: 12),
                          Text(
                            revoAnswerDisclaimer,
                            style: TextStyle(color: product.muted),
                          ),
                        ],
                      )
                    : ListView.builder(
                        key: const ValueKey('chat-history'),
                        controller: scrollController,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.all(product.pagePadding),
                        itemCount: data.messages.length + (sending ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == data.messages.length) {
                            return _ThinkingAnswer(label: status);
                          }
                          return _MessageDocument(
                            message: data.messages[index],
                            contextLabel: !config.useMocks
                                ? 'Grounded in your wallet, strategy and ranking'
                                : 'Grounded in the demo wallet on screen',
                          );
                        },
                      ),
              ),
              if (localError != null)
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
                          Expanded(child: Text(localError!)),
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
                                : () => _submit(controller.text),
                            child: const Text('Try again'),
                          ),
                          TextButton(
                            onPressed: () => setState(() => localError = null),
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
                            child: TextField(
                              key: const ValueKey('revo-composer'),
                              controller: controller,
                              minLines: 1,
                              maxLines: 4,
                              maxLength: 1000,
                              textInputAction: TextInputAction.newline,
                              onTap: () => Future<void>.delayed(
                                const Duration(milliseconds: 250),
                                _scrollToLatest,
                              ),
                              decoration: const InputDecoration(
                                hintText: 'Ask about your wallet or next move',
                                counterText: '',
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        IconButton.filled(
                          key: const ValueKey('revo-send'),
                          tooltip: sending ? 'Stop' : 'Send message',
                          onPressed: sending
                              ? () => ref
                                    .read(appControllerProvider.notifier)
                                    .cancelPendingMessage()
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
    if (prompt.isEmpty || submitting) return;
    setState(() {
      submitting = true;
      localError = null;
      status = "REVO is thinking…";
      controller.text = prompt;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToLatest());
    try {
      final sent = await sendRevoMessage(
        context,
        ref,
        prompt,
        onStatus: (label) {
          if (mounted) setState(() => status = label);
        },
        onError: (message) {
          if (mounted) setState(() => localError = message);
        },
        onSending: () {
          setState(() {
            sending = true;
            forceNextScroll = true;
          });
        },
      );
      if (mounted && sent && controller.text.trim() == prompt) {
        controller.clear();
      }
    } finally {
      if (mounted) {
        setState(() {
          sending = false;
          submitting = false;
        });
      }
    }
  }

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
        setState(
          () => localError =
              'Could not clear the conversation. Please try again.',
        );
      }
    }
  }

  void _scrollToLatest() {
    if (!mounted || !scrollController.hasClients) return;
    final position = scrollController.position;
    scrollController.animateTo(
      position.maxScrollExtent,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
  }

  void _trackScrollPosition() {
    if (!scrollController.hasClients) return;
    final position = scrollController.position;
    nearBottom = position.maxScrollExtent - position.pixels < 140;
  }
}

class _MessageDocument extends StatelessWidget {
  const _MessageDocument({required this.message, required this.contextLabel});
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
                child: SelectableText(
                  message.content,
                  style: TextStyle(color: product.ink, height: 1.5),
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
          if (message.isBasic)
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
  Widget build(BuildContext context) => ActionChip(
    onPressed: onPressed,
    label: label,
    labelStyle: TextStyle(color: context.product.action),
    side: BorderSide(color: context.product.border),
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
