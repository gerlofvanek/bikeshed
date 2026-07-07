/// Exact decimal rounding, kept off doubles.
class Ratio {
  final BigInt num;
  final BigInt den;

  const Ratio(this.num, this.den);

  static final zero = Ratio(BigInt.zero, BigInt.one);

  static Ratio? parse(String s) {
    final m = RegExp(r'^(\d*)(?:\.(\d*))?$').firstMatch(s.trim());
    if (m == null) return null;
    final whole = m[1]!;
    final frac = m[2] ?? '';
    if (whole.isEmpty && frac.isEmpty) return null;
    return Ratio(BigInt.parse('${whole.isEmpty ? '0' : whole}$frac'),
        BigInt.from(10).pow(frac.length));
  }

  bool get isZero => num == BigInt.zero;

  int compareTo(Ratio o) => (num * o.den).compareTo(o.num * den);

  Ratio get inverse => Ratio(den, num);

  Ratio operator *(Ratio o) => Ratio(num * o.num, den * o.den);

  String format(int places, {required bool up}) {
    final scaled = num * BigInt.from(10).pow(places);
    var q = scaled ~/ den;
    if (up && q * den != scaled) q += BigInt.one;
    final digits = q.toString().padLeft(places + 1, '0');
    final cut = digits.length - places;
    final s = '${digits.substring(0, cut)}.${digits.substring(cut)}';
    return s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
}

/// Rounded against the viewer, so no rate reads better than the offer.
String payText(Ratio r, [int places = 8]) => r.format(places, up: true);
String receiveText(Ratio r, [int places = 8]) =>
    r.isZero ? '-' : r.format(places, up: false);

String plainAmount(double v) {
  final text = v.toStringAsFixed(8);
  return text.contains('.')
      ? text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
      : text;
}
