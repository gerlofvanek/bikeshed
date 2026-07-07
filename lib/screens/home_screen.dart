import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/bid_filter.dart';
import '../models/smart_buy.dart';
import '../providers/app_state.dart';
import '../services/node_stream.dart';
import '../services/notification_log.dart';
import '../services/notifications.dart';
import '../services/payment_links.dart';
import '../theme.dart';
import '../widgets/bid_filter_sheet.dart';
import 'amm_screen.dart';
import 'bids_screen.dart';
import 'my_offers_screen.dart';
import 'notifications_screen.dart';
import 'settings_screen.dart';
import 'smart_buy_screen.dart';
import 'wallet_detail_screen.dart';
import 'wallets_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _buyTab = 2;
  static const _swapsTab = 3;

  int _currentIndex = _buyTab;

  final _screens = const [
    AmmScreen(),
    MyOffersScreen(),
    SmartBuyScreen(),
    BidsScreen(),
    WalletsScreen(),
  ];

  static const _tabFeeds = <Set<NodeFeed>>[
    {NodeFeed.wallets, NodeFeed.amm},
    {NodeFeed.sentOffers},
    {NodeFeed.wallets},
    {NodeFeed.bids},
    {NodeFeed.wallets},
  ];

  late final ValueNotifier<PlanShortfall?> _retryRequest;
  late final ValueNotifier<BidFilter> _bidFilter;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _retryRequest = state.smartBuyRetry;
    _bidFilter = state.bidFilter;
    _retryRequest.addListener(_showBuyTab);
    AppNotifications.tapped.addListener(_openTapped);
    PaymentLinks.incoming.addListener(_openLink);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openTapped();
      _openLink();
    });
  }

  void _openLink() {
    final link = PaymentLinks.incoming.value;
    if (link == null || !mounted) return;
    PaymentLinks.incoming.value = null;
    openPaymentRequest(context, link);
  }

  void _openTapped() {
    final tap = AppNotifications.tapped.value;
    if (tap == null || !mounted) return;
    AppNotifications.tapped.value = null;
    openNotificationTarget(context, tap.kind, tap.target);
  }

  void _showTab(int index) {
    setState(() => _currentIndex = index);
    context.read<AppState>().loadFiatRates();
  }

  void _showBuyTab() {
    if (_retryRequest.value != null && _currentIndex != _buyTab) {
      _showTab(_buyTab);
    }
  }

  void _push(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  Widget _badgeButton(IconData icon, int count, String tooltip,
          VoidCallback onPressed) =>
      IconButton(
        icon: Badge(
          isLabelVisible: count > 0,
          label: Text('$count'),
          backgroundColor: AppColors.accent,
          textColor: AppColors.onAccent,
          child: Icon(icon),
        ),
        tooltip: tooltip,
        onPressed: onPressed,
      );

  @override
  void dispose() {
    _retryRequest.removeListener(_showBuyTab);
    AppNotifications.tapped.removeListener(_openTapped);
    PaymentLinks.incoming.removeListener(_openLink);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.swap_horiz,
                  color: AppColors.onAccent, size: 18),
            ),
            const SizedBox(width: 8),
            const Text(
              'BikeShed',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          if (_currentIndex == _swapsTab)
            ValueListenableBuilder<BidFilter>(
              valueListenable: _bidFilter,
              builder: (context, filter, _) => _badgeButton(
                  Icons.filter_list,
                  filter.count,
                  'Filter swaps',
                  () => showBidFilterSheet(context, _bidFilter)),
            ),
          Consumer<NotificationLog>(
            builder: (context, log, _) => _badgeButton(
                Icons.notifications_none,
                log.unread,
                log.unread == 0
                    ? 'Notifications'
                    : 'Notifications, ${log.unread} unread',
                () => _push(const NotificationsScreen())),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () => _push(const SettingsScreen()),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: Selector<AppState, bool>(
            selector: (_, state) => state.busy(_tabFeeds[_currentIndex]),
            builder: (_, busy, _) => SizedBox(
              height: 2,
              child: busy
                  ? LinearProgressIndicator(
                      minHeight: 2,
                      color: AppColors.accent,
                      backgroundColor: Colors.transparent,
                    )
                  : null,
            ),
          ),
        ),
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: Stack(
        children: [
          Positioned.fill(
            // No backdrop blur: it can't be faded in, and an unfaded one leaves a seam.
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.bg.withValues(alpha: 0),
                    AppColors.bg.withValues(alpha: 0.34),
                    AppColors.bg.withValues(alpha: 0.8),
                    AppColors.bg,
                  ],
                  stops: const [0, 0.28, 0.55, 1],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppColors.card, AppColors.surface],
                  ),
                  border: Border.all(
                      color: AppColors.border.withValues(alpha: 0.3)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.55),
                      blurRadius: 22,
                      spreadRadius: -4,
                      offset: const Offset(0, 10),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 6,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: NavigationBarTheme(
                  data: NavigationBarThemeData(
                    backgroundColor: Colors.transparent,
                    indicatorColor: AppColors.accent,
                    indicatorShape: const StadiumBorder(),
                    overlayColor:
                        const WidgetStatePropertyAll(Colors.transparent),
                    labelTextStyle: WidgetStateProperty.resolveWith(
                      (states) => TextStyle(
                        fontSize: 12,
                        color: states.contains(WidgetState.selected)
                            ? AppColors.accent
                            : AppColors.textMuted,
                        fontWeight: states.contains(WidgetState.selected)
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                    iconTheme: WidgetStateProperty.resolveWith(
                      (states) => IconThemeData(
                        size: 22,
                        color: states.contains(WidgetState.selected)
                            ? AppColors.onAccent
                            : AppColors.textMuted,
                      ),
                    ),
                  ),
                  child: NavigationBar(
                    selectedIndex: _currentIndex,
                    onDestinationSelected: _showTab,
                    height: 68,
                    elevation: 0,
                    backgroundColor: Colors.transparent,
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.auto_graph_outlined),
                        selectedIcon: Icon(Icons.auto_graph),
                        label: 'AMM',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.storefront_outlined),
                        selectedIcon: Icon(Icons.storefront),
                        label: 'My Offers',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.bolt_outlined),
                        selectedIcon: Icon(Icons.bolt),
                        label: 'Buy',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.handshake_outlined),
                        selectedIcon: Icon(Icons.handshake),
                        label: 'Swaps',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.account_balance_wallet_outlined),
                        selectedIcon: Icon(Icons.account_balance_wallet),
                        label: 'Wallets',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
