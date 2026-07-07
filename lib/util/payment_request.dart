class PaymentRequest {
  const PaymentRequest({required this.address, this.coin, this.amount});

  final String? coin;
  final String address;

  final String? amount;

  /// BIP21: an unknown `req-` parameter must refuse the payment.
  factory PaymentRequest.parse(String text) {
    final trimmed = text.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme.isEmpty) {
      return PaymentRequest(address: trimmed);
    }
    final params = uri.queryParameters;
    for (final key in params.keys) {
      if (key.startsWith('req-')) {
        throw FormatException('The request requires "$key", which this app '
            'does not support.');
      }
    }
    final amount = params['amount'] ?? params['tx_amount'];
    if (amount != null && (double.tryParse(amount) ?? 0) <= 0) {
      throw FormatException('The request\'s amount "$amount" is not valid.');
    }
    // EIP-681 follows the address with @chain_id and /function.
    final address = uri.path.split(RegExp('[@/]')).first;
    return PaymentRequest(coin: uri.scheme, address: address, amount: amount);
  }
}
