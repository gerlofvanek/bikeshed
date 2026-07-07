import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/offer.dart';
import '../providers/app_state.dart';
import '../theme.dart';
import '../util/layout.dart';
import '../widgets/empty_state.dart';
import '../widgets/load_error.dart';
import '../widgets/offer_card.dart';
import '../widgets/prompts.dart';
import 'offer_detail_screen.dart';

class MyOffersScreen extends StatefulWidget {
  const MyOffersScreen({super.key});

  @override
  State<MyOffersScreen> createState() => _MyOffersScreenState();
}

class _MyOffersScreenState extends State<MyOffersScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().loadSentOffers();
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _confirmRevoke(BuildContext context, String offerId) async {
    final confirmed = await confirm(context,
        title: 'Revoke Offer',
        message:
            'Are you sure you want to revoke this offer? This cannot be undone.',
        action: 'Revoke',
        actionColor: AppColors.danger);
    if (confirmed && context.mounted) {
      final ok = await context.read<AppState>().revokeOffer(offerId);
      if (context.mounted) {
        toastResult(context, ok, ok ? 'Offer revoked' : 'Failed to revoke offer');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final all = state.sentOffers;
    final active = all.where((o) => !o.isExpired && !o.isRevoked).toList();
    final expired = all.where((o) => o.isExpired && !o.isRevoked).toList();
    final revoked = all.where((o) => o.isRevoked).toList();

    final isLoading = state.sentOffersState == LoadState.loading;

    return Column(
      children: [
        TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: 'Active (${active.length})'),
            Tab(text: 'Expired (${expired.length})'),
            Tab(text: 'Revoked (${revoked.length})'),
          ],
        ),
        Expanded(
          child: isLoading && all.isEmpty
              ? Center(
                  child: CircularProgressIndicator(color: AppColors.accent))
              : state.sentOffersError != null && all.isEmpty
                  ? LoadError(
                      message: state.sentOffersError,
                      onRetry: state.loadSentOffers,
                    )
                  : TabBarView(
                      controller: _tabs,
                      children: [
                        _buildList(context, active, state),
                        _buildList(context, expired, state),
                        _buildList(context, revoked, state),
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _buildList(BuildContext context, List<Offer> offers, AppState state) {
    // Inside the TabBarView: the indicator ignores a list nested under a PageView.
    return RefreshIndicator(
      onRefresh: state.loadSentOffers,
      child: offers.isEmpty
          ? const EmptyState(
              icon: Icons.storefront_outlined,
              message: 'No offers here',
              hint: 'Pull down to refresh',
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding:
                  const EdgeInsets.only(top: 8, bottom: 16 + navBarClearance),
              itemCount: offers.length,
              itemBuilder: (ctx, i) {
                final offer = offers[i];
                return OfferCard(
                  offer: offer,
                  showActions: true,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => OfferDetailScreen(offer: offer)),
                  ),
                  onRevoke: () => _confirmRevoke(context, offer.offerId),
                );
              },
            ),
    );
  }
}
