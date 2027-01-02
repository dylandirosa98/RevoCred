import '../models/app_models.dart';
import '../models/chat_disclosure.dart';
import '../models/explore_rewards.dart';
import 'auth_link.dart';
import 'chat_stream.dart';

export 'auth_link.dart' show AuthLinkEvent, AuthLinkProblem;
export 'chat_stream.dart';

class AuthResult {
  const AuthResult({
    required this.success,
    this.message,
    this.needsVerification = false,
    this.startedBefore = false,
  });
  final bool success;
  final String? message;

  /// This email already started signing up, so its first password counts.
  final bool startedBefore;

  /// The password was right, but the email still has to be verified.
  final bool needsVerification;
}

/// A request the API refused. The status and code let the app say something
/// useful; the server's own text is never shown as is.
class ApiRequestException extends StateError {
  ApiRequestException(super.message, this.status, this.code);
  final int status;
  final String code;

  /// True when sending the same request again cannot succeed.
  bool get isFinal =>
      status >= 400 &&
      status < 500 &&
      !const {401, 408, 425, 429}.contains(status);

  @override
  String toString() => 'ApiRequestException($status, $code): $message';
}

/// The most cards one search of the full card list returns.
const cardIndexLimit = 50;

abstract interface class AppRepository {
  String? get accountEmail;
  Future<List<CreditCard>> loadCatalog();
  Future<AppData> previewQuestionnaire(QuestionnaireAnswers answers);
  Future<List<ReferenceCard>> searchCardIndex(String query);
  Stream<AccountSession> get sessionChanges;
  bool get isPasswordRecovery;
  Future<void> requestPasswordReset(String email);
  Future<void> resendVerification(String email);

  /// Signs in with the code from a confirmation or password reset email. It
  /// works on any device and in any mail app, unlike the link beside it.
  Future<AuthResult> verifyEmailCode(
    String email,
    String code, {
    bool recovery = false,
  });

  /// Emailed links that opened the app but could not sign the member in.
  Stream<AuthLinkEvent> get linkEvents;
  Future<void> updatePassword(String password);
  Future<void> updateEmail(String email);
  bool get emailNotificationsOptIn;
  Future<bool> updateEmailNotificationsOptIn(bool enabled);
  Future<String> exportAccount();
  Future<void> deleteAccount(String password);
  bool get isAuthenticated;
  Future<AuthResult> signIn(String email, String password);
  Future<AuthResult> signUp(
    String email,
    String password, {
    String displayName = '',
    bool notificationsOptIn = false,
    Map<String, dynamic>? pendingPlan,
  });

  /// A guest questionnaire saved with the account at sign-up, waiting to be
  /// imported on the first signed-in load.
  Map<String, dynamic>? get pendingPlan;
  Future<void> clearPendingPlan();
  Future<void> signOut();
  Future<AppData> loadAppData();
  Future<PurchaseGuide> loadPurchaseGuide({
    String travelMode = 'general',
    bool capsAvailable = true,
  });
  Future<void> addCard(String cardId);
  Future<void> addCustomCard(CustomCardDraft card);
  Future<void> removeCard(String walletCardId);
  Future<void> updateWalletRenewalMonth(String walletCardId, int? renewalMonth);
  Future<ReminderFeed> loadReminders();
  Future<ReminderFeed> updateReminderState(
    String key, {
    required String status,
    int? snoozeDays,
  });
  Future<ChatDisclosure> loadChatDisclosure();

  /// Illustrative flight and hotel redemptions for Explore Rewards.
  Future<ExploreRewards> loadExploreRewards();
  Future<ChatMessage> sendMessage(String prompt, {String? aiConsentVersion});

  /// Sends a message and reports progress before the saved exchange. Closing
  /// the subscription cancels the request.
  ///
  /// With [basicAtLimit] a member whose AI answers for the day are used up
  /// gets a basic answer instead of an error.
  ///
  /// [retryAfter] is set when the same message is sent again after the
  /// connection broke: the id of the newest message the app has, or empty. The
  /// server then returns an answer it finished meanwhile instead of a second one.
  Stream<ChatStreamEvent> streamMessage(
    String prompt, {
    String? aiConsentVersion,
    bool basicAtLimit = false,
    String? retryAfter,
  });

  /// Ends the answer being written; nothing of it is saved.
  Future<void> stopMessage();

  /// The account's saved AI sharing permission.
  Future<ChatConsentStatus> loadChatConsent();
  Future<ChatConsentStatus> grantChatConsent(String version);
  Future<void> revokeChatConsent();
  Future<void> clearChatHistory();
  Future<void> sendChatFeedback(
    String messageId, {
    required String rating,
    String? reason,
  });
  Future<DemoRecommendation?> saveQuestionnaire(QuestionnaireAnswers answers);
  Future<void> switchStrategy(String code);
  Future<void> updateDisplayName(String name);
}

class AccountSession {
  const AccountSession({
    required this.authenticated,
    this.passwordRecovery = false,
    this.userId,
  });
  final bool authenticated;
  final bool passwordRecovery;
  final String? userId;
}

class SessionExpiredException implements Exception {
  const SessionExpiredException();
  @override
  String toString() => 'Your session has expired. Please sign in again.';
}
