import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/logic/person_name.dart';
import '../../../core/data/app_repository.dart';
import '../../../core/data/onboarding_draft_store.dart';
import '../../../core/logic/card_line.dart';
import '../../../core/logic/card_search.dart';
import '../../../core/logic/spend_scale.dart';
import '../../../core/logic/strategy_digest.dart';
import '../../../core/models/app_models.dart';
import '../../../core/state/app_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_slider.dart';
import '../../../shared/widgets/card_terms_sheet.dart';
import '../../../shared/widgets/content_layout.dart';
import '../../../shared/widgets/custom_card_form.dart';
import '../../../shared/widgets/did_you_mean.dart';
import '../../../shared/widgets/issuer_mark.dart';
import '../../../core/logic/friendly_error.dart';

class QuestionnaireScreen extends ConsumerStatefulWidget {
  const QuestionnaireScreen({super.key});
  @override
  ConsumerState<QuestionnaireScreen> createState() =>
      _QuestionnaireScreenState();
}

class _QuestionnaireScreenState extends ConsumerState<QuestionnaireScreen> {
  int step = 0;
  String lifeStage = '';
  final firstName = TextEditingController();
  final lastName = TextEditingController();
  final cardSearch = TextEditingController();
  final existingCardIds = <String>[];
  Timer? _searchDebounce;
  String feeTolerance = '';
  String idealCardCount = '';
  String travelFocus = '';
  String creditTier = '';
  String rewardsGoal = '';
  bool cardsConfirmed = false;
  bool catalogReady = false;
  String? loadError;
  String cardQuery = '';
  final addedFromIndex = <OnboardingCardDraft>[];
  List<ReferenceCard> indexResults = const [];
  bool indexSearching = false;
  String? indexError;
  final spendValues = <String, int>{
    'housing': 0,
    'dining': 0,
    'groceries': 0,
    'gas': 0,
    'travel': 0,
    'streaming': 0,
    'other': 0,
  };
  bool saving = false;
  String? saveError;
  Timer? _progressTimer;

  /// Runs for a moment after a step changes, so a double tap on Next does not
  /// also answer the step that just arrived.
  Timer? _arrival;

  // The client's factoring questions: credit stage, spending, and travel vs
  // cash back (with flights / hotels / both for travel). Name, life stage and
  // current cards are needed to address the member, confirm they are 18+ and
  // skip cards they already hold.
  static const totalSteps = 5;
  static const stepNames = [
    'About you',
    'Your cards',
    'Credit stage',
    'Spending',
    'Your goal',
  ];
  final _scroll = ScrollController();

  // Each step starts at the top. Without this a long step, such as the card
  // list, leaves the next question scrolled out of view.
  void _goToStep(int value) {
    _arrival?.cancel();
    _arrival = Timer(const Duration(milliseconds: 350), () {});
    setState(() => step = value);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  /// Keeps unfinished answers on this device, so closing the app or reloading
  /// the page does not start someone over. A retake is not kept: the member
  /// already has saved answers, and new ones only count once finished.
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    if (!catalogReady || saving) return;
    _progressTimer?.cancel();
    _progressTimer = Timer(const Duration(milliseconds: 400), _saveProgress);
  }

  void _saveProgress() {
    _progressTimer?.cancel();
    _progressTimer = null;
    if (!mounted) return;
    final state = ref.read(appControllerProvider);
    if (state.isAuthenticated && state.data?.questionnaireAnswers != null) {
      return;
    }
    unawaited(
      ref
          .read(onboardingDraftStoreProvider)
          .saveProgress(
            _answers(),
            step: step,
            noCards: cardsConfirmed,
            email: _progressOwner,
          ),
    );
  }

  /// Unfinished answers belong to this account, or to a visitor without one.
  String? get _progressOwner => ref.read(appControllerProvider).isAuthenticated
      ? ref.read(appRepositoryProvider).accountEmail?.trim().toLowerCase()
      : null;

  // A signed-out visitor's wallet is demo data, not cards they own. Only a real
  // account or the visitor's own preview may prefill or extend the card list.
  bool hasOwnWallet(AppState state) =>
      state.isAuthenticated || state.data?.isPersonalPreview == true;

  /// Cards already saved to a signed-in wallet. Retaking the questionnaire
  /// only adds cards; removing one happens in the Cards tab.
  Set<String> get _savedWalletIds {
    final state = ref.read(appControllerProvider);
    if (!state.isAuthenticated) return const {};
    return {for (final card in state.data?.wallet ?? const []) card.id};
  }

  @override
  void initState() {
    super.initState();
    firstName.addListener(_onNameChanged);
    lastName.addListener(_onNameChanged);
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final controller = ref.read(appControllerProvider.notifier);
      await controller.prepareQuestionnaire();
      if (!mounted) return;
      final session = ref.read(appControllerProvider);
      if (session.isAuthenticated &&
          session.isLoading &&
          session.data == null) {
        await controller.refresh();
        if (!mounted) return;
      }
      final state = ref.read(appControllerProvider);
      final finished = state.isAuthenticated
          ? state.data?.questionnaireAnswers
          : null;
      final kept = finished == null ? controller.draftStore.progress : null;
      final progress = kept?.email == _progressOwner ? kept : null;
      final saved =
          finished ??
          progress?.answers ??
          (state.isAuthenticated ? null : controller.draftStore.answers);
      setState(() {
        catalogReady = true;
        loadError = null;
        if (saved != null) {
          lifeStage = saved.lifeStage;
          feeTolerance = saved.feeTolerance;
          idealCardCount = const ['2-3', '3-4'].contains(saved.idealCardCount)
              ? '2-4'
              : saved.idealCardCount;
          travelFocus = saved.travelFocus;
          creditTier = saved.creditTier;
          // Retired "hybrid" answers must choose again.
          rewardsGoal =
              const ['travel', 'cash_back'].contains(saved.rewardsGoal)
              ? saved.rewardsGoal
              : '';
          for (final category in spendValues.keys) {
            spendValues[category] = saved.monthlySpend[category] ?? 0;
          }
          // Older answers may store housing as "rent".
          if (spendValues['housing'] == 0) {
            spendValues['housing'] = saved.monthlySpend['rent'] ?? 0;
          }
          cardsConfirmed = progress?.noCards ?? true;
        }
        if (progress != null) {
          step = progress.step.clamp(0, totalSteps - 1);
        }
        // A member's searched cards are in their wallet by now; a visitor's
        // exist only in the answers.
        if ((!state.isAuthenticated || progress != null) && saved != null) {
          addedFromIndex.addAll(saved.addedCards);
        }
        final displayName = saved?.displayName.trim().isNotEmpty == true
            ? saved!.displayName.trim()
            : state.isAuthenticated && !ref.read(appConfigProvider).useMocks
            ? state.data?.profile.name.trim() ?? ''
            : '';
        if (displayName.isNotEmpty) {
          final parts = displayName.split(RegExp(r'\s+'));
          firstName.text = parts.first;
          lastName.text = parts.length > 1 ? parts.skip(1).join(' ') : '';
        }
        if (state.isAuthenticated || saved != null) {
          existingCardIds.addAll(
            state.isAuthenticated && hasOwnWallet(state)
                ? {
                    for (final card in state.data!.wallet) card.id,
                    ...?progress?.answers.existingCardIds,
                  }
                : saved!.existingCardIds,
          );
        }
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => loadError =
              'Could not load the current card catalog. Please retry.',
        );
      }
    }
  }

  bool get canContinue => switch (step) {
    0 => firstName.text.trim().isNotEmpty && lifeStage.isNotEmpty,
    // A card added from search is an answer too, so it must satisfy this step.
    1 =>
      existingCardIds.isNotEmpty || addedFromIndex.isNotEmpty || cardsConfirmed,
    2 => creditTier.isNotEmpty,
    3 => true,
    _ =>
      rewardsGoal == 'cash_back' ||
          (rewardsGoal == 'travel' && travelFocus.isNotEmpty),
  };

  /// What is still missing, so a greyed-out button is never a puzzle.
  String get _missing => switch (step) {
    0 =>
      firstName.text.trim().isEmpty
          ? 'Add your first name to continue.'
          : 'Choose the closest fit to continue.',
    1 => 'Choose your cards, or check that you have none.',
    2 => 'Choose your credit stage to continue.',
    _ =>
      rewardsGoal == 'travel'
          ? 'Choose flights, hotels or both.'
          : 'Choose your goal to continue.',
  };

  void _onNameChanged() {
    if (mounted && step == 0) setState(() {});
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _progressTimer?.cancel();
    _arrival?.cancel();
    _scroll.dispose();
    firstName.dispose();
    lastName.dispose();
    cardSearch.dispose();
    super.dispose();
  }

  /// The questionnaire is often opened with `go`, which leaves nothing to pop
  /// back to. Always offer a way out to where the user came from.
  Widget _exitButton(BuildContext context) {
    if (context.canPop()) return const BackButton();
    return IconButton(
      key: const ValueKey('questionnaire-close'),
      tooltip: 'Close',
      icon: const Icon(Icons.close),
      onPressed: saving
          ? null
          : () {
              if (catalogReady) _saveProgress();
              final signedIn = ref.read(appControllerProvider).isAuthenticated;
              final from = GoRouterState.of(
                context,
              ).uri.queryParameters['from'];
              context.go(
                !signedIn
                    ? '/welcome'
                    : from == 'profile'
                    ? '/profile'
                    : '/home',
              );
            },
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appControllerProvider).data;
    if (data == null || !catalogReady) {
      return Scaffold(
        appBar: AppBar(
          leading: _exitButton(context),
          title: const Text('Build your strategy'),
        ),
        body: Center(
          child: loadError == null
              ? const CircularProgressIndicator()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(loadError!),
                    TextButton(onPressed: _load, child: const Text('Retry')),
                  ],
                ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        leading: _exitButton(context),
        title: const Text('Your strategy'),
        backgroundColor: context.product.canvas,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 18),
            child: Center(
              child: Text(
                'Step ${step + 1} of $totalSteps',
                style: TextStyle(color: context.product.muted),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  value: (step + 1) / totalSteps,
                  minHeight: 6,
                  backgroundColor: context.product.border,
                  color: context.product.action,
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(22),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      reverseDuration: const Duration(milliseconds: 160),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      // A leaving step must not swallow a tap meant for the
                      // arriving one, or the answer is silently lost and the
                      // step stays blocked.
                      transitionBuilder: (child, animation) => IgnorePointer(
                        ignoring: animation.status == AnimationStatus.reverse,
                        child: FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(.025, 0),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                      ),
                      child: KeyedSubtree(
                        key: ValueKey('step-$step'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              stepNames[step].toUpperCase(),
                              style: TextStyle(
                                color: context.product.action,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                              ),
                            ),
                            const SizedBox(height: 6),
                            _stepContent(data.catalog),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // While typing with nothing to press yet, the answers get the room;
            // on a small phone the keyboard leaves very little.
            if (canContinue ||
                saving ||
                saveError != null ||
                MediaQuery.viewInsetsOf(context).bottom == 0)
              Container(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                decoration: BoxDecoration(
                  color: context.product.surface,
                  border: Border(
                    top: BorderSide(color: context.product.border),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!canContinue && !saving)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          _missing,
                          key: const ValueKey('questionnaire-missing'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: context.product.muted),
                        ),
                      ),
                    // Above the button, which a message bar would cover.
                    if (saveError != null && !saving)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            saveError!,
                            key: const ValueKey('questionnaire-save-error'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: context.product.danger),
                          ),
                        ),
                      ),
                    // As wide as the questions above it on a large screen.
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: _navigation(),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _navigation() => Row(
    children: [
      if (step > 0)
        Expanded(
          child: OutlinedButton(
            onPressed: saving ? null : () => _goToStep(step - 1),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            child: const Text('Back'),
          ),
        ),
      if (step > 0) const SizedBox(width: 10),
      Expanded(
        flex: 2,
        child: FilledButton(
          key: const ValueKey('questionnaire-next'),
          onPressed: saving || !canContinue ? null : _next,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          child: Text(
            saving
                ? 'Calculating...'
                : step == totalSteps - 1
                ? 'Build my strategy'
                : 'Next',
          ),
        ),
      ),
    ],
  );

  Widget _stepContent(List<CreditCard> catalog) {
    return switch (step) {
      0 => _Question(
        key: const ValueKey('question-life-stage'),
        title: 'Who is this plan for?',
        hint: 'Add your name, then choose what fits you best today.',
        child: Column(
          children: [
            _nameInputs(),
            const SizedBox(height: 26),
            _choices(
              value: lifeStage,
              onChanged: (value) => setState(() => lifeStage = value),
              options: const {
                'adult-learning': '18+ and learning credit basics',
                'adult-building': 'Adult and building a foundation',
                'adult-established': 'Established and expanding rewards',
                'adult-optimizing': 'Experienced and optimizing',
              },
            ),
          ],
        ),
      ),
      1 => _Question(
        key: const ValueKey('question-existing-cards'),
        title: 'Which cards do you already have?',
        hint:
            'Pick the ones you have, or check that you have none. We never suggest applying for a card you already hold.',
        child: _cardSelector(_ownedCardOptions(catalog)),
      ),
      2 => _Question(
        key: const ValueKey('question-credit'),
        title: 'Where are you in your credit journey?',
        hint:
            'Beginners start with a Chase checking account and a starter card. This is not a credit check and does not predict approval.',
        child: _choices(
          value: creditTier,
          onChanged: (value) => setState(() => creditTier = value),
          options: const {
            'building': 'Beginner: new to credit or rebuilding',
            'fair': 'Fair credit',
            'good': 'Good credit',
            'excellent': 'Excellent credit',
          },
        ),
      ),
      3 => _Question(
        key: const ValueKey('question-spend'),
        title: 'Estimate your monthly spending',
        hint:
            'Use your normal month. These amounts estimate what your cards are worth. They do not change which cards are in your plan, except that paying rent or a mortgage adds Bilt Blue.',
        child: _spendInputs(),
      ),
      _ => _Question(
        key: const ValueKey('question-goal'),
        title: 'What is your primary rewards goal?',
        hint:
            'Your goal and credit stage decide which cards come first. This is not a credit check, and approval is never guaranteed.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _choices(
              value: rewardsGoal,
              onChanged: (value) => setState(() {
                rewardsGoal = value;
                if (value != 'travel') travelFocus = '';
              }),
              options: const {
                'travel': 'Travel rewards',
                'cash_back': 'Simple cash back',
              },
            ),
            if (rewardsGoal == 'travel') ...[
              const SizedBox(height: 22),
              Text(
                'What do you travel for most?',
                key: const ValueKey('question-travel-focus'),
                style: TextStyle(
                  color: context.product.ink,
                  fontFamily: context.product.headingFontFamily,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              _choices(
                value: travelFocus,
                onChanged: (value) => setState(() => travelFocus = value),
                options: const {
                  'flights': 'Flights',
                  'hotels': 'Hotels',
                  'both': 'Both flights and hotels',
                },
                recommended: const {'both'},
              ),
            ],
          ],
        ),
      ),
    };
  }

  Widget _choices({
    required String value,
    required ValueChanged<String> onChanged,
    required Map<String, String> options,
    // Options shown with a "Recommended" pill. The answer value is unchanged.
    Set<String> recommended = const {},
  }) {
    final product = context.product;
    final choiceRadius = switch (product.panelTreatment) {
      PanelTreatment.flat => product.radius,
      PanelTreatment.paper => 2.0,
      PanelTreatment.technical => 0.0,
      PanelTreatment.wallet => 14.0,
      PanelTreatment.outlined => 15.0,
    };
    final strongSelection =
        product.panelTreatment == PanelTreatment.flat ||
        product.panelTreatment == PanelTreatment.wallet;
    return Column(
      children: [
        for (final option in options.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Semantics(
              button: true,
              selected: value == option.key,
              inMutuallyExclusiveGroup: true,
              label: recommended.contains(option.key)
                  ? '${option.value}, recommended'
                  : option.value,
              // The row's own text would be read a second time.
              excludeSemantics: true,
              onTap: () => onChanged(option.key),
              child: InkWell(
                onTap: () => onChanged(option.key),
                borderRadius: BorderRadius.circular(choiceRadius),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.all(17),
                  decoration: BoxDecoration(
                    color: value == option.key
                        ? strongSelection
                              ? product.action
                              : product.subtle
                        : product.surface,
                    borderRadius: BorderRadius.circular(choiceRadius),
                    border: Border.all(
                      color: value == option.key
                          ? product.action
                          : product.border,
                      width: value == option.key ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        value == option.key
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        color: value == option.key
                            ? strongSelection
                                  ? product.actionInk
                                  : product.action
                            : product.muted,
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Text(
                          option.value,
                          style: TextStyle(
                            color: value == option.key && strongSelection
                                ? product.actionInk
                                : product.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (recommended.contains(option.key)) ...[
                        const SizedBox(width: 10),
                        StatusPill(
                          key: ValueKey('choice-recommended-${option.key}'),
                          label: 'Recommended',
                          // The selected fill is the action color, so the
                          // pill switches to the ink drawn on top of it.
                          color: value == option.key && strongSelection
                              ? product.actionInk
                              : product.action,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  // The catalog always wins a name collision so a selectable row always carries
  // a real catalog ID. A wallet adds only cards the catalog does not list (a
  // user's own custom card), and only for an account or preview that owns them.
  List<CreditCard> _ownedCardOptions(List<CreditCard> catalog) {
    final options = <CreditCard>[...catalog];
    final seen = <String>{
      for (final card in catalog) '${card.name}|${card.issuer}'.toLowerCase(),
    };
    if (!hasOwnWallet(ref.read(appControllerProvider))) return options;
    for (final card in ref.read(appControllerProvider).data!.wallet) {
      final key = '${card.name}|${card.issuer}'.toLowerCase();
      if (seen.add(key)) options.add(card);
    }
    return options;
  }

  Widget _cardSelector(List<CreditCard> catalog) {
    final product = context.product;
    final query = cardQuery.trim();
    final searching = query.isNotEmpty;
    final catalogMatches = searching
        ? searchCards(catalog, query).take(8).toList()
        : (catalog.toList()..sort((a, b) => a.name.compareTo(b.name)));
    // The index also lists every catalog card. Those resolve to the catalog
    // row so a card is never shown twice or entered with duplicate terms.
    String identity(String issuer, String name) =>
        '$issuer|$name'.toLowerCase();
    final catalogById = {for (final card in catalog) card.id: card};
    final catalogByIdentity = {
      for (final card in catalog) identity(card.issuer, card.name): card,
    };
    CreditCard? catalogFor(ReferenceCard card) {
      final id = card.catalogCardId;
      if (id != null && id.isNotEmpty && catalogById[id] != null) {
        return catalogById[id];
      }
      return catalogByIdentity[identity(card.issuer, card.name)];
    }

    final shownCatalog = {for (final card in catalogMatches) card.id};
    final extraCatalog = <CreditCard>[];
    final indexOnly = <ReferenceCard>[];
    if (query.length >= 2) {
      for (final card in indexResults) {
        final resolved = catalogFor(card);
        if (resolved == null) {
          indexOnly.add(card);
        } else if (shownCatalog.add(resolved.id)) {
          extraCatalog.add(resolved);
        }
      }
    }
    final catalogRows = [...catalogMatches, ...extraCatalog];
    final selectedCatalog = [
      for (final id in existingCardIds)
        catalogById[id] ??
            _ownedCardOptions(catalog).where((c) => c.id == id).firstOrNull,
    ].whereType<CreditCard>().toList();
    final selectedCount = selectedCatalog.length + addedFromIndex.length;
    final savedWalletIds = _savedWalletIds;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (selectedCount > 0) ...[
          Text(
            selectedCount == 1 ? 'Your card' : 'Your cards ($selectedCount)',
            style: TextStyle(
              color: product.action,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          for (final card in selectedCatalog)
            _SelectedCardRow(
              key: ValueKey('selected-card-${card.id}'),
              issuer: card.issuer,
              name: card.name,
              detail: savedWalletIds.contains(card.id)
                  ? 'In your wallet'
                  : 'Earn rates on file',
              onRemove: savedWalletIds.contains(card.id)
                  ? null
                  : () => setState(() => existingCardIds.remove(card.id)),
            ),
          if (savedWalletIds.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Add any new cards here. To remove a card, use the Cards tab.',
                style: TextStyle(fontSize: 12, color: product.muted),
              ),
            ),
          for (final card in addedFromIndex)
            _SelectedCardRow(
              key: ValueKey('selected-index-${card.referenceId}'),
              issuer: card.issuer,
              name: card.cardName,
              detail: card.includeTerms
                  ? 'Using the terms you entered'
                  : 'No terms entered',
              onRemove: () => setState(() => addedFromIndex.remove(card)),
            ),
          if (addedFromIndex.any((card) => !card.includeTerms))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Where you skipped the terms, RevoCred uses public card data when it has some. Otherwise the card is left out of your score.',
                style: TextStyle(fontSize: 12, color: product.muted),
              ),
            ),
          const SizedBox(height: 16),
        ],
        if (savedWalletIds.isEmpty && selectedCount == 0) ...[
          CheckboxListTile(
            key: const ValueKey('no-existing-cards'),
            title: const Text('I do not have any credit cards'),
            value: cardsConfirmed,
            contentPadding: EdgeInsets.zero,
            onChanged: (value) =>
                setState(() => cardsConfirmed = value == true),
          ),
          const SizedBox(height: 10),
        ],
        TextField(
          key: const ValueKey('questionnaire-card-search'),
          // Coming back to this step keeps the search that filters the list.
          controller: cardSearch,
          inputFormatters: [LengthLimitingTextInputFormatter(60)],
          onChanged: (value) {
            setState(() => cardQuery = value);
            _searchDebounce?.cancel();
            _searchDebounce = Timer(
              const Duration(milliseconds: 300),
              _searchIndex,
            );
          },
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: 'Search by card or bank',
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                searching ? 'Matching cards' : 'Popular cards',
                style: TextStyle(
                  color: product.action,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (indexSearching)
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
        if (!searching)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              'Not listed? Search above: the full list covers Chase, Capital One, Discover, Citi, Wells Fargo, U.S. Bank and more.',
              style: TextStyle(color: product.muted, fontSize: 12),
            ),
          ),
        const SizedBox(height: 4),
        for (final card in catalogRows)
          CheckboxListTile(
            key: ValueKey('existing-card-${card.id}'),
            value: existingCardIds.contains(card.id),
            onChanged: savedWalletIds.contains(card.id)
                ? null
                : (_) => setState(() {
                    cardsConfirmed = false;
                    existingCardIds.contains(card.id)
                        ? existingCardIds.remove(card.id)
                        : existingCardIds.add(card.id);
                  }),
            secondary: IssuerMark(issuer: card.issuer, size: 36),
            title: Text(card.name),
            subtitle: Text(
              '${card.issuer} · ${annualFeeLabel(card.annualFee)}',
            ),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.trailing,
          ),
        for (final card in indexOnly)
          ListTile(
            key: ValueKey('index-result-${card.id}'),
            contentPadding: EdgeInsets.zero,
            leading: IssuerMark(issuer: card.issuer, size: 36),
            title: Text(card.label),
            subtitle: Text(
              card.hasTerms
                  ? 'Earn rates on file'
                  : card.publicTerms != null
                  ? 'Earn rates from public data'
                  : 'Earn rates not on file. You can enter them.',
            ),
            trailing: addedFromIndex.any((item) => item.referenceId == card.id)
                ? Icon(Icons.check_circle, color: product.success)
                : TextButton(
                    onPressed: () => _addFromIndex(card),
                    child: const Text('Add'),
                  ),
          ),
        if (query.length >= 2 && indexResults.length >= cardIndexLimit)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'There are more matches. Type more of the card name to find yours.',
              style: TextStyle(fontSize: 12, color: product.muted),
            ),
          ),
        if (indexError != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(indexError!, style: const TextStyle(fontSize: 12)),
          )
        else if (query.length >= 2 &&
            !indexSearching &&
            catalogRows.isEmpty &&
            indexOnly.isEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'No card matches "$query". Try the bank name, like Discover or Citi, or a shorter part of the card name.',
              style: TextStyle(fontSize: 13, color: product.muted),
            ),
          ),
          DidYouMean(
            cards: catalog,
            query: query,
            onPick: (suggestion) {
              cardSearch.text = suggestion;
              setState(() => cardQuery = suggestion);
              _searchIndex();
            },
          ),
        ],
        const SizedBox(height: 10),
        if (ref.read(appControllerProvider).isAuthenticated)
          OutlinedButton.icon(
            key: const ValueKey('questionnaire-add-custom-card'),
            onPressed: () async {
              final draft = await showCustomCardSheet(
                context,
                onSave: ref.read(appControllerProvider.notifier).saveCustomCard,
              );
              if (draft == null || !mounted) return;
              final data = ref.read(appControllerProvider).data;
              final created = data?.wallet
                  .where((card) => card.name == draft.name)
                  .firstOrNull;
              if (created != null) {
                setState(() => existingCardIds.add(created.id));
              }
            },
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Add a card that is not listed'),
          ),
      ],
    );
  }

  Widget _spendInputs() {
    final entries = spendValues.entries.toList();
    final total = spendValues.values.fold<int>(0, (sum, value) => sum + value);
    return Column(
      children: [
        for (var index = 0; index < entries.length; index++)
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: _SpendSlider(
              key: ValueKey('spend-${entries[index].key}'),
              label: spendingCategoryLabel(entries[index].key),
              value: entries[index].value,
              onChanged: (value) =>
                  setState(() => spendValues[entries[index].key] = value),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            total == 0
                ? 'Leave a category at \$0 if you do not spend there.'
                : 'About \$${_formatDollars(total)} a month, or \$${_formatDollars(total * 12)} a year.',
            style: TextStyle(
              color: context.product.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  String _formatDollars(int value) => value.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );

  Future<void> _searchIndex() async {
    final query = cardQuery.trim();
    if (query.length < 2) {
      setState(() {
        indexResults = const [];
        indexError = null;
        indexSearching = false;
      });
      return;
    }
    setState(() {
      indexSearching = true;
      indexError = null;
    });
    try {
      final results = await ref
          .read(appRepositoryProvider)
          .searchCardIndex(query);
      if (!mounted || cardQuery.trim() != query) return;
      setState(() {
        indexResults = results;
        indexSearching = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        indexSearching = false;
        indexError =
            'Card search is unavailable. You can still add a card with your own terms.';
      });
    }
  }

  Future<void> _addFromIndex(ReferenceCard card) async {
    final choice = await showCardTermsSheet(context, card);
    if (choice == null || !mounted) return;
    setState(() {
      cardsConfirmed = false;
      addedFromIndex.add(
        OnboardingCardDraft.fromReference(
          card,
          includeTerms: !choice.skipped,
          annualFeeCents: choice.annualFeeCents,
          rewardRates: choice.rewardRates,
        ),
      );
    });
  }

  Future<void> _next() async {
    if (!canContinue || saving || (_arrival?.isActive ?? false)) return;
    if (step < totalSteps - 1) {
      _goToStep(step + 1);
      return;
    }
    setState(() {
      saving = true;
      saveError = null;
    });
    final answers = _answers();
    try {
      final controller = ref.read(appControllerProvider.notifier);
      await controller.completeQuestionnaire(answers);
      await controller.draftStore.clearProgress();
      if (mounted) {
        context.go('/strategy-report');
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => saveError = error is PlanNotLoadedException
              ? 'Your answers are saved, but your plan did not load. ${friendlyError(error.cause)}'
              : 'Could not save your answers. ${friendlyError(error)}',
        );
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  QuestionnaireAnswers _answers() => QuestionnaireAnswers(
    lifeStage: lifeStage,
    existingCardIds: existingCardIds,
    // The current recommendation engine still requires a fee threshold. Use
    // a conservative default until fee preference is inferred from card
    // details instead of asking an extra onboarding question.
    feeTolerance: feeTolerance.isEmpty ? 'none' : feeTolerance,
    idealCardCount: idealCardCount,
    // The ranking engine still reads travel scope for modeled values; the
    // ladder uses the goal and travel focus.
    travelScope: rewardsGoal == 'travel' ? 'both' : 'none',
    travelFocus: rewardsGoal == 'travel' ? travelFocus : '',
    creditTier: creditTier,
    monthlySpend: Map.unmodifiable(spendValues),
    rewardsGoal: rewardsGoal,
    addedCards: addedFromIndex,
    displayName: '${firstName.text.trim()} ${lastName.text.trim()}'.trim(),
  );

  Widget _nameInputs() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        flex: 2,
        child: TextField(
          key: const ValueKey('onboarding-first-name'),
          controller: firstName,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.givenName],
          maxLength: 30,
          inputFormatters: [personNameFormatter],
          onSubmitted: (_) => FocusScope.of(context).nextFocus(),
          decoration: const InputDecoration(
            labelText: 'First name',
            counterText: '',
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        flex: 3,
        child: TextField(
          key: const ValueKey('onboarding-last-name'),
          controller: lastName,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.familyName],
          // With the first name and a space, at most the server's 60.
          maxLength: 29,
          inputFormatters: [personNameFormatter],
          decoration: const InputDecoration(
            label: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text('Last name (optional)'),
            ),
            floatingLabelBehavior: FloatingLabelBehavior.always,
            counterText: '',
          ),
        ),
      ),
    ],
  );
}

class _SpendSlider extends StatelessWidget {
  const _SpendSlider({
    required this.label,
    required this.value,
    required this.onChanged,
    super.key,
  });

  static const max = SpendScale.max;
  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Semantics(
      label: '$label monthly spending',
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: BoxDecoration(
          color: product.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: product.border),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: product.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                AnimatedContainer(
                  key: const ValueKey('spend-value'),
                  duration: const Duration(milliseconds: 120),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: product.subtle,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    value == max ? r'$5,000+' : '\$${_money(value)}',
                    style: TextStyle(
                      color: product.action,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: product.action,
                inactiveTrackColor: product.border,
                thumbColor: product.action,
                overlayColor: product.action.withValues(alpha: .14),
                trackHeight: 4,
                tickMarkShape: SliderTickMarkShape.noTickMark,
                valueIndicatorColor: product.action,
                valueIndicatorTextStyle: TextStyle(
                  color: product.actionInk,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: AppSlider(
                value: SpendScale.positionOf(value).toDouble(),
                max: SpendScale.divisions.toDouble(),
                divisions: SpendScale.divisions,
                label: value == max ? r'$5,000+' : '\$${_money(value)}',
                semanticFormatterCallback: (next) {
                  final amount = SpendScale.amountAt(next);
                  return amount == max
                      ? '$label, \$5,000 or more per month'
                      : '$label, \$${_money(amount)} per month';
                },
                onChanged: (next) => onChanged(SpendScale.amountAt(next)),
              ),
            ),
            Row(
              children: [
                // Equal parts, so the middle label sits under the middle.
                for (final (text, align) in [
                  (r'$0', TextAlign.left),
                  (
                    '\$${_money(SpendScale.amountAt(SpendScale.divisions / 2))}',
                    TextAlign.center,
                  ),
                  (r'$5,000+', TextAlign.right),
                ])
                  Expanded(
                    child: Text(
                      text,
                      textAlign: align,
                      style: TextStyle(color: product.muted, fontSize: 11),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _money(int amount) => amount.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
}

class _Question extends StatelessWidget {
  const _Question({
    required this.title,
    required this.hint,
    required this.child,
    super.key,
  });
  final String title;
  final String hint;
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: Text(title, style: Theme.of(context).textTheme.headlineMedium),
      ),
      const SizedBox(height: 8),
      Text(hint, style: TextStyle(color: context.product.muted, fontSize: 15)),
      const SizedBox(height: 25),
      child,
    ],
  );
}

class _SelectedCardRow extends StatelessWidget {
  const _SelectedCardRow({
    required this.issuer,
    required this.name,
    required this.detail,
    required this.onRemove,
    super.key,
  });

  final String issuer;
  final String name;
  final String detail;

  /// Null for a card already saved to the wallet, which can't be removed here.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: IssuerMark(issuer: issuer, size: 32),
    title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: Text(detail),
    trailing: onRemove == null
        ? Icon(Icons.check_circle, size: 18, color: context.product.success)
        : IconButton(
            tooltip: 'Remove $name',
            onPressed: onRemove,
            icon: const Icon(Icons.close, size: 18),
          ),
  );
}
