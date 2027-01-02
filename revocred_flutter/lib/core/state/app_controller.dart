import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../data/app_repository.dart';
import '../data/demo_seed.dart';
import '../data/onboarding_draft_store.dart';
import '../logic/demo_recommendation.dart';
import '../logic/playbook.dart';
import '../logic/friendly_error.dart';
import '../models/app_models.dart';
import '../models/chat_errors.dart';

final appConfigProvider = Provider<AppConfig>(
  (ref) => throw UnimplementedError('AppConfig must be overridden.'),
);

final appRepositoryProvider = Provider<AppRepository>(
  (ref) => throw UnimplementedError('AppRepository must be overridden.'),
);

/// The answers were saved, but the plan made from them did not load.
class PlanNotLoadedException implements Exception {
  const PlanNotLoadedException(this.cause);
  final String cause;
}

class AppState {
  const AppState({
    required this.isAuthenticated,
    required this.isLoading,
    this.data,
    this.error,
    this.actionMessage,
    this.recommendation,
    this.passwordRecovery = false,
  });

  final bool isAuthenticated;
  final bool isLoading;
  final AppData? data;
  final String? error;
  final String? actionMessage;
  final DemoRecommendation? recommendation;
  final bool passwordRecovery;

  AppState copyWith({
    bool? isAuthenticated,
    bool? isLoading,
    AppData? data,
    String? error,
    bool clearError = false,
    String? actionMessage,
    bool clearActionMessage = false,
    DemoRecommendation? recommendation,
    bool clearRecommendation = false,
    bool? passwordRecovery,
  }) => AppState(
    isAuthenticated: isAuthenticated ?? this.isAuthenticated,
    isLoading: isLoading ?? this.isLoading,
    data: data ?? this.data,
    error: clearError ? null : error ?? this.error,
    actionMessage: clearActionMessage
        ? null
        : actionMessage ?? this.actionMessage,
    recommendation: clearRecommendation
        ? null
        : recommendation ?? this.recommendation,
    passwordRecovery: passwordRecovery ?? this.passwordRecovery,
  );
}

/// Emailed links that opened the app but need explaining.
final authLinkEventsProvider = StreamProvider<AuthLinkEvent>(
  (ref) => ref.watch(appRepositoryProvider).linkEvents,
);

final appControllerProvider = NotifierProvider<AppController, AppState>(
  AppController.new,
);

class AppController extends Notifier<AppState> {
  Future<void>? _refreshing;
  int? _refreshGeneration;
  OnboardingDraftStore get draftStore => ref.read(onboardingDraftStoreProvider);
  int _sessionGeneration = 0;
  bool _signingOut = false;
  int _previews = 0;
  int get sessionGeneration => _sessionGeneration;
  AppRepository get _repository => ref.read(appRepositoryProvider);
  AppConfig get _config => ref.read(appConfigProvider);

  @override
  AppState build() {
    final authenticated = _repository.isAuthenticated;
    var accountEmail = _repository.accountEmail;
    String? userId;
    final subscription = _repository.sessionChanges.listen(
      (session) {
        final changedAccount =
            session.authenticated &&
            state.isAuthenticated &&
            ((userId != null &&
                    session.userId != null &&
                    userId != session.userId) ||
                accountEmail != _repository.accountEmail);
        accountEmail = session.authenticated ? _repository.accountEmail : null;
        userId = session.userId;
        if (changedAccount ||
            (session.authenticated && !state.isAuthenticated)) {
          _sessionGeneration++;
          unawaited(draftStore.saveAwaiting(null));
          state = AppState(
            isAuthenticated: true,
            isLoading: true,
            passwordRecovery: session.passwordRecovery,
          );
          unawaited(refresh());
          return;
        }
        if (!session.authenticated) {
          // A visitor without a session also gets this event at start. It must
          // not throw away the plan they already made.
          if (!state.isAuthenticated) return;
          _sessionGeneration++;
          unawaited(draftStore.clear());
          state = AppState(
            isAuthenticated: false,
            isLoading: false,
            data: createGuestAppData(),
            // The person did not ask for this, so say what happened.
            actionMessage: _signingOut
                ? null
                : 'You were signed out. Please sign in again.',
          );
        } else if (state.passwordRecovery != session.passwordRecovery) {
          state = state.copyWith(passwordRecovery: session.passwordRecovery);
        }
      },
      onError: (Object error, StackTrace stack) {
        // GoTrue reports retryable refreshes and failed links on this stream.
        // Neither ends a session (only its signedOut event does), and loaded
        // data stays good, so nothing is marked as failed: a dropped signal
        // must not hide parts of the app until a restart. Failed links are
        // explained through [AppRepository.linkEvents].
      },
    );
    ref.onDispose(subscription.cancel);
    return AppState(
      isAuthenticated: authenticated,
      isLoading: !_config.useMocks && authenticated,
      data: authenticated
          ? (_config.useMocks ? createDemoAppData() : null)
          : createGuestAppData(),
      passwordRecovery: _repository.isPasswordRecovery,
    );
  }

  Future<void> initialize() async {
    if (!_repository.isAuthenticated) {
      state = AppState(
        isAuthenticated: false,
        isLoading: false,
        data: createGuestAppData(),
      );
      if (!_config.useMocks && draftStore.answers != null) {
        try {
          await completeQuestionnaire(draftStore.answers!);
        } catch (_) {
          /* A saved draft can be retried from onboarding. */
        }
      }
      return;
    }
    await refresh();
  }

  DateTime? _loadedAt;

  /// Completes when a load that is running now has finished.
  Future<void> get loaded async {
    while (_refreshing != null) {
      await _refreshing;
    }
  }

  /// Loads the account again without a loading screen, for changes made on
  /// another device. Nothing happens when that fails: what is shown stays, and
  /// the next action reports a real problem.
  Future<void> catchUp({Duration after = const Duration(minutes: 2)}) async {
    final loadedAt = _loadedAt;
    bool busy() =>
        !state.isAuthenticated ||
        state.data == null ||
        state.passwordRecovery ||
        _refreshing != null ||
        _pendingChanges.isNotEmpty ||
        isSendingMessage;
    if (_config.useMocks || loadedAt == null || busy()) return;
    if (DateTime.now().difference(loadedAt) < after) return;
    final generation = _sessionGeneration;
    final before = state.data;
    try {
      final data = await _repository.loadAppData();
      // A change made meanwhile is newer than this answer.
      if (generation != _sessionGeneration ||
          busy() ||
          !identical(before, state.data)) {
        return;
      }
      _loadedAt = DateTime.now();
      state = state.copyWith(data: _withShownMessages(data));
    } catch (_) {
      /* See above. */
    }
  }

  /// Keeps the conversation on screen when only that part did not load.
  AppData _withShownMessages(AppData data) {
    final shown = state.data;
    if (data.messagesLoaded ||
        shown == null ||
        !state.isAuthenticated ||
        shown.profile.email != data.profile.email) {
      return data;
    }
    return data.copyWith(messages: shown.messages);
  }

  Future<void> refresh() {
    if (_refreshing != null && _refreshGeneration == _sessionGeneration) {
      return _refreshing!;
    }
    _refreshGeneration = _sessionGeneration;
    late final Future<void> pending;
    pending = _refresh().whenComplete(() {
      if (identical(_refreshing, pending)) _refreshing = null;
    });
    _refreshing = pending;
    return pending;
  }

  Future<void> _refresh() async {
    final generation = _sessionGeneration;
    state = state.copyWith(isLoading: true, clearError: true);
    String? notice;
    try {
      var data = await _repository.loadAppData();
      if (generation != _sessionGeneration) return;
      final local =
          draftStore.email != null &&
              draftStore.email == _repository.accountEmail?.trim().toLowerCase()
          ? draftStore.answers
          : null;
      final handoff = _repository.pendingPlan;
      final pending =
          local ??
          (handoff == null ? null : OnboardingDraftStore.parseHandoff(handoff));
      if (!_config.useMocks &&
          pending != null &&
          data.questionnaireAnswers == null) {
        try {
          await _repository.saveQuestionnaire(pending);
          if (generation != _sessionGeneration) return;
          data = await _repository.loadAppData();
        } on ApiRequestException catch (error) {
          // A plan the server will never take must not keep the member out of
          // their account; the questionnaire simply asks again.
          if (!error.isFinal) rethrow;
          notice =
              'Your saved answers could not be restored. Please answer the questions again.';
        }
        if (generation != _sessionGeneration) return;
        await draftStore.clear();
      } else if (!_config.useMocks && local != null) {
        // Answered as a visitor, then signed in to an account with a plan.
        notice =
            'We kept the plan already in your account. To change it, tap Tune your recommendation in Profile.';
        await draftStore.clear();
      }
      if (!_config.useMocks && handoff != null) {
        // Imported, or the account already had a plan. Either way it is done.
        try {
          await _repository.clearPendingPlan();
        } catch (_) {
          /* Harmless: a saved plan is never overwritten by a handoff. */
        }
        if (generation != _sessionGeneration) return;
      }
      _loadedAt = DateTime.now();
      state = state.copyWith(
        isAuthenticated: true,
        isLoading: false,
        data: _withShownMessages(data),
        clearError: true,
        actionMessage: notice,
      );
    } catch (error) {
      if (generation != _sessionGeneration) return;
      if (error is SessionExpiredException && !_repository.isAuthenticated) {
        state = AppState(
          isAuthenticated: false,
          isLoading: false,
          data: createGuestAppData(),
          error: error.toString(),
        );
        return;
      }
      state = AppState(
        isAuthenticated: state.isAuthenticated,
        isLoading: false,
        data: state.data,
        error: error.toString(),
        passwordRecovery: state.passwordRecovery,
      );
    }
  }

  Future<AuthResult> signIn(String email, String password) async {
    final boundTo = draftStore.email;
    if (!state.isAuthenticated) await draftStore.bind(email);
    final result = await _repository.signIn(email, password);
    if (result.success && _repository.isAuthenticated) {
      state = state.copyWith(isAuthenticated: true);
      await _settle();
    } else if (!result.success && !state.isAuthenticated) {
      // A mistyped address must not keep the answers.
      await draftStore.bind(boundTo, replace: true);
    }
    return result;
  }

  Future<AuthResult> signUp(
    String email,
    String password, {
    String displayName = '',
    bool notificationsOptIn = false,
  }) async {
    final trimmedName = displayName.trim();
    // The answers on this device count even when their preview could not be
    // loaded, such as after reopening the app without a connection.
    // The plan on screen is this person's, also when they signed up a moment ago
    // with a mistyped address.
    if (!state.isAuthenticated) {
      await draftStore.bind(
        email,
        replace: state.data?.isPersonalPreview ?? false,
      );
    }
    // The name is saved with the plan, so it also has to survive a reload
    // between signing up and confirming the email.
    if (trimmedName.isNotEmpty) await draftStore.saveName(trimmedName);
    final result = await _repository.signUp(
      email,
      password,
      displayName: trimmedName,
      notificationsOptIn: notificationsOptIn,
      pendingPlan:
          !state.isAuthenticated &&
              draftStore.email == email.trim().toLowerCase()
          ? draftStore.handoff
          : null,
    );
    if (result.success && _repository.isAuthenticated) {
      state = state.copyWith(isAuthenticated: true);
      await _settle();
    }
    return result;
  }

  /// Signs in with an emailed code. A recovery code opens the new-password
  /// screen through the session stream; a confirmation code loads the account.
  Future<AuthResult> verifyEmailCode(
    String email,
    String code, {
    bool recovery = false,
  }) async {
    final result = await _repository.verifyEmailCode(
      email,
      code,
      recovery: recovery,
    );
    if (!recovery && result.success && _repository.isAuthenticated) {
      state = state.copyWith(isAuthenticated: true);
      await _settle();
    }
    return result;
  }

  /// Loads the signed-in account and waits until that load is current. The
  /// sign-in also arrives on the session stream, which can start a newer load
  /// (importing a pending plan) and supersede the one started here. Callers
  /// route on the result, so they must not read the superseded, empty state.
  Future<void> _settle() async {
    unawaited(draftStore.saveAwaiting(null));
    await refresh();
    for (
      var attempt = 0;
      attempt < 3 && state.isAuthenticated && state.isLoading;
      attempt++
    ) {
      await refresh();
    }
  }

  /// Deletes the account and says so. The session also ends by itself on the
  /// way, which must not read as an ordinary or unexpected sign-out.
  Future<void> deleteAccount(String password) async {
    _signingOut = true;
    try {
      await _repository.deleteAccount(password);
    } finally {
      _signingOut = false;
    }
    await signOut(message: 'Your account was deleted.');
  }

  Future<void> signOut({String message = 'Signed out.'}) async {
    final generation = ++_sessionGeneration;
    _signingOut = true;
    try {
      await _repository.signOut();
    } finally {
      _signingOut = false;
    }
    if (generation != _sessionGeneration && state.isAuthenticated) return;
    await draftStore.clear();
    if (generation != _sessionGeneration && state.isAuthenticated) return;
    if (_config.useMocks) {
      state = AppState(
        isAuthenticated: true,
        isLoading: false,
        data: await _repository.loadAppData(),
        actionMessage: 'Demo session reset locally.',
      );
    } else {
      state = AppState(
        isAuthenticated: false,
        isLoading: false,
        data: createGuestAppData(),
        actionMessage: message,
      );
    }
  }

  Future<void> finishPasswordRecovery(String password) async {
    final generation = _sessionGeneration;
    await _repository.updatePassword(password);
    if (generation != _sessionGeneration) return;
    state = state.copyWith(passwordRecovery: false);
    await refresh();
  }

  /// Changes still being saved, by what they change. A second tap joins the
  /// first one instead of sending the same change again.
  final _pendingChanges = <String, Future<Object?>>{};

  Future<T> _once<T>(String key, Future<T> Function() change) {
    final scoped = '$_sessionGeneration:$key';
    final running = _pendingChanges[scoped];
    if (running != null) return running as Future<T>;
    // A block, not an arrow: returning the removed future would wait on itself.
    final future = change().whenComplete(() {
      _pendingChanges.remove(scoped);
    });
    _pendingChanges[scoped] = future;
    return future;
  }

  /// Saves one wallet change and loads the account again. Resolves to false,
  /// with the reason in [AppState.error], when the change was not saved.
  /// [alreadyDone] recognizes a refusal that means the wallet already looks as
  /// asked, for example after an answer was lost on the way.
  Future<bool> _changeWallet(
    String key, {
    required Future<void> Function() send,
    required String done,
    required String failed,
    bool Function(ApiRequestException error)? alreadyDone,
  }) => _once(key, () async {
    final generation = _sessionGeneration;
    try {
      try {
        await send();
      } on ApiRequestException catch (error) {
        if (!(alreadyDone?.call(error) ?? false)) rethrow;
      }
      if (generation != _sessionGeneration) return false;
      // A load that started before the change would bring back the old wallet.
      if (_refreshing case final running?
          when _refreshGeneration == generation) {
        await running;
        if (generation != _sessionGeneration) return false;
      }
      await refresh();
      if (generation != _sessionGeneration) return false;
      final problem = state.error;
      state = state.copyWith(
        actionMessage: problem == null
            ? done
            : '$done The app could not refresh yet. ${friendlyError(problem)}',
      );
      return true;
    } catch (error) {
      if (generation != _sessionGeneration) return false;
      state = state.copyWith(error: '$failed ${friendlyError(error)}');
      return false;
    }
  });

  Future<bool> addCard(String cardId) => _changeWallet(
    'add:$cardId',
    send: () => _repository.addCard(cardId),
    done: 'Card added to your wallet.',
    failed: 'Could not add this card.',
    alreadyDone: (error) => error.code == 'wallet_card_exists',
  );

  Future<bool> addCustomCard(CustomCardDraft card) => _changeWallet(
    'custom:${card.issuer}|${card.name}',
    send: () => _repository.addCustomCard(card),
    done: '${card.name} added to your wallet.',
    failed: 'Could not add this card.',
  );

  /// Saves a card typed in by hand. Returns what to fix, or null when saved.
  Future<String?> saveCustomCard(CustomCardDraft card) async {
    if (await addCustomCard(card)) return null;
    return state.error ?? 'Could not add this card.';
  }

  /// Called once a confirmation has been shown, so the same message can show
  /// again for a later action.
  void clearActionMessage() {
    if (state.actionMessage != null) {
      state = state.copyWith(clearActionMessage: true);
    }
  }

  Future<bool> removeCard(String walletCardId) => _changeWallet(
    'remove:$walletCardId',
    send: () => _repository.removeCard(walletCardId),
    done: 'Card removed from your wallet.',
    failed: 'Could not remove this card.',
    alreadyDone: (error) => error.status == 404,
  );

  VoidCallback? _cancelPendingMessage;

  /// A question whose answer never arrived. The server may have answered it
  /// all the same, so the next send of the same words asks for that first.
  ({String prompt, int session})? _unanswered;

  /// Whether a REVO message is waiting for its reply.
  bool get isSendingMessage => _cancelPendingMessage != null;

  /// Aborts the in-flight REVO message; [sendMessage] then throws
  /// [ChatCancelledException] and nothing is kept.
  void cancelPendingMessage() => _cancelPendingMessage?.call();

  /// Sends a REVO message. The prompt shows immediately; on success it is
  /// replaced by the server's copy and followed by the reply. On any failure
  /// or cancel it is removed again, so a retry never duplicates it. Errors are
  /// rethrown for the caller to show; they never set the global [AppState.error].
  Future<void> sendMessage(
    String prompt, {
    String? aiConsentVersion,
    bool basicAtLimit = false,
    int? expectedSessionGeneration,
    ValueChanged<String>? onStatus,
  }) async {
    if (expectedSessionGeneration != null &&
        expectedSessionGeneration != _sessionGeneration) {
      throw const SessionExpiredException();
    }
    if (!state.isAuthenticated && state.data?.isPersonalPreview == true) {
      throw const ChatSendException(
        'account_required',
        'Create an account to let REVO discuss your personal plan.',
      );
    }
    if (isSendingMessage) {
      throw const ChatSendException(
        'busy',
        'REVO is still answering your last message.',
      );
    }
    final generation = _sessionGeneration;
    final data = state.data;
    if (data == null) return;
    final userMessage = ChatMessage(
      id: 'user-${DateTime.now().microsecondsSinceEpoch}',
      role: MessageRole.user,
      content: prompt,
      createdAt: DateTime.now(),
    );
    state = state.copyWith(
      data: data.copyWith(messages: [...data.messages, userMessage]),
    );
    final retryAfter =
        _unanswered == (prompt: prompt, session: generation) &&
            state.isAuthenticated
        ? data.messages.lastOrNull?.id ?? ''
        : null;
    final done = Completer<ChatDoneEvent>();
    void fail(Object error, [StackTrace? stack]) {
      if (!done.isCompleted) done.completeError(error, stack);
    }

    final subscription = _repository
        .streamMessage(
          prompt,
          aiConsentVersion: aiConsentVersion,
          basicAtLimit: basicAtLimit,
          retryAfter: retryAfter,
        )
        .listen(
          (event) {
            switch (event) {
              case ChatStatusEvent(:final label):
                if (!done.isCompleted) onStatus?.call(label);
              case ChatDoneEvent():
                if (!done.isCompleted) done.complete(event);
            }
          },
          onError: fail,
          onDone: () => fail(
            const ChatSendException(
              'incomplete_response',
              'REVO stopped before finishing. Please try again.',
            ),
          ),
          cancelOnError: true,
        );
    _cancelPendingMessage = () => fail(const ChatCancelledException());
    try {
      final result = await done.future;
      if (generation != _sessionGeneration) return;
      _unanswered = null;
      final current = state.data;
      if (current != null) {
        state = state.copyWith(
          data: current.copyWith(
            messages: [
              for (final message in current.messages)
                if (message.id == userMessage.id)
                  result.user ?? message
                else
                  message,
              result.reply,
            ],
          ),
        );
      }
    } catch (error) {
      if (generation == _sessionGeneration) {
        _unanswered = (prompt: prompt, session: generation);
        final current = state.data;
        if (current != null) {
          state = state.copyWith(
            data: current.copyWith(
              messages: current.messages
                  .where((message) => message.id != userMessage.id)
                  .toList(),
            ),
          );
        }
        if (error is ChatCancelledException && state.isAuthenticated) {
          // A closed connection alone does not end the answer, because that is
          // also what a locked phone looks like. Waiting here keeps a late
          // Stop from ending the next question.
          try {
            await _repository.stopMessage().timeout(const Duration(seconds: 3));
          } catch (_) {
            /* At worst the answer is saved. */
          }
        }
      }
      rethrow;
    } finally {
      _cancelPendingMessage = null;
      // Cancelling also aborts a request that is still running.
      unawaited(subscription.cancel());
    }
  }

  /// Deletes the conversation on the server, then locally.
  Future<void> clearChat() async {
    final generation = _sessionGeneration;
    await _repository.clearChatHistory();
    if (generation != _sessionGeneration) return;
    final data = state.data;
    if (data != null) {
      state = state.copyWith(data: data.copyWith(messages: const []));
    }
  }

  /// Records thumbs up/down (with an optional reason) on a REVO reply.
  Future<void> rateMessage(String messageId, String rating, {String? reason}) =>
      _repository.sendChatFeedback(messageId, rating: rating, reason: reason);

  Future<void> prepareQuestionnaire() async {
    if (_config.useMocks) return;
    final generation = _sessionGeneration;
    // Answers start from the saved account. An old copy would bring back a
    // card or name that was changed on another device.
    await catchUp(after: const Duration(seconds: 15));
    if (generation != _sessionGeneration) return;
    final catalog = await _repository.loadCatalog();
    if (generation != _sessionGeneration) return;
    state = state.copyWith(data: state.data?.copyWith(catalog: catalog));
  }

  Future<void> clearGuestPreview() async {
    if (state.isAuthenticated) return;
    _sessionGeneration++;
    await draftStore.clear();
    state = AppState(
      isAuthenticated: false,
      isLoading: false,
      data: createGuestAppData(),
    );
  }

  Future<DemoRecommendation?> completeQuestionnaire(
    QuestionnaireAnswers answers,
  ) async {
    final generation = _sessionGeneration;
    if (!_config.useMocks && !state.isAuthenticated) {
      final request = ++_previews;
      final preview = await _repository.previewQuestionnaire(answers);
      if (generation != _sessionGeneration) {
        throw const SessionExpiredException();
      }
      // A slow restore of the saved plan must not replace newer answers.
      if (request != _previews) return null;
      // Someone else answering on this device starts their own plan; it must
      // not end up in the account the first person is still confirming.
      String? firstName(QuestionnaireAnswers? given) =>
          given?.displayName.trim().toLowerCase().split(' ').first;
      final samePerson = firstName(draftStore.answers) == firstName(answers);
      await draftStore.save(
        answers,
        email: samePerson ? draftStore.email : null,
      );
      state = state.copyWith(
        data: preview,
        clearError: true,
        clearRecommendation: true,
        actionMessage:
            'Your personal preview is ready. Create an account to save it.',
      );
      return null;
    }
    final recommendation = _config.useMocks
        ? computeDemoRecommendation(answers)
        : await _repository.saveQuestionnaire(answers);
    if (generation != _sessionGeneration) throw const SessionExpiredException();
    if (!_config.useMocks) {
      await refresh();
      if (state.error != null) {
        throw PlanNotLoadedException(state.error!);
      }
    }
    if (generation != _sessionGeneration) throw const SessionExpiredException();
    final current = state.data;
    final recommendationJson = answers.toRecommendationJson();
    final plan = StrategyPlan.fromAnswers(answers);
    state = state.copyWith(
      data: current?.copyWith(
        questionnaireAnswers: answers,
        wallet: _config.useMocks
            ? current.catalog
                  .where((card) => answers.existingCardIds.contains(card.id))
                  .map((card) => card.copyWith(isActive: true))
                  .toList()
            : current.wallet,
        monthlySpend: answers.monthlySpend,
        strategyPlan: _config.useMocks ? plan : current.strategyPlan,
        playbook: _config.useMocks
            ? buildPlaybook(
                code: plan.code,
                walletNames: current.catalog
                    .where((card) => answers.existingCardIds.contains(card.id))
                    .map((card) => card.name)
                    .toList(),
                monthlySpend: answers.monthlySpend,
              )
            : current.playbook,
        strategyPreferences: _config.useMocks
            ? StrategyPreferences.fromApiJson(recommendationJson)
            : current.strategyPreferences,
      ),
      recommendation: recommendation,
      clearRecommendation: recommendation == null,
      actionMessage: _config.useMocks
          ? 'Demo recommendation calculated locally. Answers were not sent.'
          : 'Your plan is ready.',
    );
    return recommendation;
  }

  Future<void> updateDisplayName(String name) =>
      _once('name', () => _updateDisplayName(name));

  Future<void> _updateDisplayName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw StateError('Enter a name.');
    final generation = _sessionGeneration;
    try {
      await _repository.updateDisplayName(trimmed);
      if (generation != _sessionGeneration) return;
      // Load directly instead of refresh(): refresh() joins an in-flight
      // refresh, which would silently drop this change during startup.
      final data = await _repository.loadAppData();
      if (generation != _sessionGeneration) return;
      state = state.copyWith(
        data: data,
        isLoading: false,
        clearError: true,
        actionMessage: 'Name updated.',
      );
    } catch (error) {
      if (generation != _sessionGeneration) rethrow;
      state = state.copyWith(
        error: 'Could not update your name. ${friendlyError(error)}',
      );
      rethrow;
    }
  }

  Future<void> switchStrategy(String code) async {
    final generation = _sessionGeneration;
    await _repository.switchStrategy(code);
    if (generation != _sessionGeneration) return;
    if (_config.useMocks) {
      final data = await _repository.loadAppData();
      if (generation != _sessionGeneration) return;
      state = state.copyWith(
        isAuthenticated: true,
        isLoading: false,
        data: data,
        actionMessage: 'Switched to $code.',
      );
      return;
    }
    await refresh();
  }

  void clearMessages() {
    state = state.copyWith(clearError: true, clearActionMessage: true);
  }

  bool get emailNotificationsOptIn => _repository.emailNotificationsOptIn;

  Future<bool> updateEmailNotificationsOptIn(bool enabled) async {
    return _repository.updateEmailNotificationsOptIn(enabled);
  }

  Future<ReminderFeed> refreshReminders() async {
    final generation = _sessionGeneration;
    final feed = await _repository.loadReminders();
    if (generation == _sessionGeneration && state.data != null) {
      state = state.copyWith(data: state.data!.copyWith(reminders: feed));
    }
    return feed;
  }

  Future<ReminderFeed> updateReminderState(
    String key, {
    required String status,
    int? snoozeDays,
  }) async {
    final generation = _sessionGeneration;
    final feed = await _repository.updateReminderState(
      key,
      status: status,
      snoozeDays: snoozeDays,
    );
    if (generation == _sessionGeneration && state.data != null) {
      state = state.copyWith(data: state.data!.copyWith(reminders: feed));
    }
    return feed;
  }

  Future<void> updateWalletRenewalMonth(
    String walletCardId,
    int? renewalMonth,
  ) async {
    final generation = _sessionGeneration;
    await _repository.updateWalletRenewalMonth(walletCardId, renewalMonth);
    if (generation != _sessionGeneration) return;
    final data = await _repository.loadAppData();
    if (generation != _sessionGeneration) return;
    state = state.copyWith(
      data: data,
      isLoading: false,
      clearError: true,
      actionMessage: renewalMonth == null
          ? 'Fee month cleared.'
          : 'Fee month saved.',
    );
  }
}
