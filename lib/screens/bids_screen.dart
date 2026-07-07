import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/bid.dart';
import '../models/bid_filter.dart';
import '../models/smart_buy.dart';
import '../providers/app_state.dart';
import '../theme.dart';
import '../util/layout.dart';
import '../widgets/bid_card.dart';
import '../widgets/empty_state.dart';
import '../widgets/load_error.dart';
import '../widgets/plan_group_card.dart';
import '../widgets/prompts.dart';
import 'bid_detail_screen.dart';

class BidsScreen extends StatefulWidget {
  const BidsScreen({super.key});

  @override
  State<BidsScreen> createState() => _BidsScreenState();
}

class _BidsScreenState extends State<BidsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().loadBids();
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _abandon(
      BuildContext context, AppState state, Bid bid, String message) async {
    final confirmed = await confirm(context,
        title: 'Abandon Bid',
        message: message,
        action: 'Abandon Bid',
        actionColor: AppColors.danger);
    if (!confirmed || !context.mounted) return;
    final ok = await state.abandonBid(bid.bidId);
    if (context.mounted) {
      toastResult(context, ok, ok ? 'Bid abandoned' : 'Failed to abandon bid');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final isLoading = state.bidsState == LoadState.loading;

    return Column(
      children: [
        TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: 'Sent (${state.sentBids.length})'),
            Tab(text: 'Received (${state.bids.length})'),
          ],
        ),
        Expanded(
          child: isLoading && state.bids.isEmpty
              ? Center(
                  child: CircularProgressIndicator(color: AppColors.accent))
              : state.bidsError != null &&
                      state.bids.isEmpty &&
                      state.sentBids.isEmpty
                  ? LoadError(
                      message: state.bidsError,
                      onRetry: state.loadBids,
                    )
                  : ValueListenableBuilder<BidFilter>(
                      valueListenable: state.bidFilter,
                      builder: (context, filter, _) => Column(
                        children: [
                          if (!filter.isEmpty) _filterBar(state, filter),
                          Expanded(
                            child: TabBarView(
                              controller: _tabs,
                              children: [
                                _buildList(
                                    context, state.sentBids, state, filter,
                                    wasSent: true),
                                _buildList(context, state.bids, state, filter),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _filterBar(AppState state, BidFilter filter) {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.only(left: 12, right: 4),
      child: Row(
        children: [
          const Icon(Icons.filter_alt, color: AppColors.textMuted, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              filter.summary,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: () => state.bidFilter.value = const BidFilter(),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }

  void _openBid(BuildContext context, Bid bid) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => BidDetailScreen(bid: bid)),
    );
  }

  static PlanShortfall? _shortfall(AppState state, List<Bid> legs) =>
      PlanShortfall.of(legs, state.coinMinimumNamed(legs.first.coinFrom));

  List<Object> _groupSmartBuys(List<Bid> bids, AppState state) {
    final groups = <String, List<Bid>>{};
    final entries = <Object>[];

    for (final bid in bids) {
      final planId = bid.planId;
      if (planId == null || planId.isEmpty) {
        entries.add(bid);
        continue;
      }
      final existing = groups[planId];
      if (existing == null) {
        final legs = <Bid>[bid];
        groups[planId] = legs;
        entries.add(legs);
      } else {
        existing.add(bid);
      }
    }

    return entries
        .map((e) => e is List<Bid> && e.length == 1 && _shortfall(state, e) == null
            ? e.first
            : e)
        .toList();
  }

  Widget _buildList(
    BuildContext context,
    List<Bid> bids,
    AppState state,
    BidFilter filter, {
    bool wasSent = false,
  }) {
    final entries =
        _groupSmartBuys(bids, state).where(filter.matchesEntry).toList();
    // Inside the TabBarView: the indicator ignores a list nested under a PageView.
    return RefreshIndicator(
      onRefresh: state.loadBids,
      child: bids.isEmpty
          ? const EmptyState(
              icon: Icons.handshake_outlined,
              message: 'No bids here',
              hint: 'Pull down to refresh',
            )
          : entries.isEmpty
              ? const EmptyState(
                  icon: Icons.search_off,
                  message: 'Nothing matches the filter',
                  hint: 'Clear it to see the rest',
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding:
                      const EdgeInsets.only(top: 8, bottom: 16 + navBarClearance),
                  itemCount: entries.length,
                  itemBuilder: (ctx, i) {
                    final entry = entries[i];
                    if (entry is List<Bid>) {
                      final shortfall =
                          wasSent ? _shortfall(state, entry) : null;
                      final canRetry = shortfall != null &&
                          !state.retryInFlight(shortfall.planId, entry.length);
                      return PlanGroupCard(
                        legs: entry,
                        wasSent: wasSent,
                        shortfall: canRetry ? shortfall : null,
                        onRetry: canRetry
                            ? () => state.requestSmartBuyRetry(shortfall)
                            : null,
                        onTapLeg: (leg) => _openBid(context, leg),
                        onAbandonLeg: wasSent && state.debugUi
                            ? (leg) => _abandon(
                                context,
                                state,
                                leg,
                                'Abandon this leg of the Smart Buy? '
                                'The other legs are unaffected.')
                            : null,
                      );
                    }
                    final bid = entry as Bid;
                    return BidCard(
                      bid: bid,
                      wasSent: wasSent,
                      onTap: () => _openBid(context, bid),
                      onAbandon: wasSent && bid.isActive && state.debugUi
                          ? () => _abandon(context, state, bid,
                              'Abandon this bid? This cannot be undone.')
                          : null,
                    );
                  },
                ),
    );
  }
}
