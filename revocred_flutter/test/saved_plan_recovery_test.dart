import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/app_repository.dart';
import 'package:revocred_flutter/core/data/demo_seed.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/data/onboarding_draft_store.dart';
import 'package:revocred_flutter/core/logic/person_name.dart';
import 'package:revocred_flutter/core/logic/playbook.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/state/app_controller.dart';

QuestionnaireAnswers _answers(String name) => QuestionnaireAnswers(
  lifeStage: 'adult',
  existingCardIds: const [],
  feeTolerance: 'none',
  travelScope: 'none',
  creditTier: 'good',
  monthlySpend: const {'other': 100},
  rewardsGoal: 'cash_back',
  displayName: name,
);

/// A new member whose account holds a plan from before the sign-up.
class _NewMember extends MockAppRepository {
  _NewMember(this.failure);
  final Object failure;
  Map<String, dynamic>? plan = {
    'answers': _answers('Dana').toRecommendationJson(),
  };
  int saves = 0;

  @override
  String? get accountEmail => 'dana@example.test';
  @override
  Map<String, dynamic>? get pendingPlan => plan;
  @override
  Future<void> clearPendingPlan() async => plan = null;
  @override
  Future<DemoRecommendation?> saveQuestionnaire(QuestionnaireAnswers a) async {
    saves++;
    throw failure;
  }

  @override
  Future<AppData> loadAppData() async => createGuestAppData();
}

Future<(AppState, _NewMember)> _open(Object failure) async {
  final repository = _NewMember(failure);
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(const AppConfig(useMocks: false)),
      appRepositoryProvider.overrideWithValue(repository),
      onboardingDraftStoreProvider.overrideWithValue(OnboardingDraftStore()),
    ],
  );
  addTearDown(container.dispose);
  await container.read(appControllerProvider.notifier).initialize();
  return (container.read(appControllerProvider), repository);
}

void main() {
  test('a saved plan the server refuses never locks the account', () async {
    final (state, repository) = await _open(
      ApiRequestException('no', 422, 'validation_error'),
    );
    expect(state.error, isNull);
    expect(state.isAuthenticated, isTrue);
    expect(state.data, isNotNull);
    expect(state.actionMessage, contains('answer the questions again'));
    expect(repository.plan, isNull, reason: 'it would fail on every start');
  });

  test('a saved plan survives a temporary failure', () async {
    for (final failure in [
      ApiRequestException('later', 503, 'not_ready'),
      ApiRequestException('slow down', 429, 'rate_limited'),
      StateError('No connection.'),
    ]) {
      final (state, repository) = await _open(failure);
      expect(state.error, isNotNull);
      expect(repository.plan, isNotNull);
    }
  });

  test('names reach the server in a form it accepts', () {
    expect(cleanPersonName(' Pat O’Brien '), 'Pat O’Brien');
    expect(cleanPersonName('José-María 李 2, Jr.'), 'José-María 李 2, Jr.');
    expect(cleanPersonName('Dana 😀 <b>'), 'Dana  b');
    expect(
      _answers('😀').toRecommendationJson(),
      isNot(contains('display_name')),
    );
    final typed = personNameFormatter.formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(text: 'D’Angelo 🎉'),
    );
    expect(typed.text, 'D’Angelo ');
  });

  test('a bank with "rise" in its name does not cover Freedom Rise', () {
    List<String> held(String name) => [
      for (final step in buildPlaybook(code: 'S10', walletNames: [name])!.steps)
        if (step.coveredBy.isNotEmpty) step.name,
    ];
    expect(held('Chase Freedom Rise Credit Card'), ['Freedom Rise']);
    expect(held('Enterprise Bank Visa'), isEmpty);
    expect(held('Sunrise Credit Union Visa'), isEmpty);
  });

  test('a continued list keeps its numbers', () {
    final block = ChatBlock.fromJson(const {
      'type': 'bullets',
      'ordered': true,
      'start': 3,
      'items': ['C'],
    });
    expect(block.start, 3);
    expect(ChatBlock.fromJson(const {'type': 'bullets'}).start, 1);
  });
}
