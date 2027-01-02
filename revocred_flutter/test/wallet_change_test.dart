import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/app_repository.dart';
import 'package:revocred_flutter/core/data/demo_seed.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/data/onboarding_draft_store.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/state/app_controller.dart';

class _SlowWallet extends MockAppRepository {
  final sent = <String>[];
  Completer<void>? answer;
  Object? refusal;
  Object? loadFailure;

  @override
  String? get accountEmail => 'dana@example.test';

  @override
  Future<void> addCard(String cardId) => _send('add $cardId');

  @override
  Future<void> removeCard(String walletCardId) => _send('remove $walletCardId');

  Future<void> _send(String change) async {
    sent.add(change);
    await answer?.future;
    if (refusal case final error?) throw error;
  }

  @override
  Future<AppData> loadAppData() async {
    if (loadFailure case final error?) throw error;
    return createDemoAppData();
  }
}

Future<(ProviderContainer, _SlowWallet)> _open() async {
  final repository = _SlowWallet();
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(const AppConfig(useMocks: false)),
      appRepositoryProvider.overrideWithValue(repository),
      onboardingDraftStoreProvider.overrideWithValue(OnboardingDraftStore()),
    ],
  );
  addTearDown(container.dispose);
  await container.read(appControllerProvider.notifier).initialize();
  return (container, repository);
}

void main() {
  test('two taps on Add send one request and both succeed', () async {
    final (container, repository) = await _open();
    final controller = container.read(appControllerProvider.notifier);
    repository.answer = Completer();
    final first = controller.addCard('citi-strata');
    final second = controller.addCard('citi-strata');
    repository.answer!.complete();
    expect(await Future.wait([first, second]), [true, true]);
    expect(repository.sent, ['add citi-strata']);
    expect(container.read(appControllerProvider).error, isNull);
    // Done means done: the same card can be tried again later.
    await controller.addCard('citi-strata');
    expect(repository.sent, hasLength(2));
  });

  test('a card that is already in the wallet counts as added', () async {
    final (container, repository) = await _open();
    repository.refusal = ApiRequestException(
      'Already there.',
      409,
      'wallet_card_exists',
    );
    final controller = container.read(appControllerProvider.notifier);
    expect(await controller.addCard('citi-strata'), isTrue);
    expect(container.read(appControllerProvider).error, isNull);
  });

  test('a card that is already gone counts as removed', () async {
    final (container, repository) = await _open();
    repository.refusal = ApiRequestException('Gone.', 404, 'not_found');
    final controller = container.read(appControllerProvider.notifier);
    expect(await controller.removeCard('w1'), isTrue);
  });

  test('a refused card says so and can be tried again', () async {
    final (container, repository) = await _open();
    repository.refusal = ApiRequestException('Down.', 503, 'unavailable');
    final controller = container.read(appControllerProvider.notifier);
    expect(await controller.addCard('citi-strata'), isFalse);
    expect(
      container.read(appControllerProvider).error,
      startsWith('Could not add this card.'),
    );
    repository.refusal = null;
    expect(await controller.addCard('citi-strata'), isTrue);
  });

  test('a saved card is not called failed when the reload fails', () async {
    final (container, repository) = await _open();
    repository.loadFailure = ApiRequestException('Down.', 503, 'unavailable');
    final controller = container.read(appControllerProvider.notifier);
    expect(await controller.addCard('citi-strata'), isTrue);
    expect(
      container.read(appControllerProvider).actionMessage,
      startsWith('Card added to your wallet. The app could not refresh yet.'),
    );
  });
}
