import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/amm.dart';
import '../providers/app_state.dart';
import '../theme.dart';
import '../widgets/coin_icon.dart';
import '../widgets/empty_state.dart';
import '../widgets/label_value_row.dart';
import '../util/decimals.dart';
import '../util/ids.dart';
import '../util/layout.dart';
import '../widgets/load_error.dart';
import '../widgets/prompts.dart';
import 'amm_offer_wizard.dart';
import 'offer_detail_screen.dart';

class AmmScreen extends StatefulWidget {
  const AmmScreen({super.key});

  @override
  State<AmmScreen> createState() => _AmmScreenState();
}

class _AmmScreenState extends State<AmmScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().loadAmm();
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String?> Function(AppState state) action,
      [String? done]) async {
    setState(() => _busy = true);
    final error = await action(context.read<AppState>());
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null || done != null) {
      toastResult(context, error == null, error ?? done!);
    }
  }

  Future<void> _openWizard(AmmOfferTemplate? template) async {
    final offer = await pushAmmOfferWizard(context, template: template);
    if (offer != null && mounted) {
      await _run((s) => s.saveAmmOffer(offer), 'Saved');
    }
  }

  Future<void> _viewOffer(AmmRuntime runtime) async {
    var offerId = runtime.offerIds.first;
    if (runtime.offerIds.length > 1) {
      final picked = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Live offers',
                    style: TextStyle(color: Colors.white, fontSize: 16)),
              ),
              for (final id in runtime.offerIds)
                ListTile(
                  title: Text(shortId(id),
                      style: const TextStyle(
                          color: Colors.white, fontFamily: 'monospace')),
                  onTap: () => Navigator.pop(ctx, id),
                ),
            ],
          ),
        ),
      );
      if (picked == null || !mounted) return;
      offerId = picked;
    }

    await openOffer(context, offerId);
  }

  Future<void> _delete(AmmOfferTemplate template) async {
    final confirmed = await confirm(context,
        title: 'Delete template',
        message: 'Remove "${template.name}" from the AMM config? Any offers '
            'it already posted are revoked.',
        action: 'Delete',
        actionColor: AppColors.danger);
    if (confirmed && mounted) await _run((s) => s.deleteAmmOffer(template.id));
  }

  Future<void> _reset(AmmOfferTemplate template) async {
    final confirmed = await confirm(context,
        title: 'Reset budget',
        message: 'Clear the sold total for "${template.name}" so it starts '
            'selling its full amount again?',
        action: 'Reset',
        actionColor: AppColors.warning);
    if (confirmed && mounted) await _run((s) => s.resetAmmOffer(template.id));
  }

  Future<void> _setAutostart(bool enabled) async {
    final error = await context.read<AppState>().setAmmAutostart(enabled);
    if (mounted && error != null) toast(context, error, color: AppColors.danger);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final config = state.ammConfig;
    final loading = state.ammState == LoadState.loading && config == null;

    if (loading) {
      return Center(child: CircularProgressIndicator(color: AppColors.accent));
    }
    if (config == null) {
      return LoadError(
        message: state.ammError ?? 'Could not load the AMM config.',
        onRetry: state.loadAmm,
      );
    }

    final offers = config.offers;
    final enabled = offers.where((o) => o.enabled).toList();
    // `/amm/state` counts only unrevoked, unexpired offers still sent or received.
    final live = enabled
        .where((o) => state.ammRuntimeFor(o.id).activeOffers > 0)
        .toList();
    final disabled = offers.where((o) => !o.enabled).toList();

    return Stack(
      children: [
        Column(
          children: [
            _controlBar(state, config),
            TabBar(
              controller: _tabs,
              tabs: [
                Tab(text: 'Live (${live.length})'),
                Tab(text: 'Enabled (${enabled.length})'),
                Tab(text: 'Disabled (${disabled.length})'),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _list(state, live, 'No offers on the network.'),
                  _list(state, enabled, 'No enabled templates.'),
                  _list(state, disabled, 'No disabled templates.'),
                ],
              ),
            ),
          ],
        ),
        Positioned(
          right: 16,
          bottom: MediaQuery.paddingOf(context).bottom + 16,
          child: FloatingActionButton(
            onPressed: _busy ? null : () => _openWizard(null),
            tooltip: 'New offer',
            backgroundColor: AppColors.accent,
            foregroundColor: AppColors.onAccent,
            child: const Icon(Icons.add),
          ),
        ),
      ],
    );
  }

  Widget _controlBar(AppState state, AmmConfig config) {
    final status = state.ammStatus;
    final running = status?.isRunning ?? false;
    final color = running ? AppColors.success : AppColors.textFaint;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      color: AppColors.surface,
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration:
                    BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(
                running ? 'Running' : (status?.status ?? 'stopped'),
                style: TextStyle(
                    color: color, fontSize: 15, fontWeight: FontWeight.bold),
              ),
              if (status?.version != null) ...[
                const SizedBox(width: 6),
                Text('v${status!.version}',
                    style: const TextStyle(color: AppColors.textFaint, fontSize: 12)),
              ],
              const Spacer(),
              SizedBox(
                height: 34,
                child: ElevatedButton(
                  onPressed: _busy
                      ? null
                      : () => _run((s) => s.setAmmRunning(!running)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: running ? AppColors.danger : AppColors.success,
                    foregroundColor: AppColors.onAccent,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  child: Text(running ? 'Stop' : 'Start'),
                ),
              ),
            ],
          ),
          Row(
            children: [
              const Text('Start with the node',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
              const Spacer(),
              Switch(
                value: config.autostart,
                activeThumbColor: AppColors.accent,
                onChanged: _busy ? null : _setAutostart,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _list(
      AppState state, List<AmmOfferTemplate> templates, String emptyMessage) {
    return RefreshIndicator(
      onRefresh: () => state.loadAmm(),
      child: templates.isEmpty
          ? EmptyState(
              icon: Icons.auto_graph_outlined,
              message: emptyMessage,
              hint: 'Pull down to refresh',
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                  12, 12, 12, 88 + navBarClearance),
              itemCount: templates.length,
              itemBuilder: (_, i) => _templateCard(state, templates[i]),
            ),
    );
  }

  Widget _templateCard(AppState state, AmmOfferTemplate t) {
    final runtime = state.ammRuntimeFor(t.id);
    String amount(double v) => '${plainAmount(v)} ${t.coinFrom}';
    List<Widget> coin(String name) => [
          CoinIcon(coinName: name, size: 16),
          const SizedBox(width: 4),
          Text(name,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
        ];

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: AppColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          iconColor: AppColors.textMuted,
          collapsedIconColor: AppColors.textMuted,
          title: Row(
            children: [
              Expanded(
                child: Text(
                  t.name.isEmpty ? t.id : t.name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              _LiveDot(live: runtime.activeOffers > 0),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                ...coin(t.coinFrom),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Icon(Icons.arrow_forward, color: AppColors.textFaint, size: 12),
                ),
                ...coin(t.coinTo),
                if (runtime.exhausted) ...[
                  const SizedBox(width: 8),
                  _pill('exhausted', AppColors.warning),
                ],
              ],
            ),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _detail('Amount per offer', amount(t.amount)),
                  _detail('Min rate',
                      '${plainAmount(t.minRate)} ${t.coinTo}/${t.coinFrom}'),
                  if (t.rateTweakPercent != 0)
                    _detail('Rate tweak', '${plainAmount(t.rateTweakPercent)}%'),
                  if (t.revokeDriftPercent != null)
                    _detail('Drift', '${plainAmount(t.revokeDriftPercent!)}%'),
                  _detail('Rate source', _rateSources[t.rateMode] ?? t.rateMode),
                  _detail('Offer mode', _offerModes[t.offerMode] ?? t.offerMode),
                  if (t.minSwapAmount != null)
                    _detail('Minimum swap', amount(t.minSwapAmount!)),
                  if (t.amountStep != null)
                    _detail('Amount step', amount(t.amountStep!)),
                  if (t.minCoinFromAmt != null)
                    _detail('Keep at least', amount(t.minCoinFromAmt!)),
                  if (t.totalToSell != null)
                    _detail('Total to sell', amount(t.totalToSell!)),
                  if (runtime.fixedTotalSold != null)
                    _detail('Sold so far', amount(runtime.fixedTotalSold!)),
                  if (t.offerValidSeconds != null)
                    _detail('Offer valid for', _duration(t.offerValidSeconds!)),
                  if (t.lockHours != null)
                    _detail('Contract lock', '${t.lockHours} h'),
                  _detail(
                      'Address',
                      switch (t.address) {
                        'static' => 'Static, created on first post',
                        'auto' => 'New for each offer',
                        final address => address,
                      }),
                  const Divider(color: AppColors.bg, height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Text(t.enabled ? 'Enabled' : 'Disabled',
                            style: const TextStyle(
                                color: AppColors.textMuted, fontSize: 14)),
                      ),
                      Switch(
                        value: t.enabled,
                        activeThumbColor: AppColors.success,
                        onChanged: _busy
                            ? null
                            : (v) => _run((s) => s.setAmmOfferEnabled(t.id, v)),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      _action(Icons.edit, 'Edit', AppColors.accent,
                          () => _openWizard(t)),
                      if (runtime.offerIds.isNotEmpty)
                        _action(
                            Icons.open_in_new,
                            runtime.offerIds.length > 1
                                ? 'View (${runtime.offerIds.length})'
                                : 'View',
                            AppColors.textMuted,
                            () => _viewOffer(runtime)),
                      if (t.offerMode == 'fixed_total')
                        _action(Icons.restart_alt, 'Reset', AppColors.warning,
                            () => _reset(t)),
                      _action(Icons.delete_outline, 'Delete', AppColors.danger,
                          () => _delete(t)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _action(
      IconData icon, String label, Color color, VoidCallback onPressed) {
    return Expanded(
      child: TextButton(
        onPressed: _busy ? null : onPressed,
        style: TextButton.styleFrom(
          foregroundColor: color,
          padding: const EdgeInsets.symmetric(vertical: 8),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _pill(String text, Color color) {
    return Container(
      margin: const EdgeInsets.only(right: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color),
      ),
      child: Text(text, style: TextStyle(color: color, fontSize: 12)),
    );
  }

  Widget _detail(String label, String value) =>
      LabelValueRow(label, value, labelWidth: 130, spacing: 3);

  static const _rateSources = {
    'false': 'Oracle',
    'only': 'Orderbook only',
    'true': 'Oracle or orderbook',
    'all': 'Oracle and orderbook',
    'minrate': 'Orderbook, else min rate',
    'static': 'Static min rate',
  };

  static const _offerModes = {
    'standing': 'Standing',
    'fixed_total': 'Fixed total',
    'one_time': 'One-time',
    'legacy': 'Legacy',
  };

  static String _duration(int seconds) {
    if (seconds % 3600 == 0) return '${seconds ~/ 3600} h';
    if (seconds % 60 == 0) return '${seconds ~/ 60} min';
    return '$seconds s';
  }
}

class _LiveDot extends StatefulWidget {
  const _LiveDot({required this.live});

  final bool live;

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _opacity = Tween<double>(begin: 1, end: 0.25)
        .animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut));
    if (widget.live) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_LiveDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.live == oldWidget.live) return;
    if (widget.live) {
      _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: widget.live ? AppColors.success : AppColors.textFaint,
        shape: BoxShape.circle,
      ),
    );
    return Tooltip(
      message: widget.live ? 'Offers live' : 'No live offers',
      child: widget.live ? FadeTransition(opacity: _opacity, child: dot) : dot,
    );
  }
}
