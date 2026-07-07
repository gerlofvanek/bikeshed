import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/offer.dart';
import '../models/wallet.dart';
import '../providers/app_state.dart';
import '../theme.dart';
import '../util/decimals.dart';
import '../util/ids.dart';
import '../util/stamp.dart';
import '../widgets/coin_icon.dart';
import '../widgets/confirm_row.dart';
import '../widgets/decimal_input_formatter.dart';
import '../widgets/expiry_label.dart';
import '../widgets/form_parts.dart';
import '../widgets/prompts.dart';

Future<void> openOffer(BuildContext context, String offerId) async {
  final offer = await context.read<AppState>().loadOffer(offerId);
  if (!context.mounted) return;
  if (offer == null) {
    toast(context, 'The node no longer has that offer.',
        color: AppColors.danger);
    return;
  }
  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => OfferDetailScreen(offer: offer)),
  );
}

class OfferDetailScreen extends StatefulWidget {
  final Offer offer;
  final bool autoOpenBid;

  const OfferDetailScreen({
    super.key,
    required this.offer,
    this.autoOpenBid = false,
  });

  @override
  State<OfferDetailScreen> createState() => _OfferDetailScreenState();
}

class _OfferDetailScreenState extends State<OfferDetailScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = context.read<AppState>();
      if (state.wallets.isEmpty) state.loadWallets();
      if (widget.autoOpenBid) _showBidSheet();
    });
  }

  bool get _canBid {
    final offer = widget.offer;
    return !offer.isOwnOffer && !offer.isExpired && !offer.isRevoked;
  }

  void _showBidSheet() {
    final offer = widget.offer;
    if (!_canBid) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => BidSheet(offer: offer),
    );
  }

  @override
  Widget build(BuildContext context) {
    final offer = widget.offer;
    final sides = offer.sides;
    final state = context.watch<AppState>();
    final send = state.symbolFor(sides.sendCoin);
    final receive = state.symbolFor(sides.receiveCoin);
    // The node quotes coin_to per coin_from.
    final quoted = Ratio.parse(offer.rate) ?? Ratio.zero;
    final inverse = quoted.isZero ? Ratio.zero : quoted.inverse;
    final payRate = offer.isOwnOffer ? inverse : quoted;
    final receiveRate = offer.isOwnOffer ? quoted : inverse;
    final minFrom = Ratio.parse(offer.minBidAmount) ?? Ratio.zero;
    final minTo = minFrom * quoted;
    final minSend = offer.isOwnOffer ? minFrom : minTo;
    final minReceive = offer.isOwnOffer ? minTo : minFrom;

    return Scaffold(
      appBar: AppBar(
        title: Text('${sides.sendCoin} → ${sides.receiveCoin}'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: cardDecoration,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _bannerSide('You send', sides.sendCoin, sides.sendAmount),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Icon(Icons.arrow_forward, color: AppColors.accent, size: 28),
                  ),
                  _bannerSide(
                      'You receive', sides.receiveCoin, sides.receiveAmount),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _section('Offer Details', [
              _row('Offer ID', shortId(offer.offerId), copy: offer.offerId),
              _row('Pay rate', '${payText(payRate)} $send/$receive',
                  mono: true),
              _row('Receive rate', '${receiveText(receiveRate)} $receive/$send',
                  mono: true),
              _row('Min. send', '${payText(minSend)} $send', mono: true),
              _row('Min. receive', '${payText(minReceive)} $receive',
                  mono: true),
              _row('Type', offer.isPublic ? 'Public' : 'Private'),
              _row('Auto Accept', _autoAcceptLabel(offer.autoAcceptType)),
              if (offer.lockValue > 0)
                _row('Contract lock', _lockText(offer)),
              _row('Status', offer.isRevoked ? 'Revoked' : offer.isExpired ? 'Expired' : 'Active'),
              if (offer.expireAt > 0)
                _row(
                  offer.isExpired ? 'Expired' : 'Expires',
                  offer.isExpired
                      ? formatEpoch(offer.expireAt)
                      : '${formatEpoch(offer.expireAt)} '
                          '(${ExpiryLabel.format(offer.timeLeft)})',
                ),
            ]),
            const SizedBox(height: 12),
            _section('Maker', [
              _row('Address', '${offer.addrFrom.substring(0, 16)}...', copy: offer.addrFrom),
            ]),
          ],
        ),
      ),
      bottomNavigationBar: _canBid
          ? BottomAction('Place Bid', onPressed: _showBidSheet)
          : null,
    );
  }

  Widget _bannerSide(String label, String coin, String amount) {
    return Column(
      children: [
        CoinIcon(coinName: coin, size: 52),
        const SizedBox(height: 6),
        Text(coin,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold)),
        Text(amount,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
        Text(label,
            style: const TextStyle(color: AppColors.textFaint, fontSize: 12)),
      ],
    );
  }

  Widget _section(String title, List<Widget> rows) {
    return Container(
      decoration: cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              title,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          const Divider(color: AppColors.surface, height: 1),
          ...rows,
        ],
      ),
    );
  }

  String _lockText(Offer offer) => switch (offer.lockType) {
        // TxLockTypes SEQUENCE_LOCK_BLOCKS, ABS_LOCK_BLOCKS
        1 || 3 => '${offer.lockValue} blocks',
        _ => ExpiryLabel.format(Duration(seconds: offer.lockValue)),
      };

  Widget _row(String label, String value, {String? copy, bool mono = false}) {
    return InkWell(
      onTap: copy != null ? () => copyText(context, copy, label) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 14)),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontFamily: mono ? 'monospace' : null,
                ),
              ),
            ),
            if (copy != null) ...[
              const SizedBox(width: 4),
              const Icon(Icons.copy, size: 14, color: AppColors.textFaint),
            ],
          ],
        ),
      ),
    );
  }

  String _autoAcceptLabel(int type) => switch (type) {
        0 => 'Manual',
        1 => 'Automatic',
        2 => 'Known Identities',
        _ => 'Unknown',
      };
}

class BidSheet extends StatefulWidget {
  final Offer offer;
  const BidSheet({super.key, required this.offer});

  @override
  State<BidSheet> createState() => _BidSheetState();
}

class _BidSheetState extends State<BidSheet> {
  final _receiveCtrl = TextEditingController();
  final _sendCtrl = TextEditingController();
  late final double _rate; // coin_to per coin_from
  late final Ratio _quote;
  late final Ratio _minReceive;
  bool _syncing = false;
  bool _maxSend = false;
  bool _isBidding = false;
  String? _error;

  Offer get offer => widget.offer;
  bool get _sendIsXmrLike => Wallet.isXmrLikeCoin(offer.coinTo);

  @override
  void initState() {
    super.initState();
    _rate = double.tryParse(offer.rate) ?? 0;
    _quote = Ratio.parse(offer.rate) ?? Ratio.zero;
    _minReceive = Ratio.parse(offer.minBidAmount) ?? Ratio.zero;
    _receiveCtrl.text = offer.amountFrom;
    _sendCtrl.text = offer.amountTo;
    _receiveCtrl.addListener(
        () => _mirror(_receiveCtrl, _sendCtrl, (v) => v * _rate));
    _sendCtrl.addListener(
        () => _mirror(_sendCtrl, _receiveCtrl, (v) => v / _rate));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = context.read<AppState>();
      if (state.wallets.isEmpty) state.loadWallets();
    });
  }

  @override
  void dispose() {
    _receiveCtrl.dispose();
    _sendCtrl.dispose();
    super.dispose();
  }

  void _mirror(TextEditingController from, TextEditingController to,
      double Function(double) convert) {
    if (_syncing || _rate <= 0) return;
    _syncing = true;
    final value = double.tryParse(from.text);
    if (value != null) to.text = plainAmount(convert(value));
    _syncing = false;
    setState(() => _maxSend = false);
  }

  /// The node refuses a bid above the offer, so only a balance-limited MAX subtracts the fee.
  void _useMax(String balance) {
    final held = double.tryParse(balance);
    final offered = double.tryParse(offer.amountTo);
    final capped = held != null && offered != null && offered < held;
    _syncing = true;
    if (capped) {
      _sendCtrl.text = offer.amountTo;
      _receiveCtrl.text = offer.amountFrom;
    } else {
      _sendCtrl.text = balance;
      if (held != null && _rate > 0) _receiveCtrl.text = plainAmount(held / _rate);
    }
    _syncing = false;
    setState(() => _maxSend = !capped);
  }

  String get _sendTicker => context.read<AppState>().symbolFor(offer.coinTo);
  String get _receiveTicker =>
      context.read<AppState>().symbolFor(offer.coinFrom);
  String _payRate({int places = 12}) =>
      '${payText(_quote, places)} $_sendTicker/$_receiveTicker';
  String _receiveRate({int places = 8}) =>
      '${receiveText(_quote.isZero ? Ratio.zero : _quote.inverse, places)} '
      '$_receiveTicker/$_sendTicker';
  String get _minimum => '${payText(_minReceive)} $_receiveTicker '
      '(${payText(_minReceive * _quote)} $_sendTicker)';

  Future<void> _submit() async {
    if (_isBidding) return;
    final send = _sendCtrl.text.trim();
    final receive = _receiveCtrl.text.trim();
    if (send.isEmpty || receive.isEmpty) {
      setState(() => _error = 'Enter an amount.');
      return;
    }
    final entered = Ratio.parse(receive) ?? Ratio.zero;
    if (entered.num * _minReceive.den < _minReceive.num * entered.den) {
      setState(() => _error = 'Below the offer minimum of $_minimum.');
      return;
    }

    setState(() {
      _isBidding = true;
      _error = null;
    });

    final fullBalance = _maxSend && !_sendIsXmrLike;
    if (!await _confirm(send, receive, fullBalance)) {
      if (mounted) setState(() => _isBidding = false);
      return;
    }
    if (!mounted) return;

    final state = context.read<AppState>();
    try {
      final String bidId;
      if (fullBalance) {
        bidId = await state.placeBidFullBalance(
          offer.offerId,
          amountTo: send,
          bidRate: offer.rate,
        );
      } else {
        bidId = await state.placeBid(
          offer.offerId,
          amountFrom: receive,
          amountTo: send,
        );
      }
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, 'Bid placed! ID: ${shortId(bidId)}',
          color: AppColors.success);
    } on TimeoutException {
      state.loadBids();
      state.loadWallets();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(const SnackBar(
        content: Text(
          'No answer from the node yet — it may still be placing this bid. '
          'Check Swaps before bidding again.',
        ),
        backgroundColor: AppColors.warning,
        duration: Duration(seconds: 12),
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isBidding = false;
        _error = e.toString();
      });
    }
  }

  Future<bool> _confirm(String send, String receive, bool fullBalance) async {
    final autoAccept = switch (offer.autoAcceptType) {
      1 => 'This offer accepts bids automatically: the swap starts as soon '
          'as the maker sees this bid.',
      2 => 'This offer accepts bids from known identities automatically: '
          'the swap may start as soon as the maker sees this bid.',
      _ => null,
    };
    return confirm(
      context,
      title: 'Place bid',
      action: 'Place bid',
      actionColor: AppColors.success,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConfirmRow(
              'You send',
              fullBalance
                  ? 'Everything, $send ${offer.coinTo}'
                  : '$send ${offer.coinTo}',
            ),
            if (fullBalance)
              const ConfirmRow('Network fee', 'Comes out of the amount'),
            ConfirmRow(
              'You receive',
              fullBalance
                  ? 'Just under $receive ${offer.coinFrom}'
                  : '$receive ${offer.coinFrom}',
            ),
            ConfirmRow('Pay rate', _payRate(places: 8), singleLine: true),
            ConfirmRow('Receive rate', _receiveRate(places: 8),
                singleLine: true),
            if (autoAccept != null) ...[
              const SizedBox(height: 12),
              Text(
                autoAccept,
                style: const TextStyle(color: AppColors.warning, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wallet = context.watch<AppState>().walletForCoin(offer.coinTo);
    final balance = wallet?.balance;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Place Bid',
            style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Swapping ${offer.coinTo} for ${offer.coinFrom}',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 14),
          ),
          const SizedBox(height: 16),
          _amountField(
            _sendCtrl,
            'You send (${offer.coinTo})',
            balance != null ? 'Balance: $balance ${offer.coinTo}' : null,
            suffix: (!_sendIsXmrLike && balance != null)
                ? TextButton(
                    onPressed: () => _useMax(balance),
                    child: const Text('MAX'),
                  )
                : null,
          ),
          const SizedBox(height: 12),
          _amountField(
            _receiveCtrl,
            'You receive (${offer.coinFrom})',
            _minReceive.isZero ? null : 'Minimum: $_minimum',
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _summaryRow('Pay rate', _payRate()),
                const SizedBox(height: 4),
                _summaryRow('Receive rate', _receiveRate()),
                if (_maxSend && !_sendIsXmrLike) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'Sending full balance — network fee will be subtracted.',
                    style: TextStyle(color: AppColors.warning, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
          ],
          const SizedBox(height: 20),
          BusyButton('Confirm Bid',
              busy: _isBidding, onPressed: _isBidding ? null : _submit),
        ],
      ),
    );
  }

  Widget _amountField(
      TextEditingController controller, String label, String? helper,
      {Widget? suffix}) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: const [DecimalInputFormatter()],
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        helperStyle: const TextStyle(color: AppColors.textFaint),
        suffixIcon: suffix,
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Row(
      children: [
        Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
        const SizedBox(width: 12),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              value,
              softWrap: false,
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ),
      ],
    );
  }
}
