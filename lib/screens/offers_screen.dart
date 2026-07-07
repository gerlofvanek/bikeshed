// Not opened anywhere yet; kept to be wired in later.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/offer.dart';
import '../providers/app_state.dart';
import '../theme.dart';
import '../widgets/load_error.dart';
import '../widgets/offer_card.dart';
import 'offer_detail_screen.dart';

class OffersScreen extends StatefulWidget {
  const OffersScreen({super.key});

  @override
  State<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends State<OffersScreen> {
  String _filterFrom = 'Any';
  String _filterTo = 'Any';
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().loadOffers();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Offer> _filtered(List<Offer> offers) {
    bool picked(String coin, String filter) =>
        filter == 'Any' || coin.toLowerCase() == filter.toLowerCase();
    final q = _searchController.text.toLowerCase();
    final list = offers
        .where((o) =>
            picked(o.coinFrom, _filterFrom) &&
            picked(o.coinTo, _filterTo) &&
            (o.coinFrom.toLowerCase().contains(q) ||
                o.coinTo.toLowerCase().contains(q)))
        .toList();

    list.sort((a, b) {
      final ra = double.tryParse(a.rate) ?? double.infinity;
      final rb = double.tryParse(b.rate) ?? double.infinity;
      return ra.compareTo(rb);
    });
    return list;
  }

  Set<String> _coins(List<Offer> offers, bool from) {
    return {
      'Any',
      ...offers.map((o) => from ? o.coinFrom : o.coinTo),
    };
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final offers = _filtered(state.offers);
    final isLoading = state.offersState == LoadState.loading;

    return RefreshIndicator(
      onRefresh: state.loadOffers,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _buildFilters(state.offers)),
          if (isLoading && state.offers.isEmpty)
            SliverFillRemaining(
              child: Center(
                child: CircularProgressIndicator(color: AppColors.accent),
              ),
            )
          else if (state.offersError != null && state.offers.isEmpty)
            SliverFillRemaining(
              child: LoadError(
                  message: state.offersError, onRetry: state.loadOffers),
            )
          else if (offers.isEmpty)
            const SliverFillRemaining(child: _EmptyState())
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (ctx, i) {
                  final offer = offers[i];
                  void open({bool bid = false}) => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              OfferDetailScreen(offer: offer, autoOpenBid: bid),
                        ),
                      );
                  return OfferCard(
                    offer: offer,
                    onTap: open,
                    onSwap: () => open(bid: true),
                  );
                },
                childCount: offers.length,
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
      ),
    );
  }

  Widget _buildFilters(List<Offer> allOffers) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            style: const TextStyle(color: Colors.white, fontSize: 15),
            decoration: InputDecoration(
              hintText: 'Search coins...',
              prefixIcon: const Icon(Icons.search, color: AppColors.textMuted, size: 20),
              contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, color: AppColors.textMuted, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                    )
                  : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _dropdown('Send', _coins(allOffers, false).toList(), _filterTo,
                  (v) => setState(() => _filterTo = v!))),
              const SizedBox(width: 8),
              Expanded(child: _dropdown('Receive', _coins(allOffers, true).toList(), _filterFrom,
                  (v) => setState(() => _filterFrom = v!))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dropdown(String label, List<String> items, String value, ValueChanged<String?> onChanged) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        isDense: true,
      ),
      dropdownColor: AppColors.surface,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      items: items
          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
          .toList(),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.list_alt, color: AppColors.textFaint, size: 48),
          SizedBox(height: 12),
          Text('No offers available', style: TextStyle(color: AppColors.textMuted, fontSize: 17)),
          SizedBox(height: 4),
          Text('Pull down to refresh', style: TextStyle(color: AppColors.textFaint, fontSize: 14)),
        ],
      ),
    );
  }
}
