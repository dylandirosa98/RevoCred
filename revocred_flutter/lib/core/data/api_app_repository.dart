import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../logic/auth_error.dart';
import '../logic/client_error.dart';
import '../models/ai_plan.dart';
import '../models/app_models.dart';
import '../models/chat_disclosure.dart';
import '../models/chat_errors.dart';
import '../models/explore_rewards.dart';
import 'app_repository.dart';
import 'auth_link.dart';
import 'explore_rewards_asset.dart';

class ApiAppRepository implements AppRepository, AIPlanSource {
  ApiAppRepository({
    required this.baseUrl,
    required SupabaseClient? supabaseClient,
    http.Client? httpClient,
    String? Function()? accessTokenProvider,
    String? Function()? emailProvider,
    this.authRedirectUrl,
    this.authLinks,
  }) : _supabase = supabaseClient,
       _http = httpClient ?? http.Client(),
       _accessTokenProvider =
           accessTokenProvider ??
           (() => supabaseClient?.auth.currentSession?.accessToken),
       _emailProvider =
           emailProvider ?? (() => supabaseClient?.auth.currentUser?.email);

  final String baseUrl;
  final String? authRedirectUrl;

  /// The links that open the app, when the platform delivers any.
  final AuthLinkInbox? authLinks;
  final SupabaseClient? _supabase;
  final http.Client _http;
  final String? Function() _accessTokenProvider;
  final String? Function() _emailProvider;
  DateTime? _lastErrorReport;

  /// Tells the server that the app hit an error: its type and the place in our
  /// own code, never the message, which could contain something typed.
  Future<void> reportClientError(
    String kind, {
    Object? error,
    StackTrace? stack,
  }) async {
    if (!isAuthenticated) return;
    final now = DateTime.now();
    if (_lastErrorReport != null &&
        now.difference(_lastErrorReport!) < const Duration(minutes: 1)) {
      return;
    }
    _lastErrorReport = now;
    try {
      await _request(
        'POST',
        '/v1/client-errors',
        body: {
          'kind': kind,
          'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
          if (error != null) 'type': clientErrorType(error),
          'place': ?clientErrorPlace(stack),
        },
      );
    } catch (_) {
      /* Reporting must never break the app. */
    }
  }

  bool _passwordRecovery = false;
  int _authGeneration = 0;

  @override
  bool get isPasswordRecovery => isAuthenticated && _passwordRecovery;
  @override
  Stream<AccountSession> get sessionChanges =>
      _supabase?.auth.onAuthStateChange
          .map((state) {
            if (state.event == AuthChangeEvent.passwordRecovery) {
              _passwordRecovery = true;
            }
            if (state.event == AuthChangeEvent.signedOut ||
                state.event == AuthChangeEvent.signedIn) {
              _passwordRecovery = false;
            }
            if (state.event == AuthChangeEvent.signedIn ||
                state.event == AuthChangeEvent.passwordRecovery) {
              authLinks?.succeeded();
            }
            return AccountSession(
              authenticated: state.session != null,
              userId: state.session?.user.id,
              passwordRecovery: _passwordRecovery,
            );
          })
          .handleError((Object error, StackTrace stack) {
            authLinks?.failed(error);
            Error.throwWithStackTrace(error, stack);
          }) ??
      const Stream.empty();
  @override
  Stream<AuthLinkEvent> get linkEvents =>
      authLinks?.events ?? const Stream.empty();

  SupabaseClient get _authClient =>
      _supabase ?? (throw StateError('Authentication is not configured.'));
  @override
  Future<void> requestPasswordReset(String email) =>
      _authClient.auth.resetPasswordForEmail(
        email,
        redirectTo: authRedirectUrl == null
            ? null
            : Uri.parse(authRedirectUrl!)
                  .replace(
                    queryParameters: {
                      ...Uri.parse(authRedirectUrl!).queryParameters,
                      'recovery': 'true',
                    },
                  )
                  .toString(),
      );
  @override
  Future<void> resendVerification(String email) async =>
      _authClient.auth.resend(
        type: OtpType.signup,
        email: email,
        emailRedirectTo: authRedirectUrl,
      );
  @override
  Future<AuthResult> verifyEmailCode(
    String email,
    String code, {
    bool recovery = false,
  }) async {
    if (_supabase == null) return _configurationError();
    final generation = ++_authGeneration;
    try {
      final result = await _supabase.auth.verifyOTP(
        email: email,
        token: code,
        type: recovery ? OtpType.recovery : OtpType.signup,
      );
      if (generation != _authGeneration) {
        await _discardStaleAuth(result);
        return const AuthResult(
          success: false,
          message: 'Sign-in cancelled. Please try again.',
        );
      }
      return const AuthResult(success: true);
    } on AuthException catch (error) {
      return AuthResult(success: false, message: friendlyAuthError(error));
    }
  }

  @override
  Future<void> updatePassword(String password) async {
    await _authClient.auth.updateUser(UserAttributes(password: password));
    _passwordRecovery = false;
  }

  @override
  Future<void> updateEmail(String email) async => _authClient.auth.updateUser(
    UserAttributes(email: email),
    emailRedirectTo: authRedirectUrl,
  );
  @override
  bool get emailNotificationsOptIn =>
      _supabase
          ?.auth
          .currentUser
          ?.userMetadata?['email_notifications_opt_in'] ==
      true;
  @override
  Future<bool> updateEmailNotificationsOptIn(bool enabled) async {
    final response = await _authClient.auth.updateUser(
      UserAttributes(
        data: {
          'email_notifications_opt_in': enabled,
          'notification_preference_recorded_at': DateTime.now()
              .toUtc()
              .toIso8601String(),
        },
      ),
    );
    final saved = response.user?.userMetadata?['email_notifications_opt_in'];
    return saved is bool ? saved : enabled;
  }

  @override
  Future<String> exportAccount() async => const JsonEncoder.withIndent(
    '  ',
  ).convert(await _request('GET', '/v1/account/export'));
  @override
  Future<void> deleteAccount(String password) async {
    final email = _emailProvider();
    if (email == null) throw const SessionExpiredException();
    await _authClient.auth.signInWithPassword(email: email, password: password);
    await _request('DELETE', '/v1/account');
    await _authClient.auth.signOut(scope: SignOutScope.local);
  }

  @override
  bool get isAuthenticated => _supabase?.auth.currentSession != null;
  @override
  String? get accountEmail => _emailProvider();

  @override
  Future<List<CreditCard>> loadCatalog() async {
    final json = await _request('GET', '/v1/public/cards', anonymous: true);
    return (json['data'] as List)
        .map(
          (item) =>
              CreditCard.fromApiJson((item as Map).cast<String, dynamic>()),
        )
        .toList();
  }

  @override
  Future<List<ReferenceCard>> searchCardIndex(String query) async {
    final uri =
        Uri.parse(
          '${baseUrl.replaceFirst(RegExp(r'/$'), '')}/v1/public/card-index',
        ).replace(
          queryParameters: {
            if (query.trim().isNotEmpty) 'q': query.trim(),
            'limit': '$cardIndexLimit',
          },
        );
    final json = await _request(
      'GET',
      uri.toString(),
      absolute: true,
      anonymous: true,
    );
    return (json['data'] as List)
        .map(
          (item) =>
              ReferenceCard.fromJson((item as Map).cast<String, dynamic>()),
        )
        .toList();
  }

  @override
  Future<AppData> previewQuestionnaire(QuestionnaireAnswers answers) async {
    final json = await _request(
      'POST',
      '/v1/public/plan',
      anonymous: true,
      body: answers.toRecommendationJson(),
    );
    return AppData.fromApiJson(
      (json['data'] as Map).cast<String, dynamic>(),
      messages: const [],
      email: '',
    ).copyWith(isPersonalPreview: true);
  }

  @override
  Future<AuthResult> signIn(String email, String password) async {
    if (_supabase == null) return _configurationError();
    final generation = ++_authGeneration;
    try {
      final result = await _supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );
      if (generation != _authGeneration) {
        await _discardStaleAuth(result);
        return const AuthResult(
          success: false,
          message: 'Sign-in cancelled. Please try again.',
        );
      }
      return const AuthResult(success: true);
    } on AuthException catch (error) {
      return AuthResult(
        success: false,
        message: friendlyAuthError(error),
        needsVerification: error.code == 'email_not_confirmed',
      );
    }
  }

  @override
  Future<AuthResult> signUp(
    String email,
    String password, {
    String displayName = '',
    bool notificationsOptIn = false,
    Map<String, dynamic>? pendingPlan,
  }) async {
    if (_supabase == null) return _configurationError();
    final generation = ++_authGeneration;
    try {
      final result = await _supabase.auth.signUp(
        email: email,
        password: password,
        emailRedirectTo: authRedirectUrl,
        data: {
          'display_name': displayName.trim(),
          'email_notifications_opt_in': notificationsOptIn,
          'notification_preference_recorded_at': DateTime.now()
              .toUtc()
              .toIso8601String(),
          // The guest questionnaire travels with the account, so confirming the
          // email in another browser or on another device keeps the plan.
          'pending_plan': ?pendingPlan,
        },
      );
      if (generation != _authGeneration) {
        await _discardStaleAuth(result);
        return const AuthResult(
          success: false,
          message: 'Sign-up cancelled. Please sign in to continue.',
        );
      }
      if (result.session != null &&
          result.session?.accessToken == _accessTokenProvider() &&
          displayName.trim().isNotEmpty) {
        // Sign-up collects the name, so persist it as soon as there is a
        // session to authenticate the write with.
        try {
          await _request(
            'PUT',
            '/v1/profile/display-name',
            body: {'display_name': displayName.trim()},
          );
        } catch (_) {
          // Auth already created the account. The name is also in Supabase
          // metadata; an optional API write must not invite another signup.
        }
      }
      return AuthResult(
        success: true,
        message: result.session == null
            ? 'Check your email to confirm the account.'
            : 'Account created.',
        // The server keeps the first password of an unconfirmed account.
        startedBefore:
            result.session == null &&
            DateTime.now().difference(
                  DateTime.tryParse(result.user?.createdAt ?? '') ??
                      DateTime.now(),
                ) >
                const Duration(minutes: 5),
      );
    } on AuthException catch (error) {
      if (error.code == 'user_already_exists' || error.code == 'email_exists') {
        // Match GoTrue's obfuscated duplicate signup response. Never turn its
        // privacy-preserving flow into an account-enumeration message.
        return const AuthResult(
          success: true,
          message: 'Check your email to confirm your account.',
        );
      }
      return AuthResult(success: false, message: friendlyAuthError(error));
    }
  }

  @override
  Map<String, dynamic>? get pendingPlan {
    final plan = _supabase?.auth.currentUser?.userMetadata?['pending_plan'];
    return plan is Map ? plan.cast<String, dynamic>() : null;
  }

  @override
  Future<void> clearPendingPlan() async {
    if (pendingPlan == null) return;
    await _authClient.auth.updateUser(
      UserAttributes(data: {'pending_plan': null}),
    );
  }

  Future<void> _discardStaleAuth(AuthResponse result) async {
    if (result.session != null &&
        result.session?.accessToken ==
            _supabase?.auth.currentSession?.accessToken) {
      await _signOutLocal();
    }
  }

  @override
  Future<void> signOut() async {
    _authGeneration++;
    await _signOutLocal();
  }

  Future<void> _signOutLocal() async {
    try {
      await _supabase?.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // GoTrue clears the local session before revoking it over the network.
      // A failed remote revoke must not strand the app on a private screen.
      if (_supabase?.auth.currentSession != null) rethrow;
    }
  }

  @override
  Future<AppData> loadAppData() async {
    final responses = await Future.wait([
      _request('GET', '/v1/bootstrap'),
      // The plan and wallet still open when only the conversation is down.
      _request('GET', '/v1/chat/messages?limit=100').onError((
        ApiRequestException error,
        _,
      ) {
        if (error.status < 500) throw error;
        return const <String, dynamic>{};
      }),
    ]);
    final json = responses[0];
    final payload = json['data'] is Map ? json['data'] as Map : json;
    final messagesPayload = responses[1]['data'];
    return AppData.fromApiJson(
      payload.cast<String, dynamic>(),
      messages: messagesPayload is List ? messagesPayload : const [],
      messagesLoaded: messagesPayload is List,
      email: _emailProvider() ?? '',
      // Supabase stores the name at account creation. Use it only when the API
      // profile has no name yet, such as during the first post-sign-up refresh.
      displayNameFallback:
          _supabase?.auth.currentUser?.userMetadata?['display_name']
              ?.toString() ??
          '',
    );
  }

  @override
  Future<PurchaseGuide> loadPurchaseGuide({
    String travelMode = 'general',
    bool capsAvailable = true,
  }) async {
    final query = Uri(
      queryParameters: {
        'travel_mode': travelMode,
        'caps_available': '$capsAvailable',
      },
    ).query;
    final response = await _request('GET', '/v1/purchase-guide?$query');
    return PurchaseGuide.fromJson(
      (response['data'] as Map).cast<String, dynamic>(),
    );
  }

  @override
  Future<void> addCard(String cardId) async {
    await _request(
      'POST',
      '/v1/wallet',
      body: {'catalog_card_id': cardId, 'nickname': '', 'status': 'active'},
    );
  }

  @override
  Future<void> addCustomCard(CustomCardDraft card) async {
    await _request(
      'POST',
      '/v1/wallet/custom',
      body: {
        'name': card.name,
        'issuer': card.issuer,
        'network': card.network,
        'annual_fee_cents': card.annualFeeDollars * 100,
        'reward_rates': card.rates,
        'transferable_points': card.transferablePoints,
        'best_use': card.bestUse,
        'benefits': [
          card.termsUnknown
              ? 'No earn rates entered, so it is left out of your score.'
              : 'Uses the earn rates you entered.',
        ],
        'terms_unknown': card.termsUnknown,
      },
    );
  }

  @override
  Future<void> removeCard(String walletCardId) async {
    await _request(
      'DELETE',
      '/v1/wallet',
      body: {'wallet_card_id': walletCardId},
    );
  }

  @override
  Future<void> updateWalletRenewalMonth(
    String walletCardId,
    int? renewalMonth,
  ) async {
    await _request(
      'PUT',
      '/v1/wallet/${Uri.encodeComponent(walletCardId)}/renewal-month',
      body: {'renewal_month': renewalMonth},
    );
  }

  @override
  Future<ReminderFeed> loadReminders() async {
    final json = await _request('GET', '/v1/reminders');
    final data = json['data'];
    if (data is! Map) {
      throw const FormatException('Invalid reminders response.');
    }
    return ReminderFeed.fromJson(data.cast<String, dynamic>());
  }

  @override
  Future<ReminderFeed> updateReminderState(
    String key, {
    required String status,
    int? snoozeDays,
  }) async {
    final json = await _request(
      'PUT',
      '/v1/reminders/${Uri.encodeComponent(key)}',
      body: {'status': status, 'snooze_days': ?snoozeDays},
    );
    final data = json['data'];
    if (data is! Map) {
      throw const FormatException('Invalid reminders response.');
    }
    return ReminderFeed.fromJson(data.cast<String, dynamic>());
  }

  @override
  Future<ChatDisclosure> loadChatDisclosure() async {
    final json = await _request(
      'GET',
      '/v1/public/chat-disclosure',
      anonymous: true,
    );
    final data = json['data'];
    if (data is! Map) {
      throw const FormatException('AI sharing notice is unavailable.');
    }
    return ChatDisclosure.fromJson(data.cast<String, dynamic>());
  }

  @override
  Future<ExploreRewards> loadExploreRewards() async {
    try {
      final json = await _request(
        'GET',
        '/v1/public/explore-rewards',
        anonymous: true,
      );
      final data = json['data'];
      if (data is Map) {
        return ExploreRewards.fromJson(data.cast<String, dynamic>());
      }
    } on SessionExpiredException {
      rethrow;
    } catch (_) {
      // Examples are not personal data; the bundled copy keeps the screen
      // usable offline or against an older API.
    }
    return loadBundledExploreRewards();
  }

  @override
  Future<ChatMessage> sendMessage(
    String prompt, {
    String? aiConsentVersion,
  }) async {
    final json = await _request(
      'POST',
      _accessTokenProvider() == null
          ? '/v1/public/explain'
          : '/v1/chat/messages',
      body: {'content': prompt, 'ai_consent_version': ?aiConsentVersion},
      anonymous: _accessTokenProvider() == null,
      // The server allows chat 45 seconds, so wait a little longer than that.
      timeout: const Duration(seconds: 55),
    );
    final payload = json['data'];
    if (payload is! List || payload.isEmpty) {
      throw const FormatException('Chat API returned no messages.');
    }
    final assistant = payload.last;
    return ChatMessage.fromJson((assistant as Map).cast<String, dynamic>());
  }

  /// Streams progress as server-sent events; an older server or a buffering
  /// browser client answers with plain JSON, which is handled the same way.
  @override
  Stream<ChatStreamEvent> streamMessage(
    String prompt, {
    String? aiConsentVersion,
    bool basicAtLimit = false,
    String? retryAfter,
  }) {
    final abort = Completer<void>();
    void cancel() {
      if (!abort.isCompleted) abort.complete();
    }

    final events = StreamController<ChatStreamEvent>(onCancel: cancel);
    Future<void> run() async {
      Future<http.StreamedResponse> send(String? token) {
        final request = http.AbortableRequest(
          'POST',
          _chatUri(token == null ? '/v1/public/explain' : '/v1/chat/messages'),
          abortTrigger: abort.future,
        );
        request.headers.addAll({
          'Authorization': ?(token == null ? null : 'Bearer $token'),
          'Accept': 'text/event-stream, application/json',
          'Content-Type': 'application/json',
        });
        request.body = jsonEncode({
          'content': prompt,
          'ai_consent_version': ?aiConsentVersion,
          if (basicAtLimit) 'basic_at_limit': true,
          'retry_after': ?retryAfter,
          // This app stops an answer with stopMessage, so a broken connection
          // alone must not end it.
          'keep_answer': true,
        });
        // The server answers within 45 seconds; keep-alives arrive every 10.
        return _http.send(request).timeout(const Duration(seconds: 55));
      }

      final response = await _sendAuthorized(
        _accessTokenProvider(),
        send,
        (response) => response.statusCode,
      );
      final type = response.headers['content-type'] ?? '';
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          type.startsWith('text/event-stream')) {
        final lines = response.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .timeout(const Duration(seconds: 30));
        await for (final event in parseChatEvents(lines)) {
          if (events.isClosed) return;
          events.add(event);
        }
        return;
      }
      final body = await response.stream.bytesToString().timeout(
        const Duration(seconds: 55),
      );
      Object? json;
      try {
        json = body.isEmpty ? null : jsonDecode(body);
      } on FormatException {
        json = null;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw chatErrorFromJson(json, response.statusCode);
      }
      events.add(ChatDoneEvent.fromEnvelope(json));
    }

    run()
        .catchError((Object error, StackTrace stack) {
          // A cancelled request has no listener left to tell.
          if (!abort.isCompleted && !events.isClosed) {
            events.addError(
              error is TimeoutException
                  ? const ChatSendException(
                      'timeout',
                      'REVO took too long to respond. Please try again.',
                    )
                  : error,
              stack,
            );
          }
        })
        .whenComplete(() {
          if (!events.isClosed) events.close();
        });
    return events.stream;
  }

  @override
  Future<ChatConsentStatus> loadChatConsent() async =>
      ChatConsentStatus.fromJson(await _chatRequest('GET', '/v1/chat/consent'));

  @override
  Future<ChatConsentStatus> grantChatConsent(String version) async =>
      ChatConsentStatus.fromJson(
        await _chatRequest('PUT', '/v1/chat/consent', {'version': version}),
      );

  @override
  Future<void> revokeChatConsent() async {
    await _chatRequest('DELETE', '/v1/chat/consent');
  }

  @override
  Future<void> stopMessage() async {
    await _chatRequest('DELETE', '/v1/chat/messages/pending');
  }

  @override
  Future<void> clearChatHistory() async {
    await _chatRequest('DELETE', '/v1/chat/messages');
  }

  @override
  Future<void> sendChatFeedback(
    String messageId, {
    required String rating,
    String? reason,
  }) async {
    final trimmed = reason?.trim();
    await _chatRequest(
      'POST',
      '/v1/chat/messages/${Uri.encodeComponent(messageId)}/feedback',
      {
        'rating': rating,
        if (trimmed != null && trimmed.isNotEmpty) 'reason': trimmed,
      },
    );
  }

  Uri _chatUri(String path) {
    if (baseUrl.trim().isEmpty) {
      throw StateError('Real mode requires REVOCRED_API_URL.');
    }
    return Uri.parse('${baseUrl.replaceFirst(RegExp(r'/$'), '')}$path');
  }

  /// Signed-in chat calls whose error codes the UI acts on, so failures are
  /// [ChatSendException]s rather than plain messages.
  Future<Object?> _chatRequest(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final token = _accessTokenProvider();
    if (token == null) {
      throw const ChatSendException(
        'account_required',
        'Create an account to let REVO discuss your personal plan.',
      );
    }
    Future<http.Response> send(String? token) async {
      final request = http.Request(method, _chatUri(path))
        ..headers.addAll({
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
          if (body != null) 'Content-Type': 'application/json',
        });
      if (body != null) request.body = jsonEncode(body);
      return http.Response.fromStream(
        await _http.send(request).timeout(const Duration(seconds: 20)),
      );
    }

    final response = await _sendAuthorized(
      token,
      send,
      (response) => response.statusCode,
    );
    Object? json;
    try {
      json = response.body.isEmpty ? null : jsonDecode(response.body);
    } on FormatException {
      json = null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw chatErrorFromJson(json, response.statusCode);
    }
    return json;
  }

  @override
  Future<DemoRecommendation?> saveQuestionnaire(
    QuestionnaireAnswers answers,
  ) async {
    final json = await _request(
      'POST',
      '/v1/onboarding',
      body: answers.toRecommendationJson(),
    );
    final data = json['data'];
    if (data is! Map) {
      throw const FormatException('Invalid recommendation response.');
    }
    final result = data.cast<String, dynamic>();
    final items = result['items'];
    if (items is! List) {
      throw const FormatException('Invalid recommendation items.');
    }
    if (items.isEmpty) return null;
    final top = (items.first as Map).cast<String, dynamic>();
    return DemoRecommendation(
      cardId: top['card_id'].toString(),
      cardName: top['card_name'].toString(),
      estimatedYearlyValue:
          ((top['ongoing_annual_estimate_cents'] as num?)?.round() ?? 0) ~/ 100,
      reasons: (top['reasons'] as List? ?? const [])
          .map((reason) => reason.toString())
          .toList(),
      formula:
          'Server engine ${result['engine_version'] ?? 'v1'} using dataset ${result['dataset_version'] ?? 'unknown'}.',
    );
  }

  @override
  Future<void> updateDisplayName(String name) async {
    await _request(
      'PUT',
      '/v1/profile/display-name',
      body: {'display_name': name.trim()},
    );
  }

  @override
  Future<void> switchStrategy(String code) async {
    await _request('PUT', '/v1/strategy', body: {'strategy_code': code});
  }

  @override
  Future<AIPlan> loadAIPlan({bool refresh = false}) async => AIPlan.fromJson(
    await _request(
      refresh ? 'POST' : 'GET',
      refresh ? '/v1/ai-plan/refresh' : '/v1/ai-plan',
    ),
  );

  AuthResult _configurationError() => const AuthResult(
    success: false,
    message: 'Real mode requires SUPABASE_URL and SUPABASE_ANON_KEY.',
  );

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool anonymous = false,
    bool absolute = false,
    Duration timeout = const Duration(seconds: 35),
  }) async {
    if (baseUrl.trim().isEmpty) {
      throw StateError('Real mode requires REVOCRED_API_URL.');
    }
    final token = _accessTokenProvider();
    if (!anonymous && token == null) {
      throw StateError('Sign in before calling the API.');
    }
    final uri = absolute
        ? Uri.parse(path)
        : Uri.parse('${baseUrl.replaceFirst(RegExp(r'/$'), '')}$path');
    Future<http.Response> send(String? token) {
      final headers = {
        'Authorization': ?(token == null ? null : 'Bearer $token'),
        'Accept': 'application/json',
        if (body != null) 'Content-Type': 'application/json',
      };
      return switch (method) {
        'GET' => _http.get(uri, headers: headers),
        'POST' => _http.post(uri, headers: headers, body: jsonEncode(body)),
        'PUT' => _http.put(uri, headers: headers, body: jsonEncode(body)),
        'DELETE' => _http.delete(
          uri,
          headers: headers,
          body: body == null ? null : jsonEncode(body),
        ),
        _ => throw ArgumentError.value(method, 'method'),
      }.timeout(timeout);
    }

    final response = await _sendAuthorized(
      anonymous ? null : token,
      send,
      (response) => response.statusCode,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      // Only a request sent without a token gets here with a 401; a signed-in
      // request's 401 is settled by _sendAuthorized.
      if (response.statusCode == 401) throw const SessionExpiredException();
      String message = 'The request could not be completed. Please try again.';
      String code = '';
      try {
        final error = (jsonDecode(response.body) as Map)['error'] as Map?;
        message = error?['message']?.toString() ?? message;
        code = error?['code']?.toString() ?? code;
      } on FormatException {
        /* Proxy errors need not be JSON. */
      }
      throw ApiRequestException(message, response.statusCode, code);
    }
    if (response.body.isEmpty) return const {};
    return (jsonDecode(response.body) as Map).cast<String, dynamic>();
  }

  /// Sends a request carrying [token] without letting a stale access token end
  /// a live session.
  ///
  /// A phone that resumes a backgrounded app can still hold an access token
  /// that expired while it slept, and its first requests race GoTrue's own
  /// refresh. Signing out on that 401 discarded a refresh token that was still
  /// good and logged people out of the PWA. So an expired token is refreshed
  /// before sending, and a 401 is retried once with a refreshed token for the
  /// same account. The session ends only when GoTrue rejects the refresh token
  /// or the API refuses the refreshed one too.
  ///
  /// Requests without a token are sent once and returned as they are.
  Future<T> _sendAuthorized<T>(
    String? token,
    Future<T> Function(String? token) send,
    int Function(T response) statusOf,
  ) async {
    if (token == null) return send(null);
    final userId = _supabase?.auth.currentUser?.id;
    var current = token;
    final session = _supabase?.auth.currentSession;
    if (session != null &&
        session.accessToken == current &&
        session.isExpired) {
      current =
          await _replacementToken(current, userId) ??
          (throw const SessionExpiredException());
    }
    final response = await send(current);
    if (statusOf(response) != 401) return response;
    final replacement = await _replacementToken(current, userId);
    if (replacement != null) {
      final retried = await send(replacement);
      if (statusOf(retried) != 401) return retried;
      current = replacement;
    }
    // Sign out only if the refused token is still this device's session; a
    // sign-in that replaced it while the request was in flight stays.
    if (current == _accessTokenProvider()) await signOut();
    throw const SessionExpiredException();
  }

  /// A newer access token for [userId]'s session once [stale] has expired or
  /// been refused, refreshing unless GoTrue already has. Null when the refresh
  /// token was rejected (GoTrue then signs out) or the session now belongs to
  /// another account, whose token must never carry this request.
  Future<String?> _replacementToken(String stale, String? userId) async {
    final auth = _supabase?.auth;
    if (auth == null || userId == null) return null;
    String? sameAccountToken() => auth.currentUser?.id == userId
        ? auth.currentSession?.accessToken
        : null;
    final current = sameAccountToken();
    if (current == null) return null;
    if (current == stale) {
      try {
        // Joins GoTrue's auto-refresh when one is already in flight.
        await auth.refreshSession();
      } on AuthRetryableFetchException {
        // Offline: keep the session and report a connection problem.
        throw http.ClientException('Could not refresh the session.');
      } on AuthException {
        return null;
      }
    }
    final next = sameAccountToken();
    return next == stale ? null : next;
  }
}
