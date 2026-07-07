typedef PricePoint = (DateTime, double);

/// Each coin_from point is divided by the coin_to price nearest it in time.
List<PricePoint> pairRates(List<PricePoint> from, List<PricePoint> to) {
  if (from.isEmpty || to.isEmpty) return const [];
  final rates = <PricePoint>[];
  var j = 0;
  for (final (time, price) in from) {
    while (j + 1 < to.length &&
        to[j + 1].$1.difference(time).abs() <=
            to[j].$1.difference(time).abs()) {
      j++;
    }
    final quote = to[j].$2;
    if (price > 0 && quote > 0) rates.add((time, price / quote));
  }
  return rates;
}
