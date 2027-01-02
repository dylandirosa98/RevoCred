import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/chat_errors.dart';
import '../../core/state/app_controller.dart';
import '../../core/services/subscriptions.dart';
import '../../core/state/ai_plan.dart';
import '../../core/state/chat_consent.dart';
import '../../core/state/chat_progress.dart';
import '../../features/subscription/presentation/revo_ai_paywall.dart';

class _SendGate {
  bool busy = false;
}

final _sendGateProvider = Provider((ref) => _SendGate());

/// Every REVO entry point sends through here.
///
/// External AI needs agreement to the current sharing notice. A signed-in
/// member agrees once and the server keeps it until they turn it off in
/// Profile; a guest agrees once per app session. When the notice changes the
/// member is asked again. Declining sends a basic answer and saves nothing.
///
/// Returns true when the message was answered. The chat shows progress and
/// problems through [chatProgressProvider]; before [openChat] has opened it, a
/// problem is a snackbar. A cancelled send reports nothing.
Future<bool> sendRevoMessage(
  BuildContext context,
  WidgetRef ref,
  String value, {
  bool openChat = false,
}) async {
  final prompt = value.trim();
  final gate = ref.read(_sendGateProvider);
  if (prompt.isEmpty || gate.busy) return false;
  gate.busy = true;
  final app = ref.read(appControllerProvider.notifier);
  final repository = ref.read(appRepositoryProvider);
  final session = app.sessionGeneration;
  final account = repository.accountEmail;
  final messenger = ScaffoldMessenger.of(context);
  final progress = ref.read(chatProgressProvider.notifier);
  // A question belongs to the account it was asked from. What happens to it
  // after that account is gone is not for the next person on this phone.
  bool sameAccount() =>
      app.sessionGeneration == session && repository.accountEmail == account;
  // Whether the chat is on screen to show what happens.
  var inChat = !openChat;
  progress.clear();
  try {
    final state = ref.read(appControllerProvider);
    if (!state.isAuthenticated && state.data?.isPersonalPreview == true) {
      throw const ChatSendException(
        'account_required',
        'Create an account to let REVO discuss your personal plan.',
      );
    }
    // One retry covers a notice that changed between asking and sending.
    for (var attempt = 0; ; attempt++) {
      if (ref.read(chatConsentProvider).hasError || attempt > 0) {
        ref.invalidate(chatConsentProvider);
      }
      final consent = await _currentConsent(ref);
      if (!context.mounted) return false;
      var useAI = consent.granted;
      if (consent.external && !consent.granted) {
        final choice = await showChatConsentSheet(context, consent.disclosure);
        if (choice == null || !context.mounted) return false;
        if (choice) {
          if (!sameAccount()) {
            throw const ChatSendException(
              'account_changed',
              'Your account changed. Send again from the current account.',
            );
          }
          await ref.read(chatConsentProvider.notifier).grant();
          useAI = true;
        }
      }
      if (!context.mounted) return false;
      if (!sameAccount()) {
        throw const ChatSendException(
          'account_changed',
          'Your account changed. Send again from the current account.',
        );
      }
      if (openChat && attempt == 0) context.go('/revo');
      inChat = true;
      progress.waiting('REVO is thinking…');
      try {
        // The explicit version makes the server refuse rather than silently
        // downgrade if the notice changed after it was shown.
        await app.sendMessage(
          prompt,
          aiConsentVersion: useAI ? consent.disclosure.version : null,
          // Where the app sells more AI answers the limit is an offer;
          // elsewhere the member simply gets a basic answer.
          basicAtLimit: !ref.read(subscriptionServiceProvider).available,
          expectedSessionGeneration: session,
          onStatus: (label) {
            if (sameAccount()) progress.waiting(label);
          },
        );
        if (!sameAccount()) return false;
        progress.answered();
        // Profile shows how many AI answers are left today.
        ref.invalidate(aiPlanProvider);
        return true;
      } on ChatSendException catch (error) {
        if (error.code != 'ai_consent_changed' || attempt > 0) rethrow;
      }
    }
  } on ChatCancelledException {
    progress.clear();
    return false;
  } catch (error) {
    final message = chatErrorMessage(error);
    if (inChat && sameAccount()) {
      progress.failed(prompt, message);
    } else if (messenger.mounted &&
        (sameAccount() ||
            error is ChatSendException && error.code == 'account_changed')) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
    // A free member out of AI answers is offered REVO AI, but only where the
    // app can sell it; elsewhere the limit message above is the whole answer.
    if (error is ChatSendException &&
        error.freeLimitReached &&
        ref.read(subscriptionServiceProvider).available &&
        context.mounted) {
      ref.invalidate(aiPlanProvider);
      unawaited(showRevoAIPaywall(context, limitMessage: message));
    }
    return false;
  } finally {
    gate.busy = false;
    // However this ended, nothing is being answered any more.
    progress.settle();
  }
}

/// Loads the sharing notice while listening, so the load always completes,
/// with a ceiling so Send can never stay disabled.
Future<ChatConsentState> _currentConsent(WidgetRef ref) async {
  final subscription = ref.listenManual(chatConsentProvider, (_, _) {});
  try {
    return await ref
        .read(chatConsentProvider.future)
        .timeout(const Duration(seconds: 45));
  } on TimeoutException {
    ref.invalidate(chatConsentProvider);
    rethrow;
  } finally {
    subscription.close();
  }
}
