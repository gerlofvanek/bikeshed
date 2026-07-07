import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/wallet.dart';
import '../providers/app_state.dart';
import '../theme.dart';
import '../util/layout.dart';
import '../widgets/coin_icon.dart';
import '../widgets/empty_state.dart';
import '../widgets/load_error.dart';
import '../widgets/prompts.dart';
import 'wallet_detail_screen.dart';

class WalletsScreen extends StatefulWidget {
  const WalletsScreen({super.key});

  @override
  State<WalletsScreen> createState() => _WalletsScreenState();
}

class _WalletsScreenState extends State<WalletsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => context.read<AppState>().loadWallets());
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final wallets = state.wallets;
    final isLoading = state.walletsState == LoadState.loading;

    return RefreshIndicator(
      onRefresh: () => state.loadWallets(),
      child: isLoading && wallets.isEmpty
          ? Center(child: CircularProgressIndicator(color: AppColors.accent))
          : state.walletsError != null && wallets.isEmpty
              ? LoadError(
                  message: state.walletsError,
                  onRetry: state.loadWallets,
                )
              : wallets.isEmpty
                  ? const EmptyState(
                      icon: Icons.account_balance_wallet_outlined,
                      message: 'No wallets configured',
                      hint: 'Pull down to refresh',
                    )
                  : ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                          12, 0, 12, 16 + navBarClearance),
                      itemCount: wallets.length + 1,
                      itemBuilder: (_, i) => i == 0
                          ? _buildSummaryCard(wallets, state)
                          : _WalletCard(wallet: wallets[i - 1]),
                    ),
    );
  }

  Widget _buildSummaryCard(List<Wallet> wallets, AppState state) {
    final withBalance =
        wallets.where((w) => (double.tryParse(w.balance) ?? 0) > 0).length;
    final currency = state.fiatCurrency;
    final total = state.fiatTotal;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      padding: const EdgeInsets.all(16),
      decoration: heroDecoration,
      child: Row(
        children: [
          Icon(Icons.account_balance_wallet, color: AppColors.accent, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Wallets', style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                Text(
                  '${wallets.length} total · $withBalance with balance',
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                ),
                if (currency != null && total != null)
                  Text(
                    '${currency.format(total)} ${currency.ticker}',
                    style: TextStyle(
                        color: AppColors.accent,
                        fontSize: 14,
                        fontWeight: FontWeight.bold),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WalletCard extends StatelessWidget {
  final Wallet wallet;
  const _WalletCard({required this.wallet});

  @override
  Widget build(BuildContext context) {
    final balance = double.tryParse(wallet.balance) ?? 0;
    final hasBalance = balance > 0;
    final state = context.watch<AppState>();
    final currency = state.fiatCurrency;
    final fiat =
        currency == null ? null : state.fiatValue(wallet.ticker, balance);
    final price = currency == null ? null : state.fiatValue(wallet.ticker, 1);

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      color: AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => WalletDetailScreen(wallet: wallet)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CoinIcon(coinName: wallet.name.toLowerCase(), size: 42),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      wallet.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        text: wallet.symbol,
                        children: [
                          if (price != null)
                            TextSpan(
                              text: ' · ${currency!.formatPrice(price)}',
                              style:
                                  const TextStyle(color: AppColors.textMuted),
                            ),
                        ],
                      ),
                      style: const TextStyle(
                          color: AppColors.textFaint, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  GestureDetector(
                    onLongPress: () =>
                        copyText(context, wallet.balance, 'Balance'),
                    child: Text(
                      Wallet.atEightPlaces(wallet.balance),
                      style: TextStyle(
                        color: hasBalance ? Colors.white : AppColors.textFaint,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  if (currency != null && fiat != null)
                    Text(
                      currency.format(fiat),
                      style: TextStyle(
                        color: hasBalance
                            ? AppColors.textMuted
                            : AppColors.textFaint,
                        fontSize: 12,
                      ),
                    ),
                  if (wallet.hasPending)
                    Text(
                      '+${Wallet.atEightPlaces(wallet.pending)} pending',
                      style: const TextStyle(
                        color: AppColors.warning,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, color: AppColors.textFaint, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
