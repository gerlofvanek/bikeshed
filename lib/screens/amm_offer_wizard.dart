import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/amm.dart';
import '../providers/app_state.dart';
import '../theme.dart';
import '../util/decimals.dart';
import '../widgets/coin_icon.dart';
import '../widgets/label_value_row.dart';
import '../widgets/pair_chart.dart';

const _offerModes = ['standing', 'fixed_total'];

/// The node's `validateOfferValidTime` bounds.
const _minValidMinutes = 10;
const _maxValidMinutes = 48 * 60;

const _modeLabels = {
  'standing': 'Standing — keep one offer up',
  'fixed_total': 'Fixed total — sell a set total, then stop',
};

/// Modes that leave the node's drift check off unless it is set.
const _unpricedRateModes = {'only', 'minrate', 'static'};

const _minDriftPercent = 0.5;

const _addressModes = {
  'static': 'Static',
  'auto': 'New for each offer',
  'fixed': 'Fixed',
};

const _acceptModes = {
  'accept_all': 'Accept all',
  'accept_known': 'Accept known',
};

const _rateModeLabels = {
  'false': 'Oracle — skip if no rate',
  'only': 'Orderbook only — skip if no offers',
  'true': 'Either — higher of the two, skip if both missing',
  'all': 'Both — higher of the two, skip if either missing',
  'minrate': 'Orderbook, falling back to min rate',
  'static': 'Static — min rate + tweak only',
};

/// createoffers.py's `VALID_LOCK_HOURS`; anything else it resets to 24.
const _lockHourOptions = [4, 8, 12, 24];

const _stepTitles = ['Pair', 'Amount', 'Pricing', 'Schedule'];

const _nameAdjectives = [
  'Amber', 'Brisk', 'Calm', 'Copper', 'Dusky', 'Eager', 'Fleet', 'Golden',
  'Hardy', 'Ivory', 'Jolly', 'Keen', 'Lively', 'Mellow', 'Nimble', 'Quiet',
  'Rapid', 'Silver', 'Steady', 'Tidy', 'Umber', 'Vivid', 'Warm', 'Zesty',
];

const _nameNouns = [
  'Badger', 'Comet', 'Dolphin', 'Ember', 'Falcon', 'Grove', 'Harbour', 'Ibis',
  'Juniper', 'Kestrel', 'Lantern', 'Marten', 'Nebula', 'Otter', 'Pelican',
  'Quarry', 'Raven', 'Sparrow', 'Thistle', 'Umbra', 'Vulture', 'Willow',
  'Yarrow', 'Zephyr',
];

String generateTemplateName(Set<String> taken, Random random) {
  final offset = random.nextInt(_nameAdjectives.length * _nameNouns.length);
  for (var i = 0; i < _nameAdjectives.length * _nameNouns.length; i++) {
    final n = (offset + i) % (_nameAdjectives.length * _nameNouns.length);
    final name = '${_nameAdjectives[n ~/ _nameNouns.length]} '
        '${_nameNouns[n % _nameNouns.length]}';
    if (!taken.contains(name.toLowerCase())) return name;
  }
  for (var i = 2;; i++) {
    final name = 'Template $i';
    if (!taken.contains(name.toLowerCase())) return name;
  }
}

Map<String, int> ammWizardCoins(AppState state) {
  final entries = <String, int>{};
  for (final w in state.wallets) {
    if (w.name.isNotEmpty && w.canSwap) entries.putIfAbsent(w.name, () => w.id);
  }
  final sorted = entries.keys.toList()..sort();
  return {for (final name in sorted) name: entries[name]!};
}

Future<Map<String, dynamic>?> pushAmmOfferWizard(
  BuildContext context, {
  AmmOfferTemplate? template,
}) {
  final state = context.read<AppState>();
  return Navigator.of(context).push<Map<String, dynamic>>(
    MaterialPageRoute(
      builder: (_) => AmmOfferWizard(
        template: template,
        coins: ammWizardCoins(state),
        takenNames: state.ammOffers
            .where((t) => t.id != template?.id)
            .map((t) => t.name)
            .toSet(),
      ),
    ),
  );
}

class AmmOfferWizard extends StatefulWidget {
  final AmmOfferTemplate? template;

  final Map<String, int> coins;

  final Set<String> takenNames;

  const AmmOfferWizard({
    super.key,
    this.template,
    required this.coins,
    this.takenNames = const {},
  });

  @override
  State<AmmOfferWizard> createState() => _AmmOfferWizardState();
}

class _AmmOfferWizardState extends State<AmmOfferWizard> {
  static const _panel = BoxDecoration(
    color: AppColors.card,
    borderRadius: BorderRadius.all(Radius.circular(10)),
  );

  late final TextEditingController _name;
  late final TextEditingController _amount;
  late final TextEditingController _totalToSell;
  late final TextEditingController _minRate;
  late final TextEditingController _tweak;
  late final TextEditingController _drift;
  late final TextEditingController _step;
  late final TextEditingController _minBalance;
  late final TextEditingController _minSwap;

  String _filledMin = '';
  late final TextEditingController _address;
  late int _lockHours;
  late String _addressMode;
  late int _validMinutes;
  late final FixedExtentScrollController _validHours;
  late final FixedExtentScrollController _validMins;

  late String _coinFrom;
  late String _coinTo;
  late String _mode;
  late List<String> _modes;
  late String _rateMode;
  late bool _enabled;
  late String _accept;
  late bool _totalMatchesAmount;

  final _random = Random();
  int _page = 0;
  bool _fetchingRate = false;
  bool _creatingAddress = false;
  String? _error;

  bool get _isNew => widget.template == null;

  @override
  void initState() {
    super.initState();
    final t = widget.template;
    final coins = widget.coins.keys.toList();

    _name = TextEditingController(text: t?.name ?? '');
    _amount = _amountText(t?.amount);
    // The node reads a missing fixed_total as the amount.
    final total =
        t?.totalToSell ?? (t?.offerMode == 'fixed_total' ? t!.amount : null);
    _totalToSell = _amountText(total);
    _totalMatchesAmount = total == null || total == t?.amount;
    _amount.addListener(_mirrorAmountIntoTotal);
    _minRate = _amountText(t?.minRate);
    _tweak = _amountText(t?.rateTweakPercent ?? 0);
    _drift = _amountText(t?.revokeDriftPercent);
    _step = _amountText(t?.amountStep);
    _minSwap = _amountText(t?.minSwapAmount);
    _minBalance = _amountText(t?.minCoinFromAmt, empty: '0');
    _lockHours =
        _lockHourOptions.contains(t?.lockHours) ? t!.lockHours! : 24;
    _addressMode = t == null || _addressModes.containsKey(t.address)
        ? t?.address ?? 'static'
        : 'fixed';
    _address =
        TextEditingController(text: _addressMode == 'fixed' ? t!.address : '');
    _validMinutes = ((t?.offerValidSeconds ?? 3600) / 60)
        .round()
        .clamp(_minValidMinutes, _maxValidMinutes);
    _validHours = FixedExtentScrollController(initialItem: _validMinutes ~/ 60);
    _validMins = FixedExtentScrollController(initialItem: _validMinutes % 60);

    _coinFrom = _pick(t?.coinFrom, coins, 0);
    _coinTo = _pick(t?.coinTo, coins, 1);
    _mode = t?.offerMode ?? 'standing';
    _modes = _offerModes.contains(_mode) ? _offerModes : [..._offerModes, _mode];
    _rateMode = _rateModeLabels.containsKey(t?.rateMode) ? t!.rateMode : 'false';
    _enabled = t?.enabled ?? true;
    _accept = t?.automationStrategy ?? 'accept_all';
    _loadCoinMinimums();
  }

  static TextEditingController _amountText(double? value, {String empty = ''}) =>
      TextEditingController(text: value == null ? empty : plainAmount(value));

  static double? _num(TextEditingController c) => double.tryParse(c.text.trim());

  Future<void> _loadCoinMinimums() async {
    await context.read<AppState>().ensureCoins();
    if (!mounted) return;
    setState(_applyCoinMin);
  }

  double? get _coinMin {
    final id = widget.coins[_coinFrom];
    return id == null ? null : context.read<AppState>().coinMinimum(id);
  }

  void _applyCoinMin() {
    final min = _coinMin;
    if (min == null) return;
    final text = plainAmount(min);
    for (final field in [_step, _minSwap]) {
      if (field.text.trim() == _filledMin) field.text = text;
    }
    _filledMin = text;
  }

  double get _defaultDrift => _unpricedRateModes.contains(_rateMode)
      ? 0
      : max(_num(_tweak) ?? 0, 1.0);

  double get _driftPercent => _num(_drift) ?? _defaultDrift;

  String? _belowCoinMin(double value, String label) {
    final min = _coinMin;
    if (min == null || value >= min) return null;
    return '$label must be at least the $_coinFrom minimum of ${plainAmount(min)}.';
  }

  static String _pick(String? value, List<String> coins, int fallbackIndex) {
    if (value != null && value.isNotEmpty) return value;
    if (coins.isEmpty) return '';
    return coins[fallbackIndex < coins.length ? fallbackIndex : 0];
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _amount,
      _totalToSell,
      _minRate,
      _tweak,
      _drift,
      _step,
      _minSwap,
      _minBalance,
      _address,
    ]) {
      c.dispose();
    }
    _validHours.dispose();
    _validMins.dispose();
    super.dispose();
  }

  double get _amountValue => _num(_amount) ?? 0;

  void _mirrorAmountIntoTotal() {
    if (_totalMatchesAmount) _totalToSell.text = _amount.text.trim();
  }

  String? _stepError(int page) {
    switch (page) {
      case 0:
        if (_name.text.trim().isEmpty) return 'Name is required.';
        if (_coinFrom.isEmpty || _coinTo.isEmpty) return 'Pick both coins.';
        if (_coinFrom == _coinTo) return 'The two coins must differ.';
        return null;
      case 1:
        if (_amountValue <= 0) return 'Amount must be greater than zero.';
        final step = _num(_step) ?? -1;
        if (step <= 0) return 'Amount step must be greater than zero.';
        if (step > _amountValue) return 'Amount step cannot exceed the amount.';
        final minSwap = _num(_minSwap) ?? -1;
        if (minSwap <= 0) return 'Minimum swap must be greater than zero.';
        if (minSwap > _amountValue) {
          return 'Minimum swap cannot exceed the amount.';
        }
        final belowMin = _belowCoinMin(_amountValue, 'Amount') ??
            _belowCoinMin(step, 'Amount step') ??
            _belowCoinMin(minSwap, 'Minimum swap');
        if (belowMin != null) return belowMin;
        if (_mode == 'fixed_total') {
          final total = _num(_totalToSell) ?? 0;
          if (total <= 0) return 'Total to sell must be greater than zero.';
          if (total < _amountValue) {
            return 'Total to sell cannot be less than the amount per offer.';
          }
        }
        if ((_num(_minBalance) ?? -1) < 0) {
          return 'Minimum balance cannot be negative.';
        }
        return null;
      case 2:
        final rate = _num(_minRate) ?? -1;
        if (rate < 0) return 'Min rate must be a number.';
        if (rate == 0 && _rateMode != 'false' && _rateMode != 'all') {
          return 'This rate source needs a min rate greater than zero.';
        }
        if (_num(_tweak) == null) return 'Rate tweak must be a number.';
        if (_drift.text.trim().isNotEmpty) {
          final drift = _num(_drift) ?? -1;
          if (drift != 0 && drift < _minDriftPercent) {
            return 'Drift must be 0, or at least $_minDriftPercent%.';
          }
        }
        return null;
      case 3:
        final address = _address.text.trim();
        if (_addressMode == 'fixed' &&
            (address.isEmpty || address.contains(' '))) {
          return 'Enter the SMSG address, or create a new one.';
        }
        return null;
      default:
        return null;
    }
  }

  void _goTo(int page) {
    FocusScope.of(context).unfocus();
    setState(() {
      _page = page;
      _error = null;
    });
  }

  void _next() {
    final error = _stepError(_page);
    if (error != null) return setState(() => _error = error);
    if (_page < _stepTitles.length - 1) {
      _goTo(_page + 1);
    } else {
      _save();
    }
  }

  void _save() {
    for (var i = 0; i < _stepTitles.length; i++) {
      final error = _stepError(i);
      if (error != null) {
        _goTo(i);
        return setState(() => _error = error);
      }
    }

    final amount = _amountValue;
    final offer = <String, dynamic>{
      ...?widget.template?.raw,
      'id':
          widget.template?.id ?? 'offer_${DateTime.now().millisecondsSinceEpoch}',
      'name': _name.text.trim(),
      'enabled': _enabled,
      'coin_from': _coinFrom,
      'coin_to': _coinTo,
      'amount': amount,
      'minrate': _num(_minRate) ?? 0,
      'ratetweakpercent': _num(_tweak) ?? 0,
      'adjust_rates_based_on_market': _rateMode,
      'amount_variable': true,
      'amount_step': _num(_step) ?? amount,
      'min_swap_amount': _num(_minSwap) ?? amount,
      'address': _addressMode == 'fixed' ? _address.text.trim() : _addressMode,
      'lock_hours': _lockHours,
      'offer_mode': _mode,
      'offer_valid_seconds': _validMinutes * 60,
      'min_coin_from_amt': _num(_minBalance) ?? 0,
      'automation_strategy': _accept,
    };

    final drift = _num(_drift);
    if (drift == null) {
      offer.remove('revoke_drift_percent');
    } else {
      offer['revoke_drift_percent'] = drift;
    }

    if (_mode == 'fixed_total') {
      offer['total_to_sell'] = _totalMatchesAmount
          ? amount
          : _num(_totalToSell) ?? amount;
    } else {
      offer.remove('total_to_sell');
    }

    Navigator.pop(context, offer);
  }

  Future<void> _createAddress() async {
    setState(() {
      _creatingAddress = true;
      _error = null;
    });
    try {
      final address = await context
          .read<AppState>()
          .newSmsgAddress('AMM ${_name.text.trim()}');
      if (!mounted) return;
      setState(() => _address.text = address);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not create an address: $e');
    } finally {
      if (mounted) setState(() => _creatingAddress = false);
    }
  }

  void _suggestName() {
    final taken = widget.takenNames.map((n) => n.toLowerCase()).toSet();
    setState(() {
      _name.text = generateTemplateName(taken, _random);
      _error = null;
    });
  }

  Future<void> _fillMarketRate() async {
    final from = widget.coins[_coinFrom];
    final to = widget.coins[_coinTo];
    if (from == null || to == null || from == to) {
      return setState(() => _error = 'Pick two different coins first.');
    }
    setState(() {
      _fetchingRate = true;
      _error = null;
    });
    final rate = await context.read<AppState>().lookupMarketRate(from, to);
    if (!mounted) return;
    setState(() {
      _fetchingRate = false;
      if (rate == null) {
        _error = 'No market rate available for $_coinFrom/$_coinTo.';
      } else {
        _minRate.text = plainAmount(rate);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'New offer' : 'Edit ${widget.template!.name}'),
      ),
      body: Column(
        children: [
          _progress(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _body(),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!,
                        style: const TextStyle(
                            color: AppColors.danger, fontSize: 14)),
                  ],
                ],
              ),
            ),
          ),
          _footer(),
        ],
      ),
    );
  }

  Widget _progress() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          for (var i = 0; i < _stepTitles.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: (_isNew && i > _page) ? null : () => _goTo(i),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _stepTitles[i],
                        style: TextStyle(
                          color: i == _page ? Colors.white : AppColors.textFaint,
                          fontSize: 13,
                          fontWeight:
                              i == _page ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        height: 3,
                        decoration: BoxDecoration(
                          color: i <= _page ? AppColors.accent : AppColors.card,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _body() =>
      [_pairStep, _amountStep, _pricingStep, _scheduleStep][_page]();

  Widget _pairStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hint('Name this template and pick the pair it offers.'),
        TextField(
          controller: _name,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: 'Name',
            suffixIcon: IconButton(
              icon: const Icon(Icons.casino_outlined, size: 20),
              tooltip: 'Suggest a name',
              onPressed: _suggestName,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
                child: _coinField('Sell', _coinFrom, (v) {
              _coinFrom = v;
              _applyCoinMin();
            })),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Icon(Icons.arrow_forward, color: AppColors.textFaint, size: 18),
            ),
            Expanded(child: _coinField('For', _coinTo, (v) => _coinTo = v)),
          ],
        ),
        if (_coinFrom.isNotEmpty && _coinTo.isNotEmpty) ...[
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CoinIcon(coinName: _coinFrom, size: 36),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Icon(Icons.arrow_forward, color: AppColors.textFaint),
              ),
              CoinIcon(coinName: _coinTo, size: 36),
            ],
          ),
        ],
      ],
    );
  }

  Widget _amountStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hint('How much $_coinFrom each posted offer sells, and how the '
            'template behaves once it is filled.'),
        _dropdown('Offer mode', _mode, {for (final m in _modes) m: _modeLabels[m] ?? m},
            (v) {
          _mode = v ?? 'standing';
          _mirrorAmountIntoTotal();
        }),
        const SizedBox(height: 16),
        _numberField(_amount, 'Amount per offer ($_coinFrom)'),
        if (_mode == 'fixed_total') ...[
          const SizedBox(height: 16),
          _numberField(
            _totalToSell,
            'Total to sell ($_coinFrom)',
            readOnly: _totalMatchesAmount,
            suffix: IconButton(
              icon: Icon(
                _totalMatchesAmount ? Icons.link : Icons.link_off,
                size: 18,
                color: _totalMatchesAmount
                    ? AppColors.accent
                    : AppColors.textFaint,
              ),
              tooltip: _totalMatchesAmount
                  ? 'Budget follows the amount — tap to set it separately'
                  : 'Tap to keep the budget equal to the amount',
              onPressed: () => setState(() {
                _totalMatchesAmount = !_totalMatchesAmount;
                _mirrorAmountIntoTotal();
              }),
            ),
          ),
          _caption(_totalMatchesAmount
              ? 'One offer of the amount above, then the template stops.'
              : 'The template reposts the amount above until it has sold this '
                  'much in total. It can never be below the amount.'),
        ],
        const SizedBox(height: 16),
        _numberField(_minSwap, 'Minimum swap ($_coinFrom)'),
        _caption('The smallest amount a taker can buy from one offer.'),
        const SizedBox(height: 16),
        _numberField(_step, 'Amount step ($_coinFrom)'),
        _caption('When the wallet cannot fund a full offer, the offer shrinks '
            'to a whole number of these.'),
        const SizedBox(height: 16),
        _numberField(_minBalance, 'Keep at least ($_coinFrom)'),
        _caption('The AMM stops posting when the wallet drops to this.'),
      ],
    );
  }

  Widget _pricingStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hint('Where the offer rate comes from, and the floor it never goes '
            'below.'),
        _dropdown('Rate source', _rateMode, _rateModeLabels,
            (v) => _rateMode = v ?? 'false',
            fontSize: 14),
        const SizedBox(height: 16),
        _numberField(
          _minRate,
          'Min rate ($_coinTo per $_coinFrom)',
          suffix: _actionSuffix(_fetchingRate, Icons.download,
              'Use the current market rate', _fillMarketRate),
        ),
        _caption('The download button fills in the oracle rate.'),
        if (_rateMode == 'static' &&
            widget.coins[_coinFrom] != null &&
            widget.coins[_coinTo] != null &&
            _coinFrom != _coinTo)
          ListenableBuilder(
            listenable: _minRate,
            builder: (_, _) => PairChart(
              coinFrom: widget.coins[_coinFrom]!,
              coinTo: widget.coins[_coinTo]!,
              unit: '$_coinTo/$_coinFrom',
              mark: _num(_minRate),
              frame: (chart) => Container(
                margin: const EdgeInsets.only(top: 16),
                padding: const EdgeInsets.all(12),
                decoration: _panel,
                child: chart,
              ),
            ),
          ),
        const SizedBox(height: 16),
        _numberField(_tweak, 'Rate tweak %'),
        _caption('Added on top of whichever rate the source returns.'),
        const SizedBox(height: 16),
        ListenableBuilder(
          listenable: _tweak,
          builder: (_, _) => _numberField(_drift, 'Drift %',
              hint: 'Default ${plainAmount(_defaultDrift)}'),
        ),
        _caption('A live offer is reposted once its rate is this far from the '
            'current one. 0 turns it off.'),
      ],
    );
  }

  Widget _scheduleStep() {
    final rate = _num(_minRate) ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hint('How long each posted offer stands, then review and save.'),
        _validWheelField(),
        const SizedBox(height: 16),
        _dropdown('Contract lock time', _lockHours,
            {for (final h in _lockHourOptions) h: '$h h'},
            (v) => _lockHours = v ?? 24),
        const SizedBox(height: 16),
        _dropdown(
            'Accept bids',
            _accept,
            {
              ..._acceptModes,
              if (!_acceptModes.containsKey(_accept)) _accept: _accept,
            },
            (v) => _accept = v ?? 'accept_all'),
        const SizedBox(height: 16),
        _dropdown('SMSG address', _addressMode, _addressModes,
            (v) => _addressMode = v ?? 'static'),
        if (_addressMode == 'static')
          _caption('The node creates one address on the first post and keeps '
              'using it for this template.'),
        if (_addressMode == 'fixed') ...[
          const SizedBox(height: 8),
          TextField(
            controller: _address,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(
                color: Colors.white, fontFamily: 'monospace', fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Address',
              isDense: true,
              suffixIcon: _actionSuffix(_creatingAddress, Icons.add,
                  'Create a new address', _createAddress),
            ),
          ),
          _caption('Every offer from this template is sent from this '
              'address, so takers can tell they come from one source.'),
        ],
        const SizedBox(height: 4),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _enabled,
          activeThumbColor: AppColors.success,
          onChanged: (v) => setState(() => _enabled = v),
          title: const Text('Enabled',
              style: TextStyle(color: Colors.white, fontSize: 15)),
          subtitle: const Text('A disabled template stays in the config but '
              'posts nothing.',
              style: TextStyle(color: AppColors.textFaint, fontSize: 12)),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: _panel,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_name.text.trim().isEmpty ? 'Unnamed' : _name.text.trim(),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              _summary('Sells', '${_amount.text.trim()} $_coinFrom for $_coinTo'),
              _summary('Mode', _modeLabels[_mode] ?? _mode),
              if (_mode == 'fixed_total')
                _summary(
                    'Total to sell', '${_totalToSell.text.trim()} $_coinFrom'),
              _summary('Rate source', _rateModeLabels[_rateMode] ?? _rateMode),
              _summary('Min rate', '${plainAmount(rate)} $_coinTo/$_coinFrom'),
              if ((_num(_tweak) ?? 0) != 0)
                _summary('Tweak', '${_tweak.text.trim()}%'),
              _summary('Drift', '${plainAmount(_driftPercent)}%'),
              _summary('Minimum swap', '${_minSwap.text.trim()} $_coinFrom'),
              _summary('Amount step', '${_step.text.trim()} $_coinFrom'),
              _summary(
                  'Keeps at least', '${_minBalance.text.trim()} $_coinFrom'),
              _summary('Valid for', _validLabel),
              _summary('Contract lock', '$_lockHours h'),
              _summary('Accept bids', _acceptModes[_accept] ?? _accept),
              _summary(
                  'Address',
                  _addressMode == 'fixed'
                      ? _address.text.trim()
                      : _addressModes[_addressMode]!),
            ],
          ),
        ),
      ],
    );
  }

  Widget _footer() {
    final last = _page == _stepTitles.length - 1;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed:
                    _page == 0 ? () => Navigator.pop(context) : () => _goTo(_page - 1),
                child: Text(_page == 0 ? 'Cancel' : 'Back'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: _next,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: AppColors.onAccent,
                ),
                child: Text(last ? (_isNew ? 'Add offer' : 'Save') : 'Next'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _validLabel {
    final hours = _validMinutes ~/ 60;
    final minutes = _validMinutes % 60;
    if (hours == 0) return '$minutes min';
    return minutes == 0 ? '$hours h' : '$hours h $minutes min';
  }

  void _readValidWheels() {
    final picked = _validHours.selectedItem * 60 + _validMins.selectedItem;
    setState(() =>
        _validMinutes = picked.clamp(_minValidMinutes, _maxValidMinutes));
  }

  void _snapValidWheels() {
    const duration = Duration(milliseconds: 250);
    final hours = _validMinutes ~/ 60;
    final minutes = _validMinutes % 60;
    if (_validHours.selectedItem != hours) {
      _validHours.animateToItem(hours,
          duration: duration, curve: Curves.easeOut);
    }
    if (_validMins.selectedItem != minutes) {
      _validMins.animateToItem(minutes,
          duration: duration, curve: Curves.easeOut);
    }
  }

  Widget _validWheel(
      FixedExtentScrollController controller, int count, String unit) {
    return Expanded(
      child: NotificationListener<ScrollEndNotification>(
        onNotification: (_) {
          // Deferred: an animation started on a settling wheel is dropped.
          Future.microtask(() {
            if (mounted) _snapValidWheels();
          });
          return false;
        },
        child: CupertinoPicker.builder(
          scrollController: controller,
          itemExtent: 32,
          childCount: count,
          onSelectedItemChanged: (_) => _readValidWheels(),
          itemBuilder: (_, i) => Center(
            child: Text('$i $unit',
                style: const TextStyle(color: Colors.white, fontSize: 18)),
          ),
        ),
      ),
    );
  }

  Widget _validWheelField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Offer valid for',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
        SizedBox(
          height: 120,
          child: Row(
            children: [
              _validWheel(_validHours, _maxValidMinutes ~/ 60 + 1, 'h'),
              _validWheel(_validMins, 60, 'min'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _hint(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text(text, style: const TextStyle(color: AppColors.textMuted, fontSize: 14)),
    );
  }

  Widget _caption(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 4),
      child: Text(text, style: const TextStyle(color: AppColors.textFaint, fontSize: 12)),
    );
  }

  Widget _summary(String label, String value) =>
      LabelValueRow(label, value, labelWidth: 110, spacing: 2);

  Widget _coinField(String label, String value, ValueChanged<String> onPick) {
    final options = {...widget.coins.keys, if (value.isNotEmpty) value}.toList()
      ..sort();
    return _dropdown(label, value.isEmpty ? null : value,
        {for (final c in options) c: c}, (v) => onPick(v ?? ''),
        isDense: true);
  }

  Widget _dropdown<T>(
      String label, T? value, Map<T, String> items, ValueChanged<T?> onPick,
      {double fontSize = 15, bool isDense = false}) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      decoration: InputDecoration(labelText: label, isDense: isDense),
      dropdownColor: AppColors.surface,
      isExpanded: true,
      style: TextStyle(color: Colors.white, fontSize: fontSize),
      items: [
        for (final e in items.entries)
          DropdownMenuItem(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: (v) => setState(() => onPick(v)),
    );
  }

  Widget _actionSuffix(
      bool busy, IconData icon, String tooltip, VoidCallback onPressed) {
    if (busy) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: Padding(
          padding: EdgeInsets.all(4),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return IconButton(
        icon: Icon(icon, size: 18), tooltip: tooltip, onPressed: onPressed);
  }

  Widget _numberField(TextEditingController c, String label,
      {Widget? suffix, bool readOnly = false, String? hint}) {
    return TextField(
      controller: c,
      readOnly: readOnly,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: TextStyle(color: readOnly ? AppColors.textMuted : Colors.white),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        isDense: true,
        suffixIcon: suffix,
      ),
    );
  }
}
