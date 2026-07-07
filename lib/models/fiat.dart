import 'wallet.dart';

/// The node's `Fiat` enum.
enum FiatCurrency {
  usd('USD', '\$'),
  gbp('GBP', '£'),
  eur('EUR', '€');

  const FiatCurrency(this.ticker, this.symbol);

  final String ticker;
  final String symbol;

  /// The node only fetches USD rates; GBP and EUR come back empty.
  static const selectable = [usd];

  static FiatCurrency? fromTicker(String? ticker) =>
      values.where((c) => c.ticker == ticker).firstOrNull;

  String format(double value) {
    if (value > 0 && value < 0.01) return '<${symbol}0.01';
    return _fixed(value, 2);
  }

  /// The node's `formatPrice` steps, but decimals stop at 10,000: BTC is quoted in whole dollars.
  String formatPrice(double value) {
    if (value < 0.000001) return '$symbol${value.toStringAsExponential(2)}';
    if (value < 0.001) return _fixed(value, 8);
    if (value < 1) return _fixed(value, 4);
    if (value < 10) return _fixed(value, 3);
    if (value < 1000) return _fixed(value, 2);
    if (value < 10000) return _fixed(value, 1);
    return _fixed(value, 0);
  }

  String _fixed(double value, int decimals) {
    final fixed = value.toStringAsFixed(decimals);
    final dot = fixed.contains('.') ? fixed.indexOf('.') : fixed.length;
    final whole = fixed.substring(0, dot);
    final grouped = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) grouped.write(',');
      grouped.write(whole[i]);
    }
    return '$symbol$grouped${fixed.substring(dot)}';
  }
}

class FiatConversion {
  const FiatConversion(this.currency, this.rate);

  final FiatCurrency currency;

  final double rate;

  String toCoin(String text, {required bool fromFiat}) {
    final trimmed = text.trim();
    if (!fromFiat) return trimmed;
    final value = double.tryParse(trimmed);
    if (value == null) return trimmed;
    return Wallet.atEightPlaces((value / rate).toString());
  }

  String toFiat(String amount) {
    final value = double.tryParse(amount.trim());
    if (value == null) return amount.trim();
    return (value * rate).toStringAsFixed(2);
  }

  String? counterpart(String text,
      {required bool inFiat, required String coinLabel}) {
    final value = double.tryParse(text.trim());
    if (value == null) return null;
    return inFiat
        ? '≈ ${Wallet.atEightPlaces((value / rate).toString())} $coinLabel'
        : '≈ ${currency.format(value * rate)} ${currency.ticker}';
  }
}
