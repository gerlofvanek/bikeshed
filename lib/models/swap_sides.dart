/// The node names coins from the maker's side: `coin_from` is what the maker sells.
class SwapSides {
  final String sendAmount;
  final String sendCoin;
  final String receiveAmount;
  final String receiveCoin;

  final String rate;
  final String rateUnit;

  const SwapSides({
    required this.sendAmount,
    required this.sendCoin,
    required this.receiveAmount,
    required this.receiveCoin,
    required this.rate,
    required this.rateUnit,
  });
}
