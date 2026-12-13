import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../models/fiat.dart';
import '../models/wallet.dart';
import '../models/wallet_tx.dart';
import '../providers/app_state.dart';
import '../theme.dart';
import '../util/decimals.dart';
import '../util/ids.dart';
import '../util/payment_request.dart';
import '../widgets/chunked_address.dart';
import '../widgets/coin_icon.dart';
import '../widgets/confirm_row.dart';
import '../widgets/decimal_input_formatter.dart';
import '../widgets/empty_state.dart';
import '../widgets/fiat_amount.dart';
import '../widgets/form_parts.dart';
import '../widgets/load_error.dart';
import '../widgets/prompts.dart';
import '../widgets/qr_scanner_screen.dart';

Future<void> openPaymentRequest(BuildContext context, String link) async {
  final PaymentRequest request;
  try {
    request = PaymentRequest.parse(link);
  } on FormatException catch (e) {
    toast(context, e.message, color: AppColors.danger);
    return;
  }
  final wallet = await context
      .read<AppState>()
      .findWallet((w) => w.uriScheme == request.coin);
  if (!context.mounted) return;
  if (wallet == null) {
    toast(context, 'No ${request.coin} wallet on this node.',
        color: AppColors.danger);
    return;
  }
  await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => WalletDetailScreen(wallet: wallet, send: request)));
}

class WalletDetailScreen extends StatefulWidget {
  final Wallet wallet;

  final int initialTab;

  /// Opens Send with this filled in once the wallet loads.
  final PaymentRequest? send;

  const WalletDetailScreen({
    super.key,
    required this.wallet,
    this.initialTab = 0,
    this.send,
  });

  @override
  State<WalletDetailScreen> createState() => _WalletDetailScreenState();
}

class _WalletDetailScreenState extends State<WalletDetailScreen>
    with SingleTickerProviderStateMixin {
  WalletDetail? _detail;
  bool _loading = true;
  String? _error;
  bool _rotatingAddr = false;
  String? _mwebChange;
  bool _convertingMweb = false;

  bool _showPrimaryAddress = false;

  Wallet get wallet => widget.wallet;

  bool get _canHoldMwebChange =>
      wallet.ticker == 'LTC' &&
      !wallet.isMweb &&
      wallet.connectionType != 'electrum';

  late final ValueNotifier<int> _balanceRevision;
  late final TabController _tabs;
  bool _reloading = false;
  bool _sendOpened = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
        length: 2, vsync: this, initialIndex: widget.initialTab);
    _balanceRevision = context.read<AppState>().balanceRevision;
    _balanceRevision.addListener(_reload);
    _load();
  }

  @override
  void dispose() {
    _balanceRevision.removeListener(_reload);
    _tabs.dispose();
    super.dispose();
  }

  void _reload() {
    if (_reloading) return;
    _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    _reloading = true;
    try {
      final state = context.read<AppState>();
      final detail = await state.loadWalletDetail(wallet.ticker);
      final mwebChange =
          _canHoldMwebChange ? await state.loadMwebChange(wallet.ticker) : null;
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _mwebChange = mwebChange;
        _loading = false;
        _error = null;
      });
      final send = widget.send;
      if (send != null && !_sendOpened) {
        _sendOpened = true;
        _showWithdrawSheet(send);
      }
    } catch (e) {
      if (!mounted || silent) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    } finally {
      _reloading = false;
    }
  }

  Future<void> _generateNewAddress() async {
    final confirmed = await confirm(context,
        title: 'New deposit address',
        message: 'Generate a fresh deposit address? The previous address '
            'stays valid and any funds already sent to it are safe.',
        action: 'Generate');
    if (!confirmed || !mounted) return;

    setState(() => _rotatingAddr = true);
    try {
      final state = context.read<AppState>();
      if (wallet.isMweb) {
        await state.rotateMwebAddress(wallet.ticker);
        if (mounted) await _load();
      } else {
        final addr = await state.newDepositAddress(wallet.ticker);
        final d = _detail;
        if (d != null) {
          _detail = WalletDetail(
            depositAddress: addr,
            mainAddress: d.mainAddress,
            stealthAddress: d.stealthAddress,
            mwebAddress: d.mwebAddress,
            balance: d.balance,
            unconfirmed: d.unconfirmed,
            locked: d.locked,
            encrypted: d.encrypted,
          );
        }
      }
    } catch (e) {
      if (mounted) toast(context, 'Failed: $e', color: AppColors.danger);
    }
    if (mounted) setState(() => _rotatingAddr = false);
  }

  Future<void> _switchAccount(int current) async {
    final controller = TextEditingController(text: current.toString());
    final account = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Switch account',
            style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Each account is a separate address and key from the same seed. '
              'Funds stay with their account, so withdraw before switching. '
              'The node refuses while this account has swaps in progress.',
              style: TextStyle(color: AppColors.textMuted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(color: AppColors.text),
              decoration: const InputDecoration(labelText: 'Account'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(ctx, int.tryParse(controller.text)),
            child: const Text('Switch'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (account == null || account == current || !mounted) return;

    setState(() => _rotatingAddr = true);
    String? error;
    try {
      await context.read<AppState>().setEvmAccount(wallet.ticker, account);
      if (!mounted) return;
      await _load(silent: true);
    } catch (e) {
      error = e.toString();
    }
    if (!mounted) return;
    setState(() => _rotatingAddr = false);
    toastResult(context, error == null, error ?? 'Switched to account $account');
  }

  Future<void> _convertMwebChange() async {
    final confirmed = await confirm(context,
        title: 'Convert MWEB change',
        message: 'Send all MWEB outputs held in the plain wallet back to '
            'plain LTC? The network fee comes out of the amount.',
        action: 'Convert');
    if (!confirmed || !mounted) return;

    setState(() => _convertingMweb = true);
    String? error;
    try {
      await context.read<AppState>().convertMwebChange(wallet.ticker);
      if (mounted) await _load(silent: true);
    } catch (e) {
      error = e.toString();
    }
    if (!mounted) return;
    setState(() => _convertingMweb = false);
    toastResult(context, error == null, error ?? 'MWEB change converted');
  }

  Future<void> _showWithdrawSheet([PaymentRequest? request]) async {
    final unsettled = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => WithdrawSheet(
          wallet: wallet,
          balance: _detail!.balanceFor(wallet),
          request: request),
    );
    if (unsettled == true && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(wallet.name),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Wallet'),
            Tab(text: 'History'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _walletTab(),
          WalletHistory(ticker: wallet.ticker, symbol: wallet.symbol),
        ],
      ),
      bottomNavigationBar: _detail != null
          ? BottomAction('Send',
              icon: Icons.arrow_upward, onPressed: _showWithdrawSheet)
          : null,
    );
  }

  Widget _walletTab() {
    if (_loading) {
      return Center(
          child: CircularProgressIndicator(color: AppColors.accent));
    }
    if (_error != null) return LoadError(message: _error, onRetry: _load);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _buildBalanceCard(),
          const SizedBox(height: 16),
          if ((double.tryParse(_mwebChange ?? '') ?? 0) > 0) ...[
            _buildMwebChangeCard(_mwebChange!),
            const SizedBox(height: 16),
          ],
          _buildReceiveCard(),
        ],
      ),
    );
  }

  Widget _buildBalanceCard() {
    final detail = _detail!;
    final balance = detail.balanceFor(wallet);
    final unconfirmed = detail.pendingFor(wallet);
    final pending = double.tryParse(unconfirmed) ?? 0;
    final state = context.watch<AppState>();
    final currency = state.fiatCurrency;
    final fiat = currency == null
        ? null
        : state.fiatValue(wallet.ticker, double.tryParse(balance) ?? 0);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: heroDecoration,
      // A Stack lays a non-positioned child out loose, which would left-align it.
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Column(
            children: [
              CoinIcon(coinName: wallet.name.toLowerCase(), size: 48),
              const SizedBox(height: 10),
              Text(
                '$balance ${wallet.label}',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold),
              ),
              if (currency != null && fiat != null) ...[
                const SizedBox(height: 4),
                Text(
                  '${currency.format(fiat)} ${currency.ticker}',
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 15),
                ),
              ],
              if (pending > 0) ...[
                const SizedBox(height: 4),
                Text(
                  '+$unconfirmed pending',
                  style: const TextStyle(color: AppColors.warning, fontSize: 14),
                ),
              ],
            ],
          ),
          if (wallet.connectionType.isNotEmpty)
            Positioned(
              top: 0,
              right: 0,
              child: _connectionChip(wallet.connectionType),
            ),
        ],
      ),
    );
  }

  static String _connectionLabel(String connection) =>
      switch (connection.toLowerCase()) {
        'rpc' => 'RPC',
        'electrum' => 'Electrum',
        _ => connection[0].toUpperCase() + connection.substring(1),
      };

  Widget _connectionChip(String connection) {
    final electrum = connection.toLowerCase() == 'electrum';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.textFaint),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(electrum ? Icons.cloud_outlined : Icons.dns_outlined,
              color: AppColors.textMuted, size: 13),
          const SizedBox(width: 5),
          Text(_connectionLabel(connection),
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _addressChip(String label, Color color) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: color),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _addressAction(String label, IconData icon, VoidCallback onPressed) {
    return TextButton.icon(
      onPressed: _rotatingAddr ? null : onPressed,
      icon: _rotatingAddr
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(icon, size: 18),
      label: Text(label),
    );
  }

  Widget _buildMwebChangeCard(String amount) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'MWEB change',
                  style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  '$amount ${wallet.symbol}',
                  style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          _convertingMweb
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : TextButton(
                  onPressed: _convertMwebChange,
                  child: const Text('Convert'),
                ),
        ],
      ),
    );
  }

  Widget _buildReceiveCard() {
    final detail = _detail!;
    final fixed = detail.fixedAddressFor(wallet);
    final showFixed = fixed != null && fixed.isNotEmpty;
    final canSwitch = wallet.isXmrLike && detail.hasPrimaryAddress;
    final showingPrimary = canSwitch && _showPrimaryAddress;
    final address = showFixed
        ? fixed
        : (showingPrimary ? detail.mainAddress! : detail.receiveAddress);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Receive',
                style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13,
                    fontWeight: FontWeight.w600),
              ),
              if (detail.account != null)
                _addressChip('Account ${detail.account}', AppColors.accent)
              else if (showFixed)
                _addressChip(
                    wallet.isMweb ? 'MWEB address' : 'Stealth address',
                    AppColors.success)
              else if (canSwitch)
                _addressChip(
                  showingPrimary ? 'Primary address' : 'Subaddress',
                  showingPrimary
                      ? AppColors.warning
                      : AppColors.accent,
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (address.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text('No deposit address available',
                    style: TextStyle(color: AppColors.textFaint)),
              ),
            )
          else ...[
            Center(
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: QrImageView(
                  data: address,
                  version: QrVersions.auto,
                  size: 200,
                  backgroundColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 14),
            InkWell(
              onTap: () => copyText(context, address, 'Address'),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Expanded(child: ChunkedAddress(address)),
                    const SizedBox(width: 8),
                    const Icon(Icons.copy, size: 16, color: AppColors.textFaint),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 4,
              children: [
                if (canSwitch)
                  TextButton.icon(
                    onPressed: () => setState(
                        () => _showPrimaryAddress = !_showPrimaryAddress),
                    icon: const Icon(Icons.swap_horiz, size: 18),
                    label: Text(showingPrimary
                        ? 'Show subaddress'
                        : 'Show primary address'),
                  ),
                // Particl stealth: `nextdepositaddr` would rotate the plain address, not this one.
                if (detail.account != null)
                  _addressAction('Switch account', Icons.switch_account,
                      () => _switchAccount(detail.account!))
                else if (!showingPrimary && (!showFixed || wallet.isMweb))
                  _addressAction(
                      'New address', Icons.autorenew, _generateNewAddress),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class WalletHistory extends StatefulWidget {
  const WalletHistory({
    super.key,
    required this.ticker,
    required this.symbol,
  });

  final String ticker;
  final String symbol;

  @override
  State<WalletHistory> createState() => _WalletHistoryState();
}

class _WalletHistoryState extends State<WalletHistory> {
  final List<WalletTx> _txs = [];
  WalletTxPage? _page;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  String _filter = 'all';

  late final ValueNotifier<int> _balanceRevision;

  @override
  void initState() {
    super.initState();
    _balanceRevision = context.read<AppState>().balanceRevision;
    _balanceRevision.addListener(_onBalanceChange);
    _load();
  }

  @override
  void dispose() {
    _balanceRevision.removeListener(_onBalanceChange);
    super.dispose();
  }

  /// The node caches transactions for 30 seconds.
  void _onBalanceChange() => _load(silent: true);

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final page = await context
          .read<AppState>()
          .loadWalletTransactions(widget.ticker, filter: _filter);
      if (!mounted) return;
      setState(() {
        _txs
          ..clear()
          ..addAll(page.transactions);
        _page = page;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || silent) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final page = _page;
    if (page == null || !page.hasMore || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final next = await context.read<AppState>().loadWalletTransactions(
            widget.ticker,
            page: page.pageNo + 1,
            filter: _filter,
          );
      if (!mounted) return;
      setState(() {
        _txs.addAll(next.transactions);
        _page = next;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      toast(context, e.toString());
    }
  }

  void _setFilter(String filter) {
    if (_filter == filter) return;
    setState(() => _filter = filter);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _filterBar(),
        Expanded(child: _body()),
      ],
    );
  }

  Widget _filterBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          _filterChip('All', 'all'),
          const SizedBox(width: 8),
          _filterChip('Swaps', 'swaps'),
          const Spacer(),
          if (_page != null)
            Text('${_page!.total}',
                style: const TextStyle(
                    color: AppColors.textFaint, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String value) {
    final on = _filter == value;
    return ChoiceChip(
      label: Text(label),
      selected: on,
      showCheckmark: false,
      selectedColor: AppColors.accent,
      backgroundColor: AppColors.card,
      labelStyle: TextStyle(
        color: on ? AppColors.onAccent : AppColors.textMuted,
        fontSize: 13,
      ),
      side: BorderSide.none,
      onSelected: (_) => _setFilter(value),
    );
  }

  Widget _body() {
    if (_loading) {
      return Center(
          child: CircularProgressIndicator(color: AppColors.accent));
    }
    if (_error != null) {
      return LoadError(message: _error, onRetry: _load);
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: _txs.isEmpty
          ? const EmptyState(
              icon: Icons.receipt_long_outlined,
              message: 'No transactions',
              hint: 'Pull down to refresh',
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
              itemCount: _txs.length + ((_page?.hasMore ?? false) ? 1 : 0),
              itemBuilder: (ctx, i) =>
                  i == _txs.length ? _moreButton() : _txRow(_txs[i]),
            ),
    );
  }

  Widget _moreButton() {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: TextButton(
        onPressed: _loadingMore ? null : _loadMore,
        child: Text(_loadingMore
            ? 'Loading...'
            : 'Load more (page ${_page!.pageNo + 1} of ${_page!.totalPages})'),
      ),
    );
  }

  Widget _txRow(WalletTx tx) {
    final incoming = tx.isIncoming;
    final colour = incoming
        ? AppColors.success
        : tx.isOutgoing
            ? AppColors.danger
            : AppColors.textMuted;

    return InkWell(
      onTap: () => copyText(context, tx.txid, 'Transaction id'),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              incoming
                  ? Icons.arrow_downward
                  : tx.isOutgoing
                      ? Icons.arrow_upward
                      : Icons.swap_horiz,
              color: colour,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${incoming ? '+' : tx.isOutgoing ? '-' : ''}'
                          '${tx.amount} ${widget.symbol}',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: colour,
                              fontSize: 14,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (tx.isSwap) ...[
                        const SizedBox(width: 6),
                        _pill('swap', AppColors.accent),
                      ],
                      if (tx.txClass != null) ...[
                        const SizedBox(width: 6),
                        _pill(tx.txClass!, AppColors.textMuted),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${shortId(tx.txid)} · ${tx.stamp}',
                    style: const TextStyle(
                        color: AppColors.textFaint,
                        fontSize: 12,
                        fontFamily: 'monospace'),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              tx.isPending ? 'Pending' : '${tx.confirmations} conf',
              style: TextStyle(
                color: tx.isPending ? AppColors.warning : AppColors.textFaint,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(String label, Color colour) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: colour),
      ),
      child: Text(label, style: TextStyle(color: colour, fontSize: 11)),
    );
  }
}

class WithdrawSheet extends StatefulWidget {
  final Wallet wallet;

  /// Read from the daemon: the cached `wallet.balance` lags it.
  final String balance;

  final PaymentRequest? request;

  const WithdrawSheet(
      {super.key, required this.wallet, required this.balance, this.request});

  @override
  State<WithdrawSheet> createState() => _WithdrawSheetState();
}

class _WithdrawSheetState extends State<WithdrawSheet> {
  final _addressCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  bool _subfee = false;
  bool _sweepAll = false;
  bool _sending = false;
  String? _error;

  bool _enterInFiat = false;

  String _typeTo = 'plain';

  Wallet get wallet => widget.wallet;
  String get _balance => widget.balance;
  bool get _isXmr => wallet.isXmrLike;

  @override
  void initState() {
    super.initState();
    final request = widget.request;
    if (request != null) _apply(request);
  }

  FiatConversion? _conversion(AppState state) {
    final currency = state.fiatCurrency;
    if (currency == null) return null;
    final rate = state.fiatValue(wallet.ticker, 1);
    if (rate == null || rate <= 0) return null;
    return FiatConversion(currency, rate);
  }

  void _setUnit(FiatConversion? conversion, bool toFiat) {
    if (toFiat == _enterInFiat || (toFiat && conversion == null)) return;
    final text = _amountCtrl.text.trim();
    setState(() {
      _enterInFiat = toFiat;
      _error = null;
      if (double.tryParse(text) == null) return;
      if (conversion == null) {
        _amountCtrl.clear();
        return;
      }
      _amountCtrl.text = toFiat
          ? conversion.toFiat(text)
          : conversion.toCoin(text, fromFiat: true);
    });
  }

  @override
  void dispose() {
    _addressCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanAddress() async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const QrScannerScreen(title: 'Scan recipient address'),
      ),
    );
    if (result != null && mounted) _fillFromRequest(result);
  }

  Future<void> _pasteAddress() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text != null && mounted) _fillFromRequest(text);
  }

  void _fillFromRequest(String text) {
    final PaymentRequest request;
    try {
      request = PaymentRequest.parse(text);
    } on FormatException catch (e) {
      setState(() => _error = e.message);
      return;
    }
    final coin = request.coin;
    if (coin != null && !_takesRequestsFor(coin)) {
      setState(() =>
          _error = 'That is a $coin payment request, not ${wallet.name}.');
      return;
    }
    setState(() {
      _error = null;
      _apply(request);
    });
  }

  void _apply(PaymentRequest request) {
    _addressCtrl.text = request.address;
    final amount = request.amount;
    if (amount == null) return;
    _amountCtrl.text = amount;
    _enterInFiat = false;
    _sweepAll = false;
    _subfee = false;
  }

  bool _takesRequestsFor(String scheme) =>
      [wallet, ...context.read<AppState>().wallets]
          .where((w) => w.ticker == wallet.ticker)
          .any((w) => w.uriScheme == scheme);

  String _coinAmount(FiatConversion? conversion) => conversion == null
      ? _amountCtrl.text.trim()
      : conversion.toCoin(_amountCtrl.text, fromFiat: _enterInFiat);

  bool _canSend(FiatConversion? conversion) {
    final balance = Ratio.parse(_balance) ?? Ratio.zero;
    if (_sweepAll) return !balance.isZero;
    final amount = Ratio.parse(_coinAmount(conversion));
    return amount != null && !amount.isZero && amount.compareTo(balance) <= 0;
  }

  Future<void> _submit() async {
    final address = _addressCtrl.text.trim();
    final state = context.read<AppState>();
    final conversion = _enterInFiat && !_sweepAll
        ? await state.tradingConversion(wallet.ticker)
        : _conversion(state);
    if (!mounted) return;
    final amount = _coinAmount(conversion);
    if (address.isEmpty) {
      setState(() => _error = 'Enter a recipient address.');
      return;
    }
    if (!_sweepAll && _enterInFiat && conversion == null) {
      setState(() => _error =
          'The price is unavailable — switch to a coin amount.');
      return;
    }

    if (!await _confirm(address, amount, conversion)) return;
    if (!mounted) return;

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      final txid = await state.withdraw(
            ticker: wallet.ticker,
            address: address,
            value: _sweepAll ? null : amount,
            subfee: _subfee,
            sweepall: _sweepAll,
            xmrLike: _isXmr,
            typeFrom: wallet.isMweb ? 'mweb' : wallet.particlType,
            typeTo: wallet.isParticl ? _typeTo : null,
          );
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, 'Sent! txid: ${_short(txid)}', color: AppColors.success);
    } on TimeoutException {
      state.loadWallets();
      if (!mounted) return;
      Navigator.pop(context, true);
      toast(
        context,
        'No answer from the node yet — it may still be sending. Check this '
        "wallet's History before sending again.",
        color: AppColors.warning,
        duration: const Duration(seconds: 12),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.toString();
      });
    }
  }

  Future<bool> _confirm(
      String address, String amount, FiatConversion? conversion) async {
    // The node ignores the amount on a sweep.
    final figure = _sweepAll ? _balance : amount;
    final value =
        conversion?.counterpart(figure, inFiat: false, coinLabel: wallet.symbol);
    return confirm(
      context,
      title: 'Send ${wallet.symbol}',
      action: 'Send',
      actionColor: AppColors.success,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConfirmRow(
              'Amount',
              _sweepAll
                  ? 'Everything, $figure ${wallet.symbol}'
                  : '$figure ${wallet.symbol}',
            ),
            if (value != null) ConfirmRow('Value', value),
            if (_sweepAll || _subfee)
              const ConfirmRow('Network fee', 'Comes out of the amount'),
            if (wallet.isParticl) ConfirmRow('Send as', _typeLabel(_typeTo)),
            const SizedBox(height: 12),
            const Text('To',
                style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
            const SizedBox(height: 4),
            ChunkedAddress(address),
          ],
        ),
      ),
    );
  }

  static String _typeLabel(String type) => switch (type) {
        'anon' => 'Anon',
        'blind' => 'Blind',
        _ => 'Plain',
      };

  static InputDecoration _typeDecoration(String label) => InputDecoration(
        labelText: label,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      );

  String _short(String txid) =>
      txid.length > 16 ? '${txid.substring(0, 16)}...' : txid;

  /// The node rejects a send it can't pay the fee for, so MAX also picks sweep or subtract-fee.
  void _setMax() {
    setState(() {
      _error = null;
      _amountCtrl.text = _balance;
      _enterInFiat = false;
      if (_isXmr) {
        _sweepAll = true;
      } else {
        _subfee = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final conversion = _conversion(state);
    final fiatTicker =
        conversion?.currency.ticker ?? state.fiatCurrency?.ticker ?? 'Fiat';

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Send ${wallet.symbol}',
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Balance: $_balance ${wallet.label}',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 14),
          ),
          const SizedBox(height: 16),

          TextField(
            controller: _addressCtrl,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: 'Recipient address',
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.content_paste),
                    tooltip: 'Paste',
                    onPressed: _pasteAddress,
                  ),
                  if (qrScanSupported)
                    IconButton(
                      icon: const Icon(Icons.qr_code_scanner),
                      tooltip: 'Scan QR',
                      onPressed: _scanAddress,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _amountCtrl,
            enabled: !_sweepAll,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: const [DecimalInputFormatter()],
            style: const TextStyle(color: Colors.white),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: _enterInFiat
                  ? 'Amount ($fiatTicker)'
                  : 'Amount (${wallet.symbol})',
              suffixIconConstraints:
                  const BoxConstraints(minWidth: 0, minHeight: 0),
              suffixIcon: _sweepAll
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (conversion != null || _enterInFiat)
                          FiatUnitToggle(
                            coinTicker: wallet.symbol,
                            fiatTicker: fiatTicker,
                            inFiat: _enterInFiat,
                            onSelect: (toFiat) =>
                                _setUnit(conversion, toFiat),
                          ),
                        TextButton(
                          onPressed: _setMax,
                          child: const Text('MAX'),
                        ),
                      ],
                    ),
            ),
          ),
          if (conversion != null && !_sweepAll)
            FiatCounterpart(
              text: _amountCtrl.text,
              coinLabel: wallet.label,
              conversion: conversion,
              inFiat: _enterInFiat,
            ),
          if (wallet.isParticl) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: InputDecorator(
                    decoration: _typeDecoration('Type from'),
                    child: Text(
                      _typeLabel(wallet.particlType!),
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 15),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _typeTo,
                    decoration: _typeDecoration('Type to'),
                    dropdownColor: AppColors.surface,
                    style: const TextStyle(color: Colors.white, fontSize: 15),
                    items: const ['plain', 'blind', 'anon']
                        .map((t) => DropdownMenuItem(
                              value: t,
                              child: Text(_typeLabel(t)),
                            ))
                        .toList(),
                    onChanged: (v) =>
                        setState(() => _typeTo = v ?? 'plain'),
                  ),
                ),
              ],
            ),
            if (_typeTo != 'plain') ...[
              const SizedBox(height: 6),
              const Text(
                'Blind and anon outputs need a stealth address as the '
                'recipient.',
                style: TextStyle(color: AppColors.textFaint, fontSize: 12),
              ),
            ],
          ],
          const SizedBox(height: 8),

          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _isXmr ? _sweepAll : _subfee,
            onChanged: (v) => setState(() {
              if (!_isXmr) {
                _subfee = v ?? false;
                return;
              }
              _sweepAll = v ?? false;
              if (_sweepAll && _amountCtrl.text.trim().isEmpty) {
                _amountCtrl.text = _balance;
                _enterInFiat = false;
              }
            }),
            activeColor: AppColors.accent,
            title: Text(_isXmr ? 'Sweep all' : 'Subtract fee from amount',
                style: const TextStyle(color: Colors.white, fontSize: 15)),
            subtitle: Text(
                _isXmr
                    ? 'Send the entire balance'
                    : 'Recipient receives amount minus network fee',
                style:
                    const TextStyle(color: AppColors.textFaint, fontSize: 13)),
          ),

          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
          ],
          const SizedBox(height: 16),
          BusyButton('Confirm Send',
              busy: _sending,
              onPressed: _sending || !_canSend(conversion) ? null : _submit),
        ],
      ),
    );
  }
}
