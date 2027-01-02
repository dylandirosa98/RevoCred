import 'dart:convert';
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_models.dart';

final onboardingDraftStoreProvider = Provider<OnboardingDraftStore>(
  (ref) => OnboardingDraftStore(),
);

// A short-lived, device-local draft survives the email-confirmation round trip.
// It is imported only into the explicitly chosen email's empty account.
class OnboardingDraftStore {
  OnboardingDraftStore([this.preferences]);
  final SharedPreferences? preferences;
  String? _memory;
  static const _key = 'onboarding_draft_v1';

  // A full or blocked browser store leaves the copy in memory, which is enough
  // to finish: it must not fail a plan or a sign-up.
  Future<void> _write(String key, String value) async {
    try {
      await preferences?.setString(key, value);
    } catch (_) {
      /* The copy in memory still works. */
    }
  }

  Future<void> _remove(String key) async {
    try {
      await preferences?.remove(key);
    } catch (_) {
      /* Nothing was stored. */
    }
  }

  Map<String, dynamic>? get _value {
    try {
      final raw = preferences?.getString(_key) ?? _memory;
      if (raw == null) return null;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final saved = DateTime.parse(data['saved_at'] as String);
      if (DateTime.now().difference(saved) > const Duration(days: 1)) {
        unawaited(clear());
        return null;
      }
      // Builds before 2027-01-02 prefilled guests with the demo profile's name,
      // so a draft that still carries it never came from the member.
      for (final map in [data, data['answers']]) {
        if (map is Map && map['display_name'] == 'Alex Morgan') {
          map.remove('display_name');
        }
      }
      return data;
    } catch (_) {
      return null;
    }
  }

  QuestionnaireAnswers? get answers {
    final data = _value;
    if (data == null) return null;
    final answers = parseHandoff(data);
    if (answers == null) unawaited(clear());
    return answers;
  }

  /// The draft as it rides along in the new account's sign-up metadata, so a
  /// confirmation link opened in another browser or device still finds it.
  Map<String, dynamic>? get handoff {
    final data = _value;
    if (data == null || data['answers'] is! Map) return null;
    return {
      'answers': data['answers'],
      'card_labels': data['card_labels'] ?? const <String, dynamic>{},
      if (data['display_name'] != null) 'display_name': data['display_name'],
    };
  }

  /// Reads a draft or a sign-up handoff. Returns null when it is malformed.
  static QuestionnaireAnswers? parseHandoff(Map<dynamic, dynamic> data) {
    try {
      return QuestionnaireAnswers.fromRecommendationJson(
        {
          ...(data['answers'] as Map).cast<String, dynamic>(),
          if (data['display_name'] != null)
            'display_name': data['display_name'],
        },
        cardLabels:
            (data['card_labels'] as Map?)?.cast<String, dynamic>() ?? const {},
      );
    } catch (_) {
      return null;
    }
  }

  String? get email => _value?['email'] as String?;

  Future<void> saveName(String name) async {
    final value = _value;
    if (value == null) return;
    value['display_name'] = name.trim();
    _memory = jsonEncode(value);
    await _write(_key, _memory!);
  }

  Future<void> save(QuestionnaireAnswers answers, {String? email}) async {
    _memory = jsonEncode({
      'saved_at': DateTime.now().toUtc().toIso8601String(),
      'answers': answers.toRecommendationJson(),
      'card_labels': _cardLabels(answers),
      'email': email?.trim().toLowerCase(),
    });
    await _write(_key, _memory!);
  }

  /// Ties the answers to the account they are meant for. A confirmation handoff
  /// belongs to its original account, not whichever account next signs in on
  /// this device, so an earlier [email] stays unless [replace] is set.
  Future<void> bind(String? email, {bool replace = false}) async {
    final value = _value;
    if (value == null) return;
    final normalized = email?.trim().toLowerCase();
    if (!replace && value['email'] != null && value['email'] != normalized) {
      return;
    }
    value['email'] = normalized;
    _memory = jsonEncode(value);
    await _write(_key, _memory!);
  }

  Future<void> clear() async {
    _memory = null;
    await _remove(_key);
    await clearProgress();
  }

  // Answers of a questionnaire that is not finished yet, so closing the app or
  // the page halfway does not lose them. Kept apart from the draft above, which
  // is only ever a complete set of answers ready to become a plan.
  static const _progressKey = 'onboarding_progress_v1';
  String? _progressMemory;

  ({int step, bool noCards, String? email, QuestionnaireAnswers answers})?
  get progress {
    try {
      final raw = preferences?.getString(_progressKey) ?? _progressMemory;
      if (raw == null) return null;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final saved = DateTime.parse(data['saved_at'] as String);
      final answers = parseHandoff(data);
      if (answers == null ||
          DateTime.now().difference(saved) > const Duration(days: 1)) {
        unawaited(clearProgress());
        return null;
      }
      return (
        step: (data['step'] as num).toInt(),
        noCards: data['no_cards'] == true,
        email: data['email'] as String?,
        answers: answers,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveProgress(
    QuestionnaireAnswers answers, {
    required int step,
    required bool noCards,
    String? email,
  }) async {
    _progressMemory = jsonEncode({
      'saved_at': DateTime.now().toUtc().toIso8601String(),
      'step': step,
      'no_cards': noCards,
      'email': email,
      'answers': answers.toRecommendationJson(),
      'card_labels': _cardLabels(answers),
    });
    await _write(_progressKey, _progressMemory!);
  }

  Future<void> clearProgress() async {
    _progressMemory = null;
    await _remove(_progressKey);
  }

  // The address that still has to be verified. Reading the email can make the
  // phone close the app, and the place to type the code must still be there.
  static const _verifyKey = 'awaiting_verification_v1';
  String? _verifyMemory;

  String? get awaitingEmail {
    try {
      final raw = preferences?.getString(_verifyKey) ?? _verifyMemory;
      if (raw == null) return null;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final saved = DateTime.parse(data['saved_at'] as String);
      if (DateTime.now().difference(saved) > const Duration(days: 1)) {
        unawaited(saveAwaiting(null));
        return null;
      }
      return data['email'] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveAwaiting(String? email) async {
    if (email == null) {
      if (_verifyMemory == null && preferences == null) return;
      _verifyMemory = null;
      await _remove(_verifyKey);
      return;
    }
    _verifyMemory = jsonEncode({
      'saved_at': DateTime.now().toUtc().toIso8601String(),
      'email': email,
    });
    await _write(_verifyKey, _verifyMemory!);
  }

  static Map<String, dynamic> _cardLabels(QuestionnaireAnswers answers) => {
    for (final card in answers.addedCards)
      card.referenceId: {'name': card.cardName, 'issuer': card.issuer},
  };
}
