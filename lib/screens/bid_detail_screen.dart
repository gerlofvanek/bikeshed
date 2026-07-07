import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/bid.dart';
import '../models/bid_detail.dart';
import '../providers/app_state.dart';
import '../theme.dart';
import '../util/decimals.dart';
import '../util/stamp.dart';
import '../widgets/coin_icon.dart';
import '../widgets/label_value_row.dart';
import '../widgets/load_error.dart';
import '../widgets/prompts.dart';
import 'offer_detail_screen.dart';

class BidDetailScreen extends StatefulWidget {
  final Bid bid;

  const BidDetailScreen({super.key, required this.bid});

  @override
  State<BidDetailScreen> createState() => _BidDetailScreenState();
}

class _BidDetailScreenState extends State<BidDetailScreen> {
  static const _pollInterval = Duration(seconds: 5);

  BidDetail? _detail;
  List<BidTimelineEntry> _timeline = const [];
  String? _error;
  bool _busy = false;
  bool _showDetails = false;
  bool _showTxns = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _refresh();
    _poll = Timer.periodic(_pollInterval, (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final state = context.read<AppState>();
    try {
      final results = await Future.wait([
        state.fetchBid(widget.bid.bidId),
        state.fetchBidTimeline(widget.bid.bidId),
      ]);
      if (!mounted) return;
      setState(() {
        _detail = results[0] as BidDetail;
        _timeline = results[1] as List<BidTimelineEntry>;
        _error = null;
      });
      if (_isSettled) _poll?.cancel();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  bool get _isSettled => Bid.isFinalState(_detail?.bidState ?? '');

  Color get _stateColor {
    final s = (_detail?.bidState ?? widget.bid.bidState).toLowerCase();
    if (s.contains('completed')) return AppColors.success;
    if (s.contains('abandon')) return AppColors.warning;
    if (s.contains('error') ||
        s.contains('failed') ||
        s.contains('rejected') ||
        s.contains('timed-out')) {
      return AppColors.danger;
    }
    if (_isSettled) return AppColors.textMuted;
    return AppColors.accent;
  }

  Future<void> _abandon() async {
    final state = context.read<AppState>();
    final confirmed = await confirm(context,
        title: 'Abandon',
        message: 'Abandon this bid? This cannot be undone.',
        action: 'Abandon',
        actionColor: AppColors.danger);
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    final ok = await state.abandonBid(widget.bid.bidId);
    if (!mounted) return;
    setState(() => _busy = false);
    toastResult(context, ok, ok ? 'Abandon succeeded' : 'Abandon failed');
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    final loading = detail == null && _error == null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bid'),
        actions: [
          if (!loading && _poll?.isActive == true)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: Text('live',
                    style: TextStyle(color: AppColors.success, fontSize: 13)),
              ),
            ),
        ],
      ),
      body: loading
          ? Center(child: CircularProgressIndicator(color: AppColors.accent))
          : detail == null
              ? LoadError(message: _error, onRetry: _refresh)
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_error != null) ...[
                        Text('Last refresh failed: $_error',
                            style: const TextStyle(
                                color: AppColors.danger, fontSize: 13)),
                        const SizedBox(height: 12),
                      ],
                      _summaryCard(detail),
                      const SizedBox(height: 16),
                      _detailsCard(detail),
                      if (detail.txns.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _txnsCard(detail),
                      ],
                      const SizedBox(height: 16),
                      _timelineCard(),
                      const SizedBox(height: 16),
                      _actions(detail),
                    ],
                  ),
                ),
    );
  }

  Widget _card(String title, List<Widget> children,
      {bool expanded = true, VoidCallback? onToggle}) {
    final header = Row(
      children: [
        Expanded(
          child: Text(title,
              style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.bold)),
        ),
        if (onToggle != null)
          Icon(expanded ? Icons.expand_less : Icons.expand_more,
              size: 20, color: AppColors.textMuted),
      ],
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (onToggle == null)
            header
          else
            InkWell(onTap: onToggle, child: header),
          if (expanded) ...[
            const SizedBox(height: 10),
            ...children,
          ],
        ],
      ),
    );
  }

  Widget _side(String coin, String amount, String symbol, String label) {
    return Row(
      children: [
        CoinIcon(coinName: coin, size: 28),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '$amount $symbol',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                color: AppColors.text,
                fontSize: 17,
                fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(width: 8),
        Text(label,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
      ],
    );
  }

  Widget _summaryCard(BidDetail d) {
    // The node describes a bid in the offer's orientation, whichever side you are on.
    final state = context.read<AppState>();
    final sendCoin = d.wasSent ? d.coinTo : d.coinFrom;
    final sendSymbol = state.symbolFor(sendCoin);
    final sendAmount = d.wasSent ? d.amountTo : d.amountFrom;
    final receiveCoin = d.wasSent ? d.coinFrom : d.coinTo;
    final receiveSymbol = state.symbolFor(receiveCoin);
    final receiveAmount = d.wasSent ? d.amountFrom : d.amountTo;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: heroDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _side(sendCoin, sendAmount, sendSymbol, 'Send'),
          const Padding(
            padding: EdgeInsets.only(left: 6, top: 2, bottom: 2),
            child: Icon(Icons.arrow_downward,
                color: AppColors.textFaint, size: 16),
          ),
          _side(receiveCoin, receiveAmount, receiveSymbol, 'Receive'),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _stateColor),
            ),
            child: Text(d.bidState,
                style: TextStyle(
                    color: _stateColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w700)),
          ),
          if (d.stateDescription.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(d.stateDescription,
                style: const TextStyle(
                    color: AppColors.textMuted, fontSize: 13)),
          ],
        ],
      ),
    );
  }

  Widget _detailsCard(BidDetail d) {
    final state = context.read<AppState>();
    final send = state.symbolFor(d.wasSent ? d.coinTo : d.coinFrom);
    final receive = state.symbolFor(d.wasSent ? d.coinFrom : d.coinTo);
    // bid_rate is coin_to per coin_from: the bidder's pay rate.
    final quoted = Ratio.parse(d.bidRate) ?? Ratio.zero;
    final inverse = quoted.isZero ? Ratio.zero : quoted.inverse;
    return _card(
      'Details',
      [
        _row('Pay rate',
            '${payText(d.wasSent ? quoted : inverse)} $send/$receive'),
        _row('Receive rate',
            '${receiveText(d.wasSent ? inverse : quoted)} $receive/$send'),
        _row('Direction', d.wasSent ? 'Sent by you' : 'Received'),
        // Secret-hash swaps only; adaptor-sig swaps report "Unknown".
        _row('Initiate tx', _txState(d.itxState)),
        _row('Participate tx', _txState(d.ptxState)),
        _row('Created', _stamp(d.createdAt)),
        _row('Expires', _stamp(d.expiresAt)),
        _row('Bid ID', widget.bid.bidId),
        _row('Offer ID', d.offerId, onTap: () => openOffer(context, d.offerId)),
        _row('From', d.addrFrom),
      ],
      expanded: _showDetails,
      onToggle: () => setState(() => _showDetails = !_showDetails),
    );
  }

  Widget _txnsCard(BidDetail d) {
    return _card(
      'Transactions',
      [
        for (final tx in d.txns)
          _row(
            (tx['type'] ?? '').toString(),
            [
              (tx['txid'] ?? '').toString(),
              if (tx['confirms'] != null) '${tx['confirms']} conf',
            ].where((s) => s.isNotEmpty).join('\n'),
          ),
      ],
      expanded: _showTxns,
      onToggle: () => setState(() => _showTxns = !_showTxns),
    );
  }

  Widget _timelineCard() => _card('History', [
        if (_timeline.isEmpty)
          const Text('No history recorded yet.',
              style: TextStyle(color: AppColors.textFaint, fontSize: 13)),
        for (var i = 0; i < _timeline.length; i++)
          _timelineRow(_timeline[i], last: i == _timeline.length - 1),
      ]);

  Widget _timelineRow(BidTimelineEntry entry, {required bool last}) {
    final color = entry.isEvent ? AppColors.warning : AppColors.accent;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 9,
                height: 9,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              if (!last)
                const Expanded(
                  child: VerticalDivider(
                      width: 9, thickness: 1, color: AppColors.border),
                ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.description,
                      style: const TextStyle(
                          color: AppColors.text, fontSize: 14)),
                  const SizedBox(height: 2),
                  Text(_stamp(entry.at),
                      style: const TextStyle(
                          color: AppColors.textFaint, fontSize: 12)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actions(BidDetail d) {
    final canAbandon = (!_isSettled || d.canAbandon) &&
        context.watch<AppState>().debugUi;
    if (!canAbandon) return const SizedBox.shrink();

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: _busy ? null : _abandon,
        icon: const Icon(Icons.close, size: 18),
        label: const Text('Abandon'),
        style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.danger,
            side: const BorderSide(color: AppColors.danger)),
      ),
    );
  }

  static String _txState(String state) =>
      (state == 'Unknown' || state == 'None') ? '' : state;

  Widget _row(String label, String value, {VoidCallback? onTap}) =>
      value.isEmpty
          ? const SizedBox.shrink()
          : LabelValueRow(label, value,
              labelWidth: 110, selectable: true, onTap: onTap);

  static String _stamp(DateTime? t) =>
      t == null ? '' : formatStamp(t, seconds: true);
}
