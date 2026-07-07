import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../services/notification_log.dart';
import '../theme.dart';
import '../util/stamp.dart';
import '../widgets/prompts.dart';
import 'bid_detail_screen.dart';
import 'offer_detail_screen.dart';
import 'wallet_detail_screen.dart';

Future<void> openNotificationTarget(
    BuildContext context, NotificationKind kind, String target) async {
  final state = context.read<AppState>();
  void missing(String message) =>
      toast(context, message, color: AppColors.danger);
  Future<void> push(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  switch (kind) {
    case NotificationKind.bid:
      final bid = await state.findBid(target);
      if (!context.mounted) return;
      if (bid == null) return missing('That bid is no longer listed.');
      await push(BidDetailScreen(bid: bid));
    case NotificationKind.offer:
      await openOffer(context, target);
    case NotificationKind.wallet:
      final wallet = await state.findWallet((w) => w.ticker == target);
      if (!context.mounted) return;
      if (wallet == null) return missing('No $target wallet on this node.');
      await push(WalletDetailScreen(wallet: wallet, initialTab: 1));
    case NotificationKind.node:
    case NotificationKind.other:
      break;
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  bool _opening = false;

  late final Set<String> _wasUnread;

  @override
  void initState() {
    super.initState();
    final log = context.read<NotificationLog>();
    _wasUnread = {
      for (final entry in log.entries)
        if (!entry.read) entry.key,
    };
    // After the frame: marking read notifies the bell, which is building us.
    WidgetsBinding.instance.addPostFrameCallback((_) => log.markAllRead());
  }

  @override
  Widget build(BuildContext context) {
    final log = context.watch<NotificationLog>();
    final entries = log.entries;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined),
            tooltip: 'Clear the history',
            onPressed: entries.isEmpty ? null : () => _confirmClear(context),
          ),
        ],
      ),
      body: entries.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Nothing yet. Notifications the watcher posts are kept here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textFaint, fontSize: 14),
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: log.load,
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                itemCount: entries.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) => _Entry(
                  entry: entries[i],
                  unread: _wasUnread.contains(entries[i].key),
                  onTap: entries[i].canOpen ? () => _open(entries[i]) : null,
                ),
              ),
            ),
    );
  }

  Future<void> _open(LoggedNotification entry) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      await openNotificationTarget(context, entry.kind, entry.target!);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _confirmClear(BuildContext context) async {
    final log = context.read<NotificationLog>();
    final confirmed = await confirm(context,
        title: 'Clear the history',
        message: 'Removes every notification listed here. The notifications '
            'Android is still showing are not touched.',
        action: 'Clear',
        actionColor: AppColors.danger);
    if (confirmed) await log.clear();
  }
}

class _Entry extends StatelessWidget {
  const _Entry({required this.entry, required this.unread, this.onTap});

  final LoggedNotification entry;

  final bool unread;

  final VoidCallback? onTap;

  static IconData _iconFor(NotificationKind kind) => switch (kind) {
        NotificationKind.bid => Icons.swap_horiz,
        NotificationKind.offer => Icons.local_offer_outlined,
        NotificationKind.wallet => Icons.account_balance_wallet_outlined,
        NotificationKind.node => Icons.system_update_alt,
        NotificationKind.other => Icons.notifications_none,
      };

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: _content(),
        ),
      ),
    );
  }

  Widget _content() => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: unread ? 'Unread' : 'Read',
          child: Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(top: 5, right: 10),
            decoration: BoxDecoration(
              color: unread ? AppColors.accent : Colors.transparent,
              shape: BoxShape.circle,
            ),
          ),
        ),
        Icon(_iconFor(entry.kind),
            size: 20,
            color: unread ? AppColors.accent : AppColors.textFaint),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(entry.title,
                  style: TextStyle(
                      color: AppColors.text,
                      fontSize: 15,
                      fontWeight:
                          unread ? FontWeight.w700 : FontWeight.w500)),
              const SizedBox(height: 2),
              Text(entry.body,
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 13)),
              const SizedBox(height: 4),
              Text(formatStamp(entry.at),
                  style: const TextStyle(
                      color: AppColors.textFaint, fontSize: 12)),
            ],
          ),
        ),
        if (onTap != null)
          const Padding(
            padding: EdgeInsets.only(left: 6, top: 2),
            child: Icon(Icons.chevron_right,
                size: 18, color: AppColors.textFaint),
          ),
      ],
    );
}
