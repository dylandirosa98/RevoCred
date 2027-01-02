import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/app_repository.dart';
import '../../../core/logic/card_line.dart';
import '../../../core/logic/card_search.dart';
import '../../../core/logic/friendly_error.dart';
import '../../../core/logic/strategy_digest.dart';
import '../../../core/models/app_models.dart';
import '../../../core/state/app_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/content_layout.dart';
import '../../../shared/widgets/did_you_mean.dart';
import '../../../shared/widgets/credit_card_view.dart';
import '../../../shared/widgets/card_terms_sheet.dart';
import '../../../shared/widgets/issuer_mark.dart';
import '../../../shared/widgets/renewal_month.dart';
import '../../../shared/widgets/custom_card_form.dart';
import '../../../shared/widgets/send_revo_message.dart';
import 'card_details_sheet.dart';

class CardsScreen extends ConsumerStatefulWidget {
  const CardsScreen({super.key});

  @override
  ConsumerState<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends ConsumerState<CardsScreen> {
  bool showPicker = false;
  bool _handledRouteSearch = false;
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  final _pickerAnchor = GlobalKey();
  Timer? _searchDebounce;
  List<ReferenceCard> _indexResults = const [];
  static const _firstIndexCards = 12;
  int _shownIndexCards = _firstIndexCards;
  bool _handledRouteCard = false;
  ({String cardId, int request})? _show;
  bool _indexSearching = false;
  String? _indexError;

  /// The card being added or removed. Other changes wait until it is done.
  String? _addingId;
  bool _removing = false;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appControllerProvider);
    final data = state.data!;
    final product = context.product;
    final activeIds = data.wallet.map((card) => card.id).toSet();
    final available = data.catalog
        .where((card) => !activeIds.contains(card.id))
        .toList();
    final openSearch =
        GoRouterState.of(context).uri.queryParameters['search'] == '1';
    if (openSearch && !_handledRouteSearch) {
      _handledRouteSearch = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // A new search, not the one typed here last time.
        if (_searchController.text.isNotEmpty) _searchController.clear();
        _openCardPicker();
        // Consume the request. The Cards tab keeps its state while another tab
        // is shown, so leaving `?search=1` in place would stop the Home search
        // icon from opening search a second time after the user closed it.
        GoRouter.of(context).go('/cards');
      });
    } else if (!openSearch) {
      _handledRouteSearch = false;
    }
    // Another page asked for one card of the wallet.
    final wanted = GoRouterState.of(context).uri.queryParameters['card'];
    if (wanted != null && !_handledRouteCard) {
      _handledRouteCard = true;
      _show = (cardId: wanted, request: (_show?.request ?? 0) + 1);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) GoRouter.of(context).go('/cards');
      });
    } else if (wanted == null) {
      _handledRouteCard = false;
    }
    final query = _searchController.text.trim();
    final next = strategyNextCard(data);
    final nextCard = available.where((card) => card.id == next?.id).firstOrNull;
    // Browsing with no query suggests cards to add. A search covers the whole
    // catalog so a user can look up a card they already own; owned results
    // carry an "In your wallet" badge instead of Add.
    final matching = query.isEmpty
        ? available
        : searchCards(data.catalog, query);
    final walletIdentities = data.wallet
        .map((card) => '${card.issuer}|${card.name}'.toLowerCase())
        .toSet();
    // Display the existing server-owned plan first, not a new recommendation.
    // A search must still match; never insert an unrelated suggested product.
    final matches = [
      if (nextCard != null && matching.any((card) => card.id == nextCard.id))
        nextCard,
      for (final card in matching)
        if (card.id != nextCard?.id) card,
    ].take(query.isEmpty ? 6 : 20).toList();
    final catalogIds = data.catalog.map((card) => card.id).toSet();
    final catalogIdentities = data.catalog
        .map((card) => '${card.issuer}|${card.name}'.toLowerCase())
        .toSet();
    final indexOnly = query.length < 2
        ? const <ReferenceCard>[]
        : _indexResults.where((card) {
            final catalogID = card.catalogCardId;
            if (catalogID != null && catalogIds.contains(catalogID)) {
              return false;
            }
            return !catalogIdentities.contains(
              '${card.issuer}|${card.name}'.toLowerCase(),
            );
          }).toList();
    // A bank can have dozens of cards: show some, and say there are more.
    final moreIndexed = indexOnly.length - _shownIndexCards;
    final shownIndexed = indexOnly.take(_shownIndexCards);
    return ContentLayout(
      children: [
        Row(
          children: [
            const Expanded(child: SectionLabel('Wallet')),
            StatusPill(
              label:
                  '${data.wallet.length} ${data.wallet.length == 1 ? 'CARD' : 'CARDS'}',
              color: product.success,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Your card setup',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 7),
        Text(switch (data.wallet.length) {
          0 => 'Add the cards you already have to see which one to use.',
          1 => 'Add your other cards to see which one to use where.',
          _ => 'Tap a card to see what it earns and when to use it.',
        }, style: TextStyle(color: product.muted)),
        SizedBox(height: product.sectionGap),
        OutlinedButton.icon(
          key: const ValueKey('add-card-top-button'),
          onPressed: _openCardPicker,
          icon: const Icon(Icons.add),
          label: const Text('Add a card to wallet'),
        ),
        if (showPicker) ...[
          const SizedBox(height: 14),
          AppPanel(
            key: _pickerAnchor,
            // Results are tappable ListTiles; they need a Material above them
            // but below the panel's painted background to show ink.
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.search),
                      const SizedBox(width: 9),
                      const Expanded(
                        child: Text(
                          'Search cards',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close card search',
                        onPressed: _closeCardPicker,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Look up any card to see its rewards and benefits, add one you own, or apply. Your Strategy shows which card to get next.',
                    style: TextStyle(color: product.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('wallet-card-search'),
                    controller: _searchController,
                    focusNode: _searchFocus,
                    inputFormatters: [LengthLimitingTextInputFormatter(60)],
                    textInputAction: TextInputAction.search,
                    onChanged: _searchChanged,
                    decoration: InputDecoration(
                      labelText: 'Bank or card name',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              key: const ValueKey('wallet-clear-search'),
                              tooltip: 'Clear search',
                              onPressed: () {
                                _searchController.clear();
                                _searchChanged('');
                                _searchFocus.requestFocus();
                              },
                              icon: const Icon(Icons.close),
                            ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SectionLabel(
                    query.isEmpty ? 'Cards to add' : 'Matching cards',
                  ),
                  if (query.isEmpty && nextCard != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Only the first card is your next step. The others are here in case you already have one.',
                      style: TextStyle(color: product.muted, fontSize: 12),
                    ),
                  ],
                  if (_indexSearching)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: LinearProgressIndicator(minHeight: 2),
                    ),
                  const SizedBox(height: 8),
                  if (available.isEmpty && query.isEmpty)
                    const Text('All catalog cards are already in your wallet.')
                  else if (matches.isEmpty &&
                      indexOnly.isEmpty &&
                      !_indexSearching) ...[
                    Text(
                      'No cards match “$query”. Check the spelling or add it manually.',
                      style: TextStyle(color: product.muted),
                    ),
                    DidYouMean(
                      cards: data.catalog,
                      query: query,
                      onPick: (suggestion) {
                        _searchController.text = suggestion;
                        _searchChanged(suggestion);
                      },
                    ),
                  ] else
                    for (final card in matches)
                      ListTile(
                        key: ValueKey('wallet-search-result-${card.id}'),
                        contentPadding: EdgeInsets.zero,
                        minVerticalPadding: 10,
                        onTap: () => _showCardDetails(card),
                        leading: IssuerMark(issuer: card.issuer, size: 44),
                        title: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (card.id == nextCard?.id)
                              Text(
                                'Next in your strategy',
                                style: TextStyle(
                                  color: product.action,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            Text(
                              card.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            // In the title, not the trailing slot, so the
                            // badge wraps with the name on narrow phones.
                            if (activeIds.contains(card.id))
                              _InWalletBadge(
                                key: ValueKey('wallet-search-owned-${card.id}'),
                              ),
                          ],
                        ),
                        subtitle: Text(
                          [
                            card.issuer,
                            annualFeeLabel(card.annualFee),
                            if (card.bestUse.isNotEmpty) card.bestUse,
                          ].join(' · '),
                        ),
                        trailing: activeIds.contains(card.id)
                            ? const Icon(Icons.chevron_right)
                            : _AddButton(
                                adding: _addingId == card.id,
                                onPressed: state.isLoading || _addingId != null
                                    ? null
                                    : () => _add(
                                        card.id,
                                        (controller) =>
                                            controller.addCard(card.id),
                                      ),
                              ),
                      ),
                  for (final card in shownIndexed)
                    ListTile(
                      key: ValueKey('wallet-index-result-${card.id}'),
                      contentPadding: EdgeInsets.zero,
                      minVerticalPadding: 10,
                      onTap: () => _showReferenceDetails(
                        card,
                        owned: walletIdentities.contains(
                          '${card.issuer}|${card.name}'.toLowerCase(),
                        ),
                      ),
                      leading: IssuerMark(issuer: card.issuer, size: 44),
                      title: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            card.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          if (walletIdentities.contains(
                            '${card.issuer}|${card.name}'.toLowerCase(),
                          ))
                            _InWalletBadge(
                              key: ValueKey('wallet-index-owned-${card.id}'),
                            ),
                        ],
                      ),
                      subtitle: Text(
                        card.hasTerms
                            ? '${card.issuer} · Earn rates on file'
                            : card.publicTerms != null
                            ? '${card.issuer} · Earn rates from public data'
                            : '${card.issuer} · Earn rates not on file. You can enter them.',
                      ),
                      trailing:
                          walletIdentities.contains(
                            '${card.issuer}|${card.name}'.toLowerCase(),
                          )
                          ? const Icon(Icons.chevron_right)
                          : _AddButton(
                              adding: _addingId == card.id,
                              onPressed: state.isLoading || _addingId != null
                                  ? null
                                  : () => _addReferenceCard(card),
                            ),
                    ),
                  if (moreIndexed > 0)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const ValueKey('wallet-search-more'),
                        onPressed: () =>
                            setState(() => _shownIndexCards = cardIndexLimit),
                        child: Text('Show $moreIndexed more'),
                      ),
                    )
                  else if (_indexResults.length >= cardIndexLimit)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'There are more matches. Type more of the card name to find yours.',
                        style: TextStyle(color: product.muted, fontSize: 12),
                      ),
                    ),
                  if (_indexError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        _indexError!,
                        style: TextStyle(color: product.muted, fontSize: 12),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const ValueKey('add-custom-card-button'),
                      onPressed: () async {
                        final saved = await showCustomCardSheet(
                          context,
                          onSave: ref
                              .read(appControllerProvider.notifier)
                              .saveCustomCard,
                        );
                        if (saved != null && context.mounted) {
                          _closeCardPicker();
                        }
                      },
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text("Can't find it? Add it manually"),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        SizedBox(height: product.sectionGap),
        if (data.wallet.isNotEmpty) ...[
          WalletCardStack(
            cards: data.wallet,
            show: _show,
            onAskRevo: _askRevo,
            onRemove: _confirmRemove,
            onFeeMonth: state.isAuthenticated ? _pickFeeMonth : null,
            removing: _removing,
          ),
          SizedBox(height: product.sectionGap),
          OutlinedButton.icon(
            key: const ValueKey('add-card-button'),
            onPressed: _openCardPicker,
            icon: const Icon(Icons.add),
            label: const Text('Add a card to wallet'),
          ),
        ],
      ],
    );
  }

  void _openCardPicker() {
    setState(() => showPicker = true);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !showPicker) return;
      final anchor = _pickerAnchor.currentContext;
      if (anchor != null) {
        await Scrollable.ensureVisible(
          anchor,
          alignment: 0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
      if (mounted && showPicker) _searchFocus.requestFocus();
    });
  }

  Future<void> _showCardDetails(CreditCard card) async {
    _searchFocus.unfocus();
    final added = await showCatalogCardDetails(context, card);
    if (added && mounted) _closeCardPicker();
  }

  Future<void> _showReferenceDetails(
    ReferenceCard card, {
    required bool owned,
  }) async {
    _searchFocus.unfocus();
    final add = await showReferenceCardDetails(context, card, owned: owned);
    if (add && mounted) await _addReferenceCard(card);
  }

  void _closeCardPicker() {
    _searchFocus.unfocus();
    setState(() => showPicker = false);
  }

  Future<void> _pickFeeMonth(CreditCard card) async {
    final month = await pickRenewalMonth(
      context,
      cardName: card.name,
      selected: card.renewalMonth,
    );
    if (month == null || month == card.renewalMonth || !mounted) return;
    try {
      await ref
          .read(appControllerProvider.notifier)
          .updateWalletRenewalMonth(card.walletCardId ?? card.id, month);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(friendlyError(error))));
    }
  }

  Future<void> _confirmRemove(CreditCard card) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove card?'),
        content: Text('Remove ${card.name} from this wallet?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _removing = true);
    final removed = await ref
        .read(appControllerProvider.notifier)
        .removeCard(card.walletCardId ?? card.id);
    if (!mounted) return;
    setState(() => _removing = false);
    if (!removed) _showProblem('Could not remove this card.');
  }

  /// Adds one card with its button showing the progress. The list stays open
  /// on failure, so the same card can be tried again.
  Future<void> _add(
    String id,
    Future<bool> Function(AppController controller) send,
  ) async {
    setState(() => _addingId = id);
    final added = await send(ref.read(appControllerProvider.notifier));
    if (!mounted) return;
    setState(() => _addingId = null);
    if (added) {
      _closeCardPicker();
    } else {
      _showProblem('Could not add this card.');
    }
  }

  void _showProblem(String fallback) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ref.read(appControllerProvider).error ?? fallback),
        ),
      );

  void _askRevo(String prompt) {
    sendRevoMessage(context, ref, prompt, openChat: true);
  }

  void _searchChanged(String value) {
    setState(() => _shownIndexCards = _firstIndexCards);
    _searchDebounce?.cancel();
    final query = value.trim();
    if (query.length < 2) {
      setState(() {
        _indexResults = const [];
        _indexSearching = false;
        _indexError = null;
      });
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 300), _searchIndex);
  }

  Future<void> _searchIndex() async {
    final query = _searchController.text.trim();
    if (query.length < 2) return;
    setState(() {
      _indexSearching = true;
      _indexError = null;
    });
    try {
      final results = await ref
          .read(appRepositoryProvider)
          .searchCardIndex(query);
      if (!mounted || _searchController.text.trim() != query) return;
      setState(() {
        _indexResults = results;
        _indexSearching = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _indexSearching = false;
        _indexError =
            'The extended card list is unavailable. You can still add the card manually.';
      });
    }
  }

  Future<void> _addReferenceCard(ReferenceCard card) async {
    final choice = await showCardTermsSheet(context, card);
    if (choice == null || !mounted) return;
    final draft = CustomCardDraft(
      name: card.name,
      issuer: card.issuer,
      network: _supportedNetwork(card.network),
      annualFeeDollars: choice.annualFeeCents ~/ 100,
      rates: choice.rewardRates,
      transferablePoints: choice.transferable,
      bestUse: choice.skipped ? '' : card.rewardsType,
      termsUnknown: choice.skipped,
    );
    await _add(card.id, (controller) => controller.addCustomCard(draft));
  }

  String _supportedNetwork(String value) => switch (value.toLowerCase()) {
    'visa' => 'Visa',
    'mastercard' => 'Mastercard',
    'amex' || 'american express' => 'Amex',
    'discover' => 'Discover',
    _ => 'Other',
  };
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.adding, required this.onPressed});

  final bool adding;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    child: adding
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              semanticsLabel: 'Adding',
            ),
          )
        : const Text('Add'),
  );
}

class _InWalletBadge extends StatelessWidget {
  const _InWalletBadge({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Align(
      alignment: Alignment.centerLeft,
      child: StatusPill(
        label: 'IN YOUR WALLET',
        icon: Icons.check_circle_outline,
        color: context.product.success,
      ),
    ),
  );
}
