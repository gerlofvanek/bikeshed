import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/fiat.dart';
import '../models/smart_buy.dart';
import '../models/wallet.dart';
import '../providers/app_state.dart';
import '../services/node_stream.dart';
import '../theme.dart';
import '../util/decimals.dart';
import '../util/ids.dart';
import '../util/layout.dart';
import '../widgets/coin_icon.dart';
import '../widgets/confirm_row.dart';
import '../widgets/decimal_input_formatter.dart';
import '../widgets/fiat_amount.dart';
import '../widgets/pair_chart.dart';
import '../widgets/prompts.dart';
import 'offer_detail_screen.dart';

class SmartBuyScreen extends StatefulWidget {
  const SmartBuyScreen({super.key});

  @override
  State<SmartBuyScreen> createState() => _SmartBuyScreenState();
}

class _SmartBuyScreenState extends State<SmartBuyScreen> {
  final _payController = TextEditingController();
  final _receiveController = TextEditingController();
  final _slipController = TextEditingController(text: '5');
  final _maxBidsController = TextEditingController(text: '15');
  final _legTimeoutController = TextEditingController(text: '10');

  Wallet? _payCoin;
  Wallet? _receiveCoin;
  RateAnchor _anchor = RateAnchor.market;

  FillMode _mode = FillMode.spend;
  bool _spendMax = false;

  bool _amountsInFiat = false;

  BuyPlan? _plan;
  bool _planning = false;
  bool _placing = false;
  bool _showSkipped = false;
  bool _showLegs = false;

  /// The node drops its rate ceiling for picked offers.
  final Set<String> _picked = {};
  bool _picking = false;
  bool _manual = false;

  List<String> _plannedPick = const [];
  bool _showAdvanced = false;
  String? _error;

  String? _retryPlanId;
  int _retryLegCount = 0;

  static const _payCoinKey = 'smart_buy_pay_coin';
  static const _receiveCoinKey = 'smart_buy_receive_coin';
  static const _amountsInFiatKey = 'smart_buy_amounts_in_fiat';
  static const _anchorKey = 'smart_buy_anchor';
  static const _slipKey = 'smart_buy_slip';
  static const _maxBidsKey = 'smart_buy_max_bids';
  static const _legTimeoutKey = 'smart_buy_leg_timeout';

  int? _rememberedPayId;
  int? _rememberedReceiveId;

  bool _restoring = true;

  late final ValueNotifier<PlanShortfall?> _retryRequest;
  late final StreamSubscription<OfferEvent> _offerSub;
  late final StreamSubscription<void> _connectSub;
  Timer? _replanTimer;

  @override
  void initState() {
    super.initState();
    _restoreChoices();
    final state = context.read<AppState>();
    _retryRequest = state.smartBuyRetry;
    _retryRequest.addListener(_takeRetryRequest);
    _offerSub = state.offerEvents.listen(_onOfferEvent);
    _connectSub = state.streamConnected.listen((_) => _scheduleReplan());
  }

  void _onOfferEvent(OfferEvent event) {
    final plan = _plan;
    if (plan == null) return;
    final relevant = event.coinFrom == null
        ? plan.legs.any((l) => l.offerId == event.offerId) ||
            (_picking &&
                plan.excluded.any((e) => e.offerId == event.offerId))
        : event.coinFrom == _receiveCoin?.id && event.coinTo == _payCoin?.id;
    if (relevant) _scheduleReplan();
  }

  void _scheduleReplan() {
    if (_plan == null) return;
    _replanTimer?.cancel();
    _replanTimer = Timer(const Duration(milliseconds: 1500), () {
      if (_plan != null && !_busy) _findFill(keepPlan: true);
    });
  }

  void _takeRetryRequest() {
    final request = _retryRequest.value;
    if (request == null) return;
    _retryRequest.value = null;

    final wallets = context.read<AppState>().wallets;
    Wallet? coin(String name) {
      for (final w in wallets) {
        if (w.name == name || w.ticker == name) return w;
      }
      return null;
    }

    setState(() {
      _payCoin = coin(request.coinTo) ?? _payCoin;
      _receiveCoin = coin(request.coinFrom) ?? _receiveCoin;
      _mode = FillMode.receive;
      _spendMax = false;
      // Forced to coin: a retry is for an exact coin amount.
      _amountsInFiat = false;
      _receiveController.text = request.amountLabel;
      _payController.clear();
      _plan = null;
      _error = null;
      _retryPlanId = request.planId;
      _retryLegCount = request.legCount;
      _clearPick();
    });
    _rememberPair();
    _findFill();
  }

  Future<void> _restoreChoices() async {
    int? pay;
    int? receive;
    var inFiat = false;
    var anchor = RateAnchor.market;
    final numbers = <String, TextEditingController>{
      _slipKey: _slipController,
      _maxBidsKey: _maxBidsController,
      _legTimeoutKey: _legTimeoutController,
    };
    final stored = <TextEditingController, String>{};
    try {
      final prefs = await SharedPreferences.getInstance();
      pay = prefs.getInt(_payCoinKey);
      receive = prefs.getInt(_receiveCoinKey);
      inFiat = prefs.getBool(_amountsInFiatKey) ?? false;
      anchor = RateAnchor.fromWire(prefs.getString(_anchorKey));
      for (final entry in numbers.entries) {
        final text = prefs.getString(entry.key);
        if (text != null && text.isNotEmpty) stored[entry.value] = text;
      }
    } catch (_) {
    }
    if (!mounted) return;
    setState(() {
      _rememberedPayId = pay;
      _rememberedReceiveId = receive;
      _amountsInFiat = inFiat;
      _anchor = anchor;
      stored.forEach((controller, text) => controller.text = text);
      _restoring = false;
    });
  }

  Future<void> _remember(
      Future<void> Function(SharedPreferences prefs) write) async {
    try {
      await write(await SharedPreferences.getInstance());
    } catch (_) {}
  }

  void _rememberPair() {
    final pay = _payCoin;
    final receive = _receiveCoin;
    if (pay == null || receive == null) return;
    _remember((prefs) async {
      await prefs.setInt(_payCoinKey, pay.id);
      await prefs.setInt(_receiveCoinKey, receive.id);
    });
  }

  @override
  void dispose() {
    _retryRequest.removeListener(_takeRetryRequest);
    _offerSub.cancel();
    _connectSub.cancel();
    _replanTimer?.cancel();
    _payController.dispose();
    _receiveController.dispose();
    _slipController.dispose();
    _maxBidsController.dispose();
    _legTimeoutController.dispose();
    super.dispose();
  }

  void _invalidatePlan() {
    if (_plan != null || _error != null) {
      setState(() {
        _plan = null;
        _error = null;
      });
    }
  }

  /// Rounds down so a computed amount never exceeds its balance.
  String _fmt(double value) =>
      value <= 0 ? '0' : plainAmount((value * 1e8).floor() / 1e8);

  int _boundedInt(
          TextEditingController controller, int fallback, int min, int max) =>
      (int.tryParse(controller.text.trim()) ?? fallback).clamp(min, max);

  double _balanceOf(Wallet? w) =>
      w == null ? 0 : (double.tryParse(w.balance) ?? 0);

  FiatConversion? _conversionFor(AppState state, Wallet? coin) {
    final currency = state.fiatCurrency;
    if (currency == null || coin == null) return null;
    final rate = state.fiatValue(coin.ticker, 1);
    if (rate == null || rate <= 0) return null;
    return FiatConversion(currency, rate);
  }

  bool _inFiat(AppState state) => _amountsInFiat && state.fiatCurrency != null;

  String? _forBox(
      AppState state, FiatConversion? conversion, String coinAmount) {
    if (!_inFiat(state)) return coinAmount;
    return conversion?.toFiat(coinAmount);
  }

  String _noPrice(AppState state, Wallet coin) =>
      'No ${state.fiatCurrency?.ticker ?? 'fiat'} price for ${coin.symbol} '
      'right now — switch to coin amounts.';

  void _setAmountsInFiat(bool toFiat) {
    if (toFiat == _amountsInFiat) return;
    final state = context.read<AppState>();
    final pay = _conversionFor(state, _payCoin);
    final receive = _conversionFor(state, _receiveCoin);
    setState(() {
      _amountsInFiat = toFiat;
      _error = null;
      _rewriteBox(_payController, pay, toFiat);
      _rewriteBox(_receiveController, receive, toFiat);
    });
    _remember((prefs) => prefs.setBool(_amountsInFiatKey, toFiat));
  }

  void _rewriteBox(
      TextEditingController controller, FiatConversion? conversion, bool toFiat) {
    final text = controller.text.trim();
    if (double.tryParse(text) == null) return;
    if (conversion == null) {
      controller.clear();
      return;
    }
    controller.text =
        toFiat ? conversion.toFiat(text) : conversion.toCoin(text, fromFiat: true);
  }

  void _setPayFraction(double fraction) {
    final balance = _balanceOf(_payCoin);
    if (balance <= 0) return;
    if (fraction >= 1) {
      _payController.clear();
      _receiveController.clear();
      setState(() {
        _mode = FillMode.spend;
        _spendMax = true;
        _plan = null;
        _error = null;
        _clearPick();
      });
      _findFill();
      return;
    }
    final amount = balance * fraction;
    final state = context.read<AppState>();
    final text = _forBox(
        state, _conversionFor(state, _payCoin), _fmt(amount));
    if (text == null) {
      setState(() => _error = _noPrice(state, _payCoin!));
      return;
    }
    _payController.text = text;
    _receiveController.clear();
    _typed(FillMode.spend);
    _findFill();
  }

  void _typed(FillMode mode) => setState(() {
        _mode = mode;
        _spendMax = false;
        _plan = null;
        _error = null;
      });

  bool get _busy => _planning || _placing;

  void _submit() {
    if (!_busy) _findFill();
  }

  void _setPair(Wallet? pay, Wallet? receive) {
    setState(() {
      _payCoin = pay;
      _receiveCoin = receive;
      _spendMax = false;
      _plan = null;
      _error = null;
      _retryPlanId = null;
      _clearPick();
    });
    _rememberPair();
  }

  void _flipCoins() {
    _payController.clear();
    _receiveController.clear();
    _setPair(_receiveCoin, _payCoin);
  }

  void _syncCoins(List<Wallet> wallets) {
    if (wallets.isEmpty) return;

    Wallet? byId(int? id) {
      for (final w in wallets) {
        if (w.id == id) return w;
      }
      return null;
    }

    _payCoin = byId(_payCoin?.id ?? _rememberedPayId);
    _receiveCoin = byId(_receiveCoin?.id ?? _rememberedReceiveId);
    if (_payCoin != null && _receiveCoin != null) return;
    if (_restoring) return;

    final sorted = [...wallets]
      ..sort((a, b) => _balanceOf(b).compareTo(_balanceOf(a)));
    _payCoin ??= sorted.firstWhere(
      (w) => w.id != _receiveCoin?.id,
      orElse: () => sorted.first,
    );
    _receiveCoin ??= sorted.firstWhere(
      (w) => w.id != _payCoin!.id,
      orElse: () => sorted.first,
    );
  }

  Future<void> _findFill({bool keepPlan = false}) async {
    final pay = _payCoin;
    final receive = _receiveCoin;
    if (pay == null || receive == null) return;
    if (pay.id == receive.id) {
      setState(() => _error = 'Pick two different coins.');
      return;
    }

    final appState = context.read<AppState>();
    final spending = _mode == FillMode.spend;
    final spendMax = spending && _spendMax;
    final typed = (spending ? _payController : _receiveController).text.trim();
    final fiatTarget = !spendMax && _inFiat(appState);
    final targetConversion = fiatTarget
        ? await appState.tradingConversion((spending ? pay : receive).ticker)
        : null;
    if (!mounted) return;
    final payConversion = _conversionFor(appState, pay);
    final receiveConversion = _conversionFor(appState, receive);
    if (fiatTarget && targetConversion == null) {
      setState(() => _error = _noPrice(appState, spending ? pay : receive));
      return;
    }
    final target = targetConversion?.toCoin(typed, fromFiat: true) ?? typed;
    if (!spendMax && (target.isEmpty || (double.tryParse(target) ?? 0) <= 0)) {
      setState(() => _error = 'Enter an amount to spend or to receive.');
      return;
    }

    setState(() {
      _planning = true;
      _error = null;
      if (!keepPlan) {
        _plan = null;
        _showSkipped = false;
        _showLegs = false;
        _picking = false;
      }
    });

    try {
      final plan = await context.read<AppState>().planSmartBuy(
            coinFrom: receive.id,
            coinTo: pay.id,
            receiveAmount: spending ? null : target,
            spendAmount: spending && !spendMax ? target : null,
            spendMax: spendMax,
            anchor: _anchor,
            slipPercent: double.tryParse(_slipController.text.trim()) ?? 5.0,
            // The node clamps the upper end to what the spend coin can lock in one tx.
            maxBids: _boundedInt(_maxBidsController, 15, 1, 100),
            manualOffers: _manual ? _plannedPick : const [],
          );
      if (!mounted || (keepPlan && _plan == null)) return;
      setState(() {
        _plan = plan;
        if (_picking) {
          final listed = {
            ...plan.legs.map((l) => l.offerId),
            ...plan.excluded.map((e) => e.offerId),
          };
          _picked.retainAll(listed);
        }
        if (spendMax) {
          _payController.text =
              _forBox(appState, payConversion, plan.totalSpend) ?? '';
        }
        if (spending) {
          _receiveController.text =
              _forBox(appState, receiveConversion, plan.netReceive) ?? '';
        } else {
          _payController.text =
              _forBox(appState, payConversion, plan.totalSpend) ?? '';
        }
      });
    } catch (e) {
      if (!mounted || (keepPlan && _plan == null)) return;
      setState(() {
        _plan = null;
        _error = e.toString();
      });
    } finally {
      if (mounted) setState(() => _planning = false);
    }
  }

  Future<void> _placeBids() async {
    final plan = _plan;
    if (plan == null || plan.isEmpty) return;

    final confirmed = await confirm(
      context,
      title: 'Place bids',
      action: 'Place bids',
      actionColor: AppColors.success,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Place ${plan.numBids} bid${plan.numBids == 1 ? '' : 's'} across '
            '${plan.numBids} offer${plan.numBids == 1 ? '' : 's'}.',
            style: const TextStyle(color: AppColors.textMuted),
          ),
          const SizedBox(height: 12),
          ConfirmRow('You pay', '${plan.totalSpend} ${plan.coinTo}'),
          ConfirmRow('Redeem fees', '~${plan.fees} ${plan.coinFrom}'),
          ConfirmRow('You receive', '~${plan.netReceive} ${plan.coinFrom}'),
          const SizedBox(height: 12),
          const Text(
            'Each leg is a normal atomic swap. Legs succeed or fail '
            'independently.',
            style: TextStyle(color: AppColors.textFaint, fontSize: 13),
          ),
        ],
      ),
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _placing = true;
      _error = null;
    });

    final state = context.read<AppState>();
    final retryPlanId = _retryPlanId;

    try {
      final result = await state.placeSmartBuy(
            plan,
            planId: retryPlanId,
            // The node rejects under a minute; a retry keeps its plan's timeout.
            legTimeoutMinutes: _boundedInt(_legTimeoutController, 10, 1, 1440),
          );
      if (retryPlanId != null && result.placedCount > 0) {
        state.noteRetryPlaced(retryPlanId, _retryLegCount);
      }
      if (!mounted) return;
      _clearPlaced();
      final failed = result.failed.length;
      toast(
        context,
        failed == 0
            ? 'Placed ${result.placedCount} bid${result.placedCount == 1 ? '' : 's'}'
            : 'Placed ${result.placedCount}, $failed failed: '
                '${result.failed.first.error}',
        color: failed == 0 ? AppColors.success : AppColors.warning,
        duration: Duration(seconds: failed == 0 ? 3 : 8),
      );
    } on TimeoutException {
      state.loadBids();
      state.loadWallets();
      if (!mounted) return;
      _clearPlaced();
      toast(
        context,
        'No answer from the node yet — it may still be placing these bids. '
        'Check Swaps before planning again.',
        color: AppColors.warning,
        duration: const Duration(seconds: 12),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  void _clearPlaced() => setState(() {
        _retryPlanId = null;
        _plan = null;
        _payController.clear();
        _receiveController.clear();
      });

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final coins = state.wallets.where((w) => w.canSwap).toList();
    _syncCoins(coins);

    if (coins.isEmpty) {
      if (state.walletsState == LoadState.loading) {
        return Center(child: CircularProgressIndicator(color: AppColors.accent));
      }
      final error = state.walletsError;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                error != null
                    ? Icons.error_outline
                    : Icons.account_balance_wallet_outlined,
                color: error != null ? AppColors.danger : AppColors.textFaint,
                size: 48,
              ),
              const SizedBox(height: 12),
              Text(
                error ?? 'No wallets available',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textMuted),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () => state.loadWallets(),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => state.loadWallets(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24 + navBarClearance),
        children: [
          _header(),
          const SizedBox(height: 16),
          _panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _amountSection(
                  label: 'You pay',
                  wallets: coins,
                  selected: _payCoin,
                  controller: _payController,
                  isPaySide: true,
                  onCoinChanged: (w) => _setPair(
                      w, _receiveCoin?.id == w.id ? _payCoin : _receiveCoin),
                ),
                _flipDivider(),
                _amountSection(
                  label: 'You receive',
                  wallets: coins,
                  selected: _receiveCoin,
                  controller: _receiveController,
                  isPaySide: false,
                  onCoinChanged: (w) => _setPair(
                      _payCoin?.id == w.id ? _receiveCoin : _payCoin, w),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _limitsCard(),
          const SizedBox(height: 16),
          if (_error != null) ...[
            _notice(_error!, AppColors.danger, Icons.error_outline),
            const SizedBox(height: 12),
          ],
          if (_retryPlanId != null) ...[
            _notice('Filling the shortfall on an earlier buy. These bids join '
                'it rather than starting a new one.',
                AppColors.accent, Icons.link),
            const SizedBox(height: 12),
          ],
          _bigButton(
              AppColors.accent,
              _planning,
              Icons.travel_explore,
              _planning ? 'Searching...' : 'Find the cheapest fill',
              _findFill),
          if (state.smartBuyChart &&
              _payCoin != null &&
              _receiveCoin != null &&
              _payCoin!.id != _receiveCoin!.id)
            PairChart(
              coinFrom: _receiveCoin!.id,
              coinTo: _payCoin!.id,
              unit: '${_payCoin!.label}/${_receiveCoin!.label}',
              mark: double.tryParse(_plan?.avgRate ?? ''),
              frame: (chart) => Padding(
                padding: const EdgeInsets.only(top: 16),
                child: _panel(chart),
              ),
            ),
          if (_plan != null) ...[
            const SizedBox(height: 16),
            _planPreview(_plan!),
          ],
        ],
      ),
    );
  }

  Widget _header() {
    final currency = context.watch<AppState>().fiatCurrency;
    return Row(
      children: [
        const Text(
          'Smart Buy',
          style: TextStyle(
              color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: AppColors.warning),
          ),
          child: const Text('BETA',
              style: TextStyle(
                  color: AppColors.warning, fontSize: 12, fontWeight: FontWeight.bold)),
        ),
        const Spacer(),
        if (currency != null)
          FiatUnitToggle(
            coinTicker: 'Coin',
            fiatTicker: currency.ticker,
            inFiat: _amountsInFiat,
            onSelect: _setAmountsInFiat,
          ),
      ],
    );
  }

  Widget _panel(Widget child,
      {EdgeInsets padding = const EdgeInsets.all(16)}) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.card, AppColors.surface],
        ),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.3)),
      ),
      child: child,
    );
  }

  Widget _amountSection({
    required String label,
    required List<Wallet> wallets,
    required Wallet? selected,
    required TextEditingController controller,
    required bool isPaySide,
    required ValueChanged<Wallet> onCoinChanged,
  }) {
    final isTarget =
        (_mode == FillMode.spend) == isPaySide;
    final state = context.watch<AppState>();
    final conversion = _conversionFor(state, selected);
    final inFiat = _inFiat(state);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(label,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
            const Spacer(),
            if (isPaySide && selected != null)
              Text(
                'Balance ${selected.balance} ${selected.label}',
                style: const TextStyle(color: AppColors.textFaint, fontSize: 12),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _coinChip(wallets, selected, onCoinChanged),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: controller,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: const [DecimalInputFormatter()],
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => _submit(),
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: isTarget ? Colors.white : AppColors.textMuted,
                  fontSize: 26,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: '0.0',
                  suffixText:
                      inFiat ? state.fiatCurrency?.ticker : selected?.symbol,
                  suffixStyle: const TextStyle(
                      color: AppColors.textFaint, fontSize: 13),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  isDense: true,
                ),
                onChanged: (_) {
                  (isPaySide ? _receiveController : _payController).clear();
                  _typed(isPaySide ? FillMode.spend : FillMode.receive);
                },
              ),
            ),
          ],
        ),
        if (conversion != null && selected != null)
          Align(
            alignment: Alignment.centerRight,
            child: FiatCounterpart(
              text: controller.text,
              coinLabel: selected.label,
              conversion: conversion,
              inFiat: inFiat,
            ),
          ),
        if (isPaySide) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              for (final entry in const {
                '25%': 0.25,
                '50%': 0.5,
                '75%': 0.75,
                'Max': 1.0,
              }.entries) ...[
                Expanded(
                  child: TextButton(
                    onPressed: !_busy && _balanceOf(selected) > 0
                        ? () => _setPayFraction(entry.value)
                        : null,
                    style: TextButton.styleFrom(
                      backgroundColor: AppColors.bg.withValues(alpha: 0.45),
                      foregroundColor: AppColors.textMuted,
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 32),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(entry.key,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ),
                if (entry.key != 'Max') const SizedBox(width: 8),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _coinChip(List<Wallet> wallets, Wallet? selected,
      ValueChanged<Wallet> onCoinChanged) {
    Widget coin(Wallet w, double iconSize, String text) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CoinIcon(coinName: w.name, size: iconSize),
            const SizedBox(width: 8),
            Text(text),
          ],
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 8, 6),
      decoration: BoxDecoration(
        color: AppColors.bg.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(24),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: selected?.id,
          isDense: true,
          dropdownColor: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          icon: const Icon(Icons.expand_more,
              color: AppColors.textMuted, size: 20),
          style: const TextStyle(
              color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
          selectedItemBuilder: (_) =>
              [for (final w in wallets) coin(w, 26, w.label)],
          items: [
            for (final w in wallets)
              DropdownMenuItem(value: w.id, child: coin(w, 22, w.name)),
          ],
          onChanged: (id) => onCoinChanged(
            wallets.firstWhere((w) => w.id == id),
          ),
        ),
      ),
    );
  }

  Widget _flipDivider() {
    return SizedBox(
      height: 52,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Divider(height: 1, color: AppColors.border.withValues(alpha: 0.25)),
          Material(
            color: AppColors.accent,
            shape: const CircleBorder(),
            elevation: 4,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _flipCoins,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.swap_vert,
                    color: AppColors.onAccent, size: 22),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _limitsCard() {
    return _panel(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text("Don't pay more than",
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
              const Spacer(),
              TextButton.icon(
                onPressed: () =>
                    setState(() => _showAdvanced = !_showAdvanced),
                icon: Icon(
                  _showAdvanced ? Icons.expand_less : Icons.expand_more,
                  size: 16,
                  color: AppColors.textMuted,
                ),
                label: const Text('Advanced',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 28)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: SegmentedButton<RateAnchor>(
                  segments: const [
                    ButtonSegment(
                        value: RateAnchor.market, label: Text('Market')),
                    ButtonSegment(
                        value: RateAnchor.best, label: Text('Best offer')),
                  ],
                  selected: {_anchor},
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    textStyle: WidgetStateProperty.all(const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700)),
                    foregroundColor:
                        WidgetStateProperty.resolveWith((states) =>
                            states.contains(WidgetState.selected)
                                ? AppColors.onAccent
                                : AppColors.textMuted),
                    side: WidgetStateProperty.all(
                        const BorderSide(color: AppColors.textFaint)),
                    backgroundColor:
                        WidgetStateProperty.resolveWith((states) =>
                            states.contains(WidgetState.selected)
                                ? AppColors.accent
                                : Colors.transparent),
                    visualDensity: VisualDensity.compact,
                  ),
                  onSelectionChanged: (s) {
                    setState(() {
                      _anchor = s.first;
                      _plan = null;
                      _error = null;
                    });
                    _remember((prefs) => prefs.setString(_anchorKey, _anchor.name));
                  },
                ),
              ),
              const SizedBox(width: 8),
              const Text('+',
                  style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 15,
                      fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              SizedBox(
                width: 64,
                child: _numberField(_slipController, '%', _slipKey),
              ),
            ],
          ),
          if (_showAdvanced) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _labelledField(
                    'Split over at most',
                    _maxBidsController,
                    'bids',
                    _maxBidsKey,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _labelledField(
                    'Max wait for legs',
                    _legTimeoutController,
                    'minutes',
                    _legTimeoutKey,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Some coins cap the number of bids lower; the node clamps it.',
              style: TextStyle(color: AppColors.textFaint, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _labelledField(String label, TextEditingController controller,
      String suffix, String rememberAs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
        const SizedBox(height: 4),
        _numberField(controller, suffix, rememberAs),
      ],
    );
  }

  Widget _numberField(
      TextEditingController controller, String suffix, String rememberAs) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: const [DecimalInputFormatter()],
      textInputAction: TextInputAction.go,
      onSubmitted: (_) => _submit(),
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        suffixText: suffix,
        suffixStyle: const TextStyle(color: AppColors.textFaint, fontSize: 12),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        isDense: true,
      ),
      onChanged: (value) {
        _invalidatePlan();
        _remember((prefs) => prefs.setString(rememberAs, value));
      },
    );
  }

  Widget _bigButton(Color color, bool busy, IconData icon, String label,
      VoidCallback onPressed) {
    return SizedBox(
      height: 50,
      child: ElevatedButton.icon(
        onPressed: _busy ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: AppColors.onAccent,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        icon: busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : Icon(icon, size: 18),
        label: Text(label),
      ),
    );
  }

  Widget _planPreview(BuyPlan plan) {
    if (plan.isEmpty) {
      return _notice(
        'No offers could fill this at your limit. Raise the percentage, '
        'switch the anchor to the best offer, or ask for less.',
        AppColors.warning,
        Icons.info_outline,
      );
    }

    final vsMarket = plan.pctVsMarket;
    final pay = _payCoin!.label;
    final receive = _receiveCoin!.label;
    final payRate = _fmt(double.parse(plan.avgRate));
    final receiveRate = _fmt(
        double.parse(plan.totalReceive) / double.parse(plan.totalSpend));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConfirmRow('Average pay rate', '$payRate $pay/$receive'),
              ConfirmRow('Average receive rate', '$receiveRate $receive/$pay'),
              ConfirmRow(
                'Against market',
                vsMarket == null
                    ? '—'
                    : '${vsMarket > 0 ? '+' : ''}'
                        '${vsMarket.toStringAsFixed(2)}%',
                color: vsMarket == null
                    ? null
                    : (vsMarket <= 0 ? AppColors.success : AppColors.danger),
              ),
              ConfirmRow('Bids', '${plan.numBids}'),
              const Divider(height: 20),
              ConfirmRow('You send', '${plan.totalSpend} ${plan.coinTo}'),
              ConfirmRow('You receive (gross)',
                  '${plan.totalReceive} ${plan.coinFrom}'),
              ConfirmRow('Redeem fees', '~${plan.fees} ${plan.coinFrom}'),
              ConfirmRow(
                  'Net receive', '~${plan.netReceive} ${plan.coinFrom}'),
            ],
          ),
        ),
        if (plan.isPartial) ...[
          const SizedBox(height: 8),
          _notice(
            'Only part of this can be filled at your limit — '
            '${plan.unfilled} '
            '${plan.mode == FillMode.receive ? plan.coinFrom : plan.coinTo} '
            'short. Raise the percentage, or ask for less.',
            AppColors.warning,
            Icons.warning_amber_outlined,
          ),
        ],
        if (!plan.exhaustive) ...[
          const SizedBox(height: 8),
          _notice(
            'Best of a partial search — there were too many combinations to '
            'check them all. A good fill, just not a proven-optimal one.',
            AppColors.textMuted,
            Icons.info_outline,
          ),
        ],
        const SizedBox(height: 8),
        _disclosure(
          '${_showLegs ? 'Hide' : 'Show'} legs (${plan.legs.length})',
          _showLegs,
          () => setState(() => _showLegs = !_showLegs),
        ),
        if (_showLegs)
          for (final leg in plan.legs) _legRow(leg, plan),
        if (plan.excluded.isNotEmpty) ...[
          const SizedBox(height: 4),
          _disclosure(
            '${_showSkipped ? 'Hide' : 'Show'} skipped offers '
            '(${plan.excluded.length})',
            _showSkipped,
            () => setState(() => _showSkipped = !_showSkipped),
          ),
          if (_showSkipped)
            for (final entry in plan.excluded) _excludedRow(entry, plan),
        ],
        const SizedBox(height: 8),
        _pickControls(plan),
        if (!_picking) ...[
          const SizedBox(height: 12),
          _bigButton(
              AppColors.success,
              _placing,
              Icons.bolt,
              _placing
                  ? 'Placing...'
                  : 'Place ${plan.numBids} bid${plan.numBids == 1 ? '' : 's'}',
              _placeBids),
        ],
      ],
    );
  }

  Widget _disclosure(String label, bool open, VoidCallback onTap) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: onTap,
        icon: Icon(open ? Icons.expand_less : Icons.expand_more,
            size: 16, color: AppColors.textMuted),
        label: Text(
          label,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
        ),
      ),
    );
  }

  static const _unpickable = {
    'Your own offer',
    'Inactive',
    'No auto accept',
  };

  bool _canPick(ExcludedOffer entry) => !_unpickable.contains(entry.reason);

  void _clearPick() {
    _picked.clear();
    _picking = false;
    _manual = false;
    _plannedPick = const [];
  }

  void _startPicking(BuyPlan plan) {
    setState(() {
      _picking = true;
      if (_picked.isEmpty) _picked.addAll(plan.legs.map((l) => l.offerId));
      _showLegs = true;
      _showSkipped = plan.excluded.any(_canPick);
    });
    _findFill(keepPlan: true);
  }

  void _togglePick(String offerId) {
    setState(() {
      if (!_picked.remove(offerId)) _picked.add(offerId);
    });
  }

  Widget _pickBox(String offerId, bool enabled) {
    return SizedBox(
      width: 34,
      child: Checkbox(
        value: _picked.contains(offerId),
        activeColor: AppColors.accent,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onChanged: enabled ? (_) => _togglePick(offerId) : null,
      ),
    );
  }

  Widget _pickControls(BuyPlan plan) {
    if (_picking) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _notice(
            'Tick the offers to bid on. Planning over a pick ignores the price '
            'limit, so check the rates.',
            AppColors.textMuted,
            Icons.checklist,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() {
                    _picking = false;
                    _picked
                      ..clear()
                      ..addAll(_plannedPick);
                  }),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: _picked.isEmpty
                      ? null
                      : () {
                          setState(() {
                            _manual = true;
                            _plannedPick = _picked.toList();
                          });
                          _findFill();
                        },
                  child: Text('Plan with ${_picked.length} '
                      'offer${_picked.length == 1 ? '' : 's'}'),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Row(
      children: [
        TextButton.icon(
          onPressed: _planning ? null : () => _startPicking(plan),
          icon: const Icon(Icons.checklist, size: 18),
          label: Text(_manual ? 'Change the offers' : 'Choose offers by hand'),
        ),
        if (_manual)
          TextButton(
            onPressed: _planning
                ? null
                : () {
                    setState(_clearPick);
                    _findFill();
                  },
            child: const Text('Back to automatic'),
          ),
      ],
    );
  }

  Widget _offerTile(String offerId, bool pickable, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: _picking && pickable
              ? () => _togglePick(offerId)
              : () => openOffer(context, offerId),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                if (_picking) _pickBox(offerId, pickable),
                ...children,
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right,
                    color: AppColors.textFaint, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _legRow(PlanLeg leg, BuyPlan plan) {
    return _offerTile(leg.offerId, true, [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  shortId(leg.offerId),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontFamily: 'monospace'),
                ),
                if (leg.own) ...[
                  const SizedBox(width: 6),
                  const Text('own',
                      style: TextStyle(color: AppColors.warning, fontSize: 12)),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Text('@ ${leg.rate} ${plan.coinTo}',
                style: const TextStyle(color: AppColors.textFaint, fontSize: 12)),
          ],
        ),
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('+${leg.amount} ${plan.coinFrom}',
              style: const TextStyle(
                  color: AppColors.success,
                  fontSize: 13,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text('-${leg.cost} ${plan.coinTo}',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
        ],
      ),
    ]);
  }

  Widget _excludedRow(ExcludedOffer entry, BuyPlan plan) {
    return _offerTile(entry.offerId, _canPick(entry), [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              shortId(entry.offerId),
              style: const TextStyle(
                  color: AppColors.textMuted, fontSize: 13, fontFamily: 'monospace'),
            ),
            const SizedBox(height: 2),
            Text(
                '${entry.amount} ${plan.coinFrom} @ ${entry.rate} '
                '${plan.coinTo}',
                style: const TextStyle(color: AppColors.textFaint, fontSize: 12)),
          ],
        ),
      ),
      Text(entry.reason,
          style: const TextStyle(color: AppColors.textFaint, fontSize: 12)),
    ]);
  }

  Widget _notice(String text, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: const TextStyle(color: AppColors.text, fontSize: 13)),
          ),
        ],
      ),
    );
  }

}
