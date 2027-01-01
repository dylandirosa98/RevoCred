import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/logic/explore_rewards.dart';
import '../../../core/logic/friendly_error.dart';
import '../../../core/models/explore_rewards.dart';
import '../../../core/state/app_controller.dart';
import '../../../core/theme/app_theme.dart';
import 'explore_rewards_entry.dart';

final exploreRewardsProvider = FutureProvider.autoDispose<ExploreRewards>(
  (ref) => ref.watch(appRepositoryProvider).loadExploreRewards(),
);

/// The client's simulator mockup uses a bolder violet, a white page and plain
/// grey result cards. Scoped here so the rest of the app keeps its palette.
/// On this screen `subtle` is the lavender fill and `raised` the grey one.
ThemeData _simulatorTheme(ThemeData base) {
  final dark = base.brightness == Brightness.dark;
  final app = base.extension<ProductTheme>()!;
  final product = dark
      ? app.copyWith(
          action: const Color(0xFFA476FF),
          subtle: const Color(0xFF2B2042),
          raised: const Color(0xFF211E29),
        )
      : app.copyWith(
          canvas: Colors.white,
          action: const Color(0xFF6F35DB),
          subtle: const Color(0xFFF3EDFF),
          raised: const Color(0xFFF4F4F7),
          border: const Color(0xFFE4E4EB),
        );
  return base.copyWith(
    extensions: [product],
    colorScheme: base.colorScheme.copyWith(primary: product.action),
    // Unstyled text is body copy in muted grey elsewhere; here it is the
    // mockup's near-black titles, airport codes and prices.
    textTheme: base.textTheme.copyWith(
      bodyMedium: base.textTheme.bodyMedium?.copyWith(color: product.ink),
    ),
    scaffoldBackgroundColor: product.canvas,
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: product.canvas,
      surfaceTintColor: Colors.transparent,
      shape: Border(bottom: BorderSide(color: product.border)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: product.action),
    ),
    sliderTheme: base.sliderTheme.copyWith(
      activeTrackColor: product.action,
      inactiveTrackColor: product.border,
      activeTickMarkColor: Colors.transparent,
      inactiveTickMarkColor: Colors.transparent,
      thumbColor: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 16),
      thumbShape: const RoundSliderThumbShape(elevation: 3),
      overlayColor: product.action.withValues(alpha: .12),
      valueIndicatorColor: product.action,
    ),
  );
}

/// The Points Simulator: what the member's own cards earn in a year, then
/// illustrative flight and hotel examples of where those points can go.
/// Laid out after the client's simulator handoff. Nothing here selects or
/// ranks cards.
class ExploreRewardsScreen extends ConsumerWidget {
  const ExploreRewardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Theme(
    data: _simulatorTheme(Theme.of(context)),
    child: Builder(builder: (context) => _screen(context, ref)),
  );

  Widget _screen(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appControllerProvider);
    final data = state.data;
    final rewards = ref.watch(exploreRewardsProvider);
    final wallet = data == null
        ? WalletEarning.example
        : walletEarning(
            data,
            ownWallet: isOwnWallet(data, authenticated: state.isAuthenticated),
          );
    final router = GoRouter.maybeOf(context);
    final canPop = Navigator.canPop(context);
    return Scaffold(
      appBar: AppBar(
        leading: !canPop && router != null
            ? BackButton(onPressed: () => router.go('/home'))
            : null,
        title: const _Wordmark(),
        actions: [
          IconButton(
            key: const ValueKey('explore-help'),
            tooltip: 'How the $pointsSimulatorTitle works',
            icon: const Icon(Icons.help_outline),
            onPressed: () => showExploreRewardsHelp(context),
          ),
        ],
      ),
      body: rewards.when(
        data: (rewards) => _ExploreBody(rewards: rewards, wallet: wallet),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(friendlyError(error), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => ref.invalidate(exploreRewardsProvider),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Plain-language explanation of points value and the "save" figure.
Future<void> showExploreRewardsHelp(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      final product = context.product;
      Widget point(IconData icon, String title, String body) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: product.action),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(body, style: TextStyle(color: product.muted)),
                ],
              ),
            ),
          ],
        ),
      );
      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .88,
            maxWidth: 640,
          ),
          child: SingleChildScrollView(
            key: const ValueKey('explore-help-sheet'),
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'How $pointsSimulatorTitle works',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close help',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                point(
                  Icons.savings_outlined,
                  'Your cards earn points',
                  'Every dollar you spend earns points. Cards earn more in some categories, like dining or travel. Your yearly total comes from your own spending and cards.',
                ),
                point(
                  Icons.balance_outlined,
                  'A point is worth about 1¢',
                  'Cash back and most simple redemptions give about 1¢ per point, so 10,000 points ≈ \$100. We use that as the starting line.',
                ),
                point(
                  Icons.trending_up,
                  'Travel can be worth more',
                  'Booking flights or hotels with points often gets more than 1¢ per point. “Redemption value” shows how much each point gets in this example.',
                ),
                point(
                  Icons.check_circle_outline,
                  'What “Save” means',
                  'Save = cash price − the points’ 1¢ value − any taxes and fees. It is the extra value compared with redeeming at 1¢, not money added to your account.',
                ),
                point(
                  Icons.info_outline,
                  'These are examples',
                  'Prices come from past examples, not live fares or guaranteed award availability. Some programs are only reachable through certain cards and transfer partners.',
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

enum _Tab { flights, hotels }

class _ExploreBody extends StatefulWidget {
  const _ExploreBody({required this.rewards, required this.wallet});
  final ExploreRewards rewards;
  final WalletEarning wallet;

  @override
  State<_ExploreBody> createState() => _ExploreBodyState();
}

class _ExploreBodyState extends State<_ExploreBody> {
  static const _spendStep = 250;
  static const _minSpend = 250;

  /// The handoff opens on Europe, San Francisco → Paris and Park Hyatt Paris.
  static const _startRegion = 'Europe';
  static const _startDestination = 'CDG';

  late int spend;

  /// Null means "use the starting wallet's average rate".
  int? fixedMultiplier;
  var tab = _Tab.flights;
  late String region;
  late String airport;
  String? destination = _startDestination;
  String? hotel;

  WalletEarning get wallet => widget.wallet;
  ExploreRewards get rewards => widget.rewards;

  int get maxSpend {
    final needed = (wallet.monthlySpend / _spendStep).ceil() * _spendStep;
    return needed > 10000 ? needed : 10000;
  }

  int get _startSpend =>
      ((wallet.monthlySpend / _spendStep).round() * _spendStep).clamp(
        _minSpend,
        maxSpend,
      );
  double get multiplier => fixedMultiplier?.toDouble() ?? wallet.multiplier;
  int get annualPoints => simulatedAnnualPoints(
    wallet,
    monthlySpend: spend == _startSpend ? wallet.monthlySpend : spend,
    multiplier: multiplier,
  );
  bool get isStartingView => fixedMultiplier == null && spend == _startSpend;

  /// The wallet pays plain cash back, so amounts are dollars, not points.
  bool get cash => wallet.cashBack;

  /// Who "your" refers to in copy.
  String get _whose => switch (wallet.source) {
    EarningSource.wallet => 'your cards',
    EarningSource.sample => 'the sample wallet',
    EarningSource.example => 'a typical card',
  };

  String get _walletRateLabel => switch (wallet.source) {
    EarningSource.wallet => 'your cards',
    EarningSource.sample => 'sample wallet',
    EarningSource.example => 'typical',
  };

  ExploreRegion get activeRegion =>
      rewards.regions.firstWhere((r) => r.name == region);

  @override
  void initState() {
    super.initState();
    spend = _startSpend;
    region = rewards.regions
        .firstWhere(
          (r) => r.name == _startRegion,
          orElse: () => rewards.regions.first,
        )
        .name;
    airport = rewards.airports.first.code;
  }

  void _reset() => setState(() {
    spend = _startSpend;
    fixedMultiplier = null;
  });

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final textTheme = Theme.of(context).textTheme;
    return SingleChildScrollView(
      key: const ValueKey('explore-rewards'),
      padding: EdgeInsets.fromLTRB(18, 18, 18, 32 + safeBottom),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Eyebrow(
                cash
                    ? 'YOUR CASH BACK. MORE POSSIBILITIES.'
                    : 'YOUR POINTS. MORE POSSIBILITIES.',
                color: product.action,
              ),
              const SizedBox(height: 7),
              Semantics(
                header: true,
                child: const Text(
                  pointsSimulatorTitle,
                  style: TextStyle(
                    fontSize: 27,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.7,
                  ),
                ),
              ),
              const SizedBox(height: 7),
              Text(
                pointsSimulatorSubheading,
                key: const ValueKey('explore-subheading'),
                style: TextStyle(
                  color: product.muted,
                  fontSize: 15,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              _simulator(context),
              const SizedBox(height: 16),
              Row(
                children: [
                  _Sparkle(color: product.action, size: 11, filled: true),
                  const SizedBox(width: 9),
                  const Expanded(
                    child: Text(
                      'This is why your credit card strategy matters.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Divider(height: 34, color: product.border),
              Text(
                cash
                    ? 'Explore What Your Cash Back Can Unlock'
                    : 'Explore What Your Points Can Unlock',
                style: textTheme.titleLarge,
              ),
              const SizedBox(height: 7),
              Text(
                'Now see how rewards can translate into flights and hotel stays around the world.',
                style: TextStyle(color: product.muted, fontSize: 14),
              ),
              const SizedBox(height: 16),
              _SegmentedTrack<_Tab>(
                key: const ValueKey('explore-tab'),
                label: 'Reward type',
                selected: tab,
                options: const [
                  (_Tab.flights, 'Flights'),
                  (_Tab.hotels, 'Hotels'),
                ],
                keyFor: (value) => 'explore-tab-${value.name}',
                onSelected: (value) => setState(() => tab = value),
              ),
              if (tab == _Tab.flights) ...[
                const SizedBox(height: 18),
                _SectionHeader(title: 'Choose your departure airport'),
                const SizedBox(height: 11),
                _SegmentedTrack<String>(
                  label: 'Departure airport',
                  selected: airport,
                  options: [
                    for (final item in rewards.airports) (item.code, item.code),
                  ],
                  keyFor: (code) => 'explore-airport-$code',
                  onSelected: (code) => setState(() => airport = code),
                ),
                const SizedBox(height: 6),
                Text(
                  rewards.airports.firstWhere((a) => a.code == airport).city,
                  style: TextStyle(color: product.muted, fontSize: 12),
                ),
              ],
              const SizedBox(height: 18),
              _SectionHeader(
                title: 'Explore by Region',
                trailing: '${rewards.regions.length} regions',
              ),
              const SizedBox(height: 11),
              _regionGrid(context),
              const SizedBox(height: 18),
              if (tab == _Tab.flights)
                ..._flights(context)
              else
                ..._hotels(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _simulator(BuildContext context) {
    final product = context.product;
    final monthlyPoints = (annualPoints / 12).round();
    final basis = switch (wallet.source) {
      EarningSource.wallet =>
        cash
            ? 'Starting from your wallet: about ${_money(wallet.monthlySpend)} a month on cards, earning ${_rate(wallet.multiplier)}% cash back on average.'
            : 'Starting from your wallet: about ${_money(wallet.monthlySpend)} a month on cards, earning ${_rate(wallet.multiplier)} points per \$1 on average.',
      EarningSource.sample =>
        'Starting from a sample wallet. Create an account or answer a few questions to see your own numbers.',
      EarningSource.example =>
        'Example numbers. Add your spending and cards to see your own.',
    };
    final rateText = fixedMultiplier != null
        ? (cash ? '$fixedMultiplier%' : '${fixedMultiplier}x')
        : '${_rate(wallet.multiplier)}${cash ? '%' : 'x'} · $_walletRateLabel';
    // Few cash-back wallets average more than 3% across all spending.
    final rates = cash ? const [1, 2, 3] : const [1, 2, 3, 4, 5];
    final valueStyle = TextStyle(
      fontWeight: FontWeight.w800,
      fontSize: 15,
      color: product.ink,
    );
    return _Panel(
      key: const ValueKey('explore-simulator'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.drag_indicator, color: product.action, size: 20),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  cash ? 'Simulate your cash back' : 'Simulate your points',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            basis,
            key: const ValueKey('explore-basis'),
            style: TextStyle(color: product.muted, fontSize: 12, height: 1.35),
          ),
          if (isStartingView)
            const SizedBox(height: 16)
          else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('explore-reset-wallet'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                onPressed: _reset,
                icon: const Icon(Icons.restart_alt, size: 18),
                label: Text(
                  wallet.personalized ? 'Back to my numbers' : 'Reset',
                ),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Monthly card spending',
                  style: TextStyle(color: product.muted, fontSize: 13),
                ),
              ),
              Text(
                _money(spend == _startSpend ? wallet.monthlySpend : spend),
                style: valueStyle,
              ),
            ],
          ),
          Slider(
            key: const ValueKey('explore-spend-slider'),
            min: _minSpend.toDouble(),
            max: maxSpend.toDouble(),
            divisions: (maxSpend - _minSpend) ~/ _spendStep,
            value: spend.toDouble(),
            label: _money(spend),
            // At the starting position the screen shows the exact wallet
            // spend; announce that same number.
            semanticFormatterCallback: (value) =>
                '${_money(value.round() == _startSpend ? wallet.monthlySpend : value.round())} a month',
            onChanged: (value) => setState(() => spend = value.round()),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  cash
                      ? 'Average cash back rate'
                      : 'Average rewards multiplier',
                  style: TextStyle(color: product.muted, fontSize: 13),
                ),
              ),
              Text(
                rateText,
                key: const ValueKey('explore-rate'),
                style: valueStyle,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Semantics(
            container: true,
            label: cash
                ? 'Average cash back rate'
                : 'Average rewards multiplier',
            child: Row(
              children: [
                for (final (index, value) in rates.indexed) ...[
                  if (index > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _Pill(
                      key: ValueKey('explore-mult-$value'),
                      label: cash ? '$value%' : '${value}x',
                      selected: fixedMultiplier == value,
                      onTap: () => setState(() => fixedMultiplier = value),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            key: const ValueKey('explore-estimate'),
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: product.subtle,
              borderRadius: BorderRadius.circular(product.radius),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Eyebrow(
                  cash ? 'YOUR ESTIMATED CASH BACK' : 'YOUR ESTIMATED REWARDS',
                  color: product.muted,
                ),
                const SizedBox(height: 12),
                _Metric(
                  label: cash ? 'Annual cash back' : 'Annual points',
                  value: cash
                      ? _money((annualPoints / 100).round())
                      : _count(annualPoints),
                  valueKey: const ValueKey('explore-annual-points'),
                ),
                if (!cash) ...[
                  Divider(height: 26, color: product.border),
                  _Metric(
                    label: 'Potential annual points value',
                    value:
                        '${_money((annualPoints * .01).round())}–${_money((annualPoints * .03).round())}+',
                    valueKey: const ValueKey('explore-value-range'),
                    color: product.action,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    rewards.estimateDisclaimer,
                    style: TextStyle(
                      color: product.muted,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 4),
                  Text(
                    'Estimated from your spending; actual cash back depends on each card\'s terms. Cash back is worth its face value toward any trip.',
                    style: TextStyle(
                      color: product.muted,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                ],
                Divider(height: 26, color: product.border),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        cash ? 'Monthly cash back' : 'Monthly points earned',
                        style: TextStyle(color: product.muted, fontSize: 13),
                      ),
                    ),
                    Text(
                      cash
                          ? _money((annualPoints / 1200).round())
                          : _count(monthlyPoints),
                      key: const ValueKey('explore-monthly-points'),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _regionGrid(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 9.0;
      final columns = constraints.maxWidth >= 520 ? 3 : 2;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final item in rewards.regions)
            SizedBox(
              width: width,
              child: _ChoiceTile(
                key: ValueKey('explore-region-${item.name}'),
                selected: region == item.name,
                padding: const EdgeInsets.all(13),
                onTap: () => setState(() {
                  region = item.name;
                  destination = null;
                  hotel = null;
                }),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tab == _Tab.flights
                            ? _plural(
                                rewards.destinations(item, airport).length,
                                'destination',
                              )
                            : _plural(item.hotels.length, 'hotel'),
                        style: TextStyle(
                          color: context.product.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  List<Widget> _flights(BuildContext context) {
    final product = context.product;
    final options = rewards.destinations(activeRegion, airport);
    if (options.isEmpty) {
      return [
        _SectionHeader(title: region),
        const SizedBox(height: 11),
        Text(
          'No examples from $airport in this region yet.',
          style: TextStyle(color: product.muted),
        ),
      ];
    }
    final selected = options.firstWhere(
      (d) => d.code == destination,
      orElse: () => options.first,
    );
    final fare = rewards.fare(airport, selected.code)!;
    final origin = rewards.airports.firstWhere((a) => a.code == airport);
    return [
      _SectionHeader(title: region, trailing: 'Select destination'),
      const SizedBox(height: 11),
      for (final item in options) ...[
        _ChoiceTile(
          key: ValueKey('explore-destination-${item.code}'),
          selected: item.code == selected.code,
          onTap: () => setState(() => destination = item.code),
          child: Row(
            children: [
              _Sparkle(color: product.muted, size: 12),
              const SizedBox(width: 9),
              Expanded(
                child: Text(item.name, style: const TextStyle(fontSize: 13)),
              ),
              Text(
                item.code,
                style: TextStyle(color: product.muted, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
      const SizedBox(height: 8),
      _Panel(
        key: const ValueKey('explore-flight-result'),
        filled: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _ResultHeader(title: 'ONE-WAY FLIGHT EXAMPLE'),
            const SizedBox(height: 16),
            Row(
              children: [
                _Endpoint(code: airport, caption: 'Departure'),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: Divider(color: product.border)),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            // The glyph points up; fly it toward arrival.
                            child: Transform.rotate(
                              angle: math.pi / 2,
                              child: Icon(
                                Icons.flight,
                                key: const ValueKey('explore-plane'),
                                size: 26,
                                color: product.action,
                              ),
                            ),
                          ),
                          Expanded(child: Divider(color: product.border)),
                        ],
                      ),
                      Text(
                        'ONE WAY',
                        style: TextStyle(
                          color: product.muted,
                          fontSize: 10,
                          letterSpacing: .4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                _Endpoint(code: selected.code, caption: 'Arrival', end: true),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${origin.city} → ${selected.name}',
              key: const ValueKey('explore-route'),
              style: TextStyle(color: product.muted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            // Label left, airline right; stacks when large text won't fit.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 10,
              runSpacing: 2,
              children: [
                Text(
                  'Airline / rewards program',
                  style: TextStyle(color: product.muted, fontSize: 13),
                ),
                Text(
                  fare.airline,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            Divider(height: 26, color: product.border),
            if (cash) ...[
              _CashPrice(cash: fare.cash),
              _Affordability(
                points: fare.cash * 100,
                annualPoints: annualPoints,
                whose: _whose,
                cashBack: true,
              ),
              _TravelCardTip(
                cash: fare.cash,
                points: fare.points,
                fees: fare.fees,
              ),
            ] else ...[
              _Comparison(
                cashLabel: 'Pay cash',
                cash: fare.cash,
                pointsLabel: 'Use points',
                points: fare.points,
                fees: fare.fees,
              ),
              _Summary(cash: fare.cash, points: fare.points, fees: fare.fees),
              _Affordability(
                points: fare.points,
                annualPoints: annualPoints,
                whose: _whose,
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      _Disclaimer(rewards.flightDisclaimer),
    ];
  }

  List<Widget> _hotels(BuildContext context) {
    final product = context.product;
    final options = activeRegion.hotels;
    final selected = options.firstWhere(
      (h) => h.name == hotel,
      orElse: () => options.first,
    );
    return [
      _SectionHeader(title: region, trailing: 'Select hotel'),
      const SizedBox(height: 11),
      for (final item in options) ...[
        _ChoiceTile(
          key: ValueKey('explore-hotel-${item.name}'),
          selected: item.name == selected.name,
          onTap: () => setState(() => hotel = item.name),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.place,
                      style: TextStyle(color: product.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: item.name == selected.name
                    ? product.action
                    : product.muted,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
      const SizedBox(height: 8),
      _Panel(
        key: const ValueKey('explore-hotel-result'),
        filled: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ResultHeader(
              title: 'HOTEL REWARDS EXAMPLE',
              heading: selected.name,
              caption: selected.program,
            ),
            Divider(height: 26, color: product.border),
            if (cash) ...[
              _CashPrice(cash: selected.cash, label: 'Cash price / night'),
              _Affordability(
                points: selected.cash * 100,
                annualPoints: annualPoints,
                whose: _whose,
                unit: 'night',
                cashBack: true,
              ),
              _TravelCardTip(cash: selected.cash, points: selected.points),
            ] else ...[
              _Comparison(
                cashLabel: 'Cash price / night',
                cash: selected.cash,
                pointsLabel: 'Points / night',
                points: selected.points,
              ),
              _Summary(cash: selected.cash, points: selected.points),
              _Affordability(
                points: selected.points,
                annualPoints: annualPoints,
                whose: _whose,
                unit: 'night',
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (!cash) ...[
        Container(
          key: const ValueKey('explore-hotel-tip'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: product.subtle,
            borderRadius: BorderRadius.circular(product.radius),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.lightbulb, color: Color(0xFFE9B41F), size: 20),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Eligible credit card points may also transfer to this hotel’s loyalty program, depending on the card and program.',
                  style: TextStyle(fontSize: 13, height: 1.45),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      _Disclaimer(rewards.hotelDisclaimer),
    ];
  }
}

/// "RevoCred" in the app bar, as in the client's mockup.
class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: 'Revo',
      children: [
        TextSpan(
          text: 'Cred',
          style: TextStyle(color: context.product.action),
        ),
      ],
    ),
    style: const TextStyle(
      fontSize: 23,
      fontWeight: FontWeight.w800,
      letterSpacing: -.9,
    ),
  );
}

/// The mockup's small four-pointed star: an outline beside destinations,
/// filled beside the strategy line.
class _Sparkle extends StatelessWidget {
  const _Sparkle({
    required this.color,
    required this.size,
    this.filled = false,
  });
  final Color color;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _SparklePainter(color: color, filled: filled),
  );
}

class _SparklePainter extends CustomPainter {
  const _SparklePainter({required this.color, required this.filled});
  final Color color;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final radius = size.width / 2 * (i.isEven ? 1 : .42);
      final point =
          center + Offset.fromDirection(math.pi / 4 * i - math.pi / 2, radius);
      i == 0
          ? path.moveTo(point.dx, point.dy)
          : path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
      path..close(),
      Paint()
        ..color = color
        ..strokeWidth = 1.1
        ..strokeJoin = StrokeJoin.round
        ..style = filled ? PaintingStyle.fill : PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_SparklePainter old) =>
      old.color != color || old.filled != filled;
}

/// Small letter-spaced caption, like the handoff's eyebrows.
class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text, {required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      color: color,
      fontSize: 11,
      fontWeight: FontWeight.w800,
      letterSpacing: .9,
    ),
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.trailing});
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      if (trailing != null)
        Text(
          trailing!,
          style: TextStyle(color: context.product.muted, fontSize: 12),
        ),
    ],
  );
}

/// A grey track of equal-width options with the selected one raised, like
/// the handoff's Flights/Hotels and airport switchers.
class _SegmentedTrack<T> extends StatelessWidget {
  const _SegmentedTrack({
    required this.label,
    required this.selected,
    required this.options,
    required this.keyFor,
    required this.onSelected,
    super.key,
  });

  final String label;
  final T selected;

  /// Value and label for each option.
  final List<(T, String)> options;
  final String Function(T) keyFor;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final radius = BorderRadius.circular(9);
    return Semantics(
      container: true,
      label: label,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: product.raised,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            for (final (value, text) in options)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: value == selected,
                  inMutuallyExclusiveGroup: true,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    decoration: BoxDecoration(
                      color: value == selected
                          ? product.surface
                          : Colors.transparent,
                      borderRadius: radius,
                      boxShadow: value == selected
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: .08),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: ValueKey(keyFor(value)),
                        borderRadius: radius,
                        onTap: () => onSelected(value),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 11,
                            horizontal: 6,
                          ),
                          child: Text(
                            text,
                            maxLines: 1,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: value == selected
                                  ? product.ink
                                  : product.muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Rounded multiplier option, like the handoff's 1x–5x pills.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final shape = StadiumBorder(
      side: BorderSide(
        color: selected ? product.action : product.border,
        width: selected ? 1.5 : 1,
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected ? product.subtle : product.surface,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? product.action : product.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A selectable card: region, destination or hotel. Selected ones get a
/// thicker accent border and a light tint, as in the handoff.
class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.selected,
    required this.onTap,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
    super.key,
  });
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(11),
      side: BorderSide(
        color: selected ? product.action : product.border,
        width: selected ? 2 : 1,
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected ? product.subtle : product.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          // Keep the content in place when the border thickens.
          child: Padding(
            padding: selected ? padding - const EdgeInsets.all(1) : padding,
            child: child,
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.filled = false, super.key});
  final Widget child;

  /// Borderless grey card, used for the flight and hotel results.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: filled ? product.raised : product.surface,
        borderRadius: BorderRadius.circular(product.radius),
        border: filled ? null : Border.all(color: product.border),
      ),
      child: child,
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    this.valueKey,
    this.color,
  });
  final String label;
  final String value;
  final Key? valueKey;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: product.muted, fontSize: 13)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            key: valueKey,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: -.6,
              color: color ?? product.ink,
            ),
          ),
        ),
      ],
    );
  }
}

class _ResultHeader extends StatelessWidget {
  const _ResultHeader({required this.title, this.heading, this.caption});
  final String title;
  final String? heading;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Eyebrow(title, color: product.muted),
              if (heading != null) ...[
                const SizedBox(height: 6),
                Text(
                  heading!,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
              if (caption != null) ...[
                const SizedBox(height: 2),
                Text(
                  caption!,
                  style: TextStyle(color: product.muted, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: product.surface,
            border: Border.all(color: product.border),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            'Illustrative',
            style: TextStyle(color: product.muted, fontSize: 11),
          ),
        ),
      ],
    );
  }
}

class _Endpoint extends StatelessWidget {
  const _Endpoint({
    required this.code,
    required this.caption,
    this.end = false,
  });
  final String code;
  final String caption;
  final bool end;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 120),
    child: Column(
      crossAxisAlignment: end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          code,
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -.6,
          ),
        ),
        Text(
          caption,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: context.product.muted, fontSize: 12),
        ),
      ],
    ),
  );
}

/// Cash price, an "OR" marker, then the points price, as in the handoff.
class _Comparison extends StatelessWidget {
  const _Comparison({
    required this.cashLabel,
    required this.cash,
    required this.pointsLabel,
    required this.points,
    this.fees,
  });
  final String cashLabel;
  final int cash;
  final String pointsLabel;
  final int points;
  final int? fees;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final small = TextStyle(color: product.muted, fontSize: 12);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(cashLabel, style: small),
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  _money(cash),
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.6,
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(
          width: 35,
          height: 35,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: product.surface,
            shape: BoxShape.circle,
            border: Border.all(color: product.border),
          ),
          child: Text(
            'OR',
            style: TextStyle(
              color: product.muted,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(pointsLabel, style: small),
              const SizedBox(height: 5),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 5,
                children: [
                  Text(
                    _count(points),
                    key: const ValueKey('explore-points-price'),
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.5,
                      color: product.action,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      '(${_money(pointsBaselineDollars(points))})',
                      style: small,
                    ),
                  ),
                ],
              ),
              if (fees != null && fees! > 0)
                Text(
                  '+ ${_money(fees!)} taxes & fees',
                  textAlign: TextAlign.right,
                  style: small,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.cash, required this.points, this.fees = 0});
  final int cash;
  final int points;
  final int fees;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final extra = extraValueDollars(cash: cash, points: points, fees: fees);
    final cents = redemptionCentsPerPoint(
      cash: cash,
      points: points,
      fees: fees,
    );
    final good = extra > 0.005;
    final afterFees = fees > 0 ? ' after fees' : '';
    final message = good
        ? 'Save ${_money(extra)} by booking with points'
        : extra < -0.005
        ? '${_money(extra.abs())} below the points baseline$afterFees'
        : 'Equal to the points baseline$afterFees';
    final explain = good
        ? cents >= 1.95
              ? 'About ${cents.toStringAsFixed(1)}× the value of using points as 1¢ cash back.'
              : 'More value than using points as 1¢ cash back.'
        : 'Paying cash is the better deal for this one — your points go further on other trips.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: 26, color: product.border),
        Row(
          children: [
            Expanded(
              child: Text(
                'Redemption value',
                style: TextStyle(color: product.muted, fontSize: 13),
              ),
            ),
            Text(
              '${cents.toStringAsFixed(2)}¢ / point',
              key: const ValueKey('explore-redemption-value'),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          key: const ValueKey('explore-savings-box'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: (good ? product.success : product.warning).withValues(
              alpha: .1,
            ),
            borderRadius: BorderRadius.circular(product.radius),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                good ? Icons.check_circle_outline : Icons.info_outline,
                color: good ? product.success : product.warning,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message,
                      key: const ValueKey('explore-savings'),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      explain,
                      style: TextStyle(color: product.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Ties the example back to the wallet's own earning: how many of these
/// trips or nights a year, and how long one takes to earn.
class _Affordability extends StatelessWidget {
  const _Affordability({
    required this.points,
    required this.annualPoints,
    required this.whose,
    this.unit = 'trip',
    this.cashBack = false,
  });

  /// Points needed, or for cash back the price in cents.
  final int points;
  final int annualPoints;
  final String whose;
  final String unit;
  final bool cashBack;

  @override
  Widget build(BuildContext context) {
    if (annualPoints <= 0) return const SizedBox.shrink();
    final product = context.product;
    final months = monthsToEarn(points, annualPoints);
    final perYear = annualPoints ~/ points;
    final timing = months < 1
        ? 'less than a month'
        : months < 1.5
        ? 'about 1 month'
        : 'about ${months.round()} months';
    final plural = perYear == 1 ? unit : '${unit}s';
    final earn = cashBack ? 'enough cash back' : 'enough';
    final text = perYear >= 1
        ? 'With $whose, you earn $earn for this $unit in $timing — about $perYear $plural a year.'
        : 'With $whose, this $unit takes $timing of earning${cashBack ? ' cash back' : ''}.';
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: product.subtle,
        borderRadius: BorderRadius.circular(product.radius),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.calendar_month_outlined, color: product.action, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              key: const ValueKey('explore-affordability'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// The cash price of an example, for a cash-back wallet.
class _CashPrice extends StatelessWidget {
  const _CashPrice({required this.cash, this.label = 'Cash price'});
  final int cash;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(label, style: TextStyle(color: context.product.muted)),
      ),
      Text(
        _money(cash),
        key: const ValueKey('explore-cash-price'),
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
      ),
    ],
  );
}

/// For a cash-back wallet: what travel points would get on the same booking.
class _TravelCardTip extends StatelessWidget {
  const _TravelCardTip({
    required this.cash,
    required this.points,
    this.fees = 0,
  });
  final int cash;
  final int points;
  final int fees;

  @override
  Widget build(BuildContext context) {
    final cents = redemptionCentsPerPoint(
      cash: cash,
      points: points,
      fees: fees,
    );
    if (cents < 1.2) return const SizedBox.shrink();
    final product = context.product;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lightbulb_outline, color: product.action, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'With travel points instead, this booking gets about ${cents.toStringAsFixed(1)}¢ a point, versus 1¢ for cash back. A travel card could stretch your rewards further.',
              key: const ValueKey('explore-travel-tip'),
              style: TextStyle(color: product.muted, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(color: context.product.muted, fontSize: 12, height: 1.5),
  );
}

String _plural(int count, String noun) =>
    '$count ${count == 1 ? noun : '${noun}s'}';

/// A blended rate for display, e.g. `1.8`.
String _rate(double value) =>
    formatMultiplier(value).replaceFirst(RegExp(r'x$'), '');

String _money(num value) {
  final whole = value == value.roundToDouble();
  final fixed = value.abs().toStringAsFixed(whole ? 0 : 2);
  final parts = fixed.split('.');
  final grouped = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '${value < 0 ? '-' : ''}\$$grouped${parts.length > 1 ? '.${parts[1]}' : ''}';
}

String _count(int value) => value.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);
