class Wallet {
  final int id;
  final String name;
  final String ticker;
  final String symbol;
  final String balance;
  final String pending;
  final String connectionType;

  /// `/json/walletbalances` sends `balance: "0.0"` for a coin it has no data for yet.
  final bool haveData;

  final bool updating;

  const Wallet({
    required this.id,
    required this.name,
    required this.ticker,
    required this.symbol,
    required this.balance,
    required this.pending,
    required this.connectionType,
    this.haveData = true,
    this.updating = false,
  });

  String get uriScheme => name.toLowerCase().replaceAll(' ', '');

  factory Wallet.fromJson(Map<String, dynamic> json) {
    return Wallet(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: (json['name'] ?? '').toString(),
      ticker: (json['ticker'] ?? '').toString(),
      symbol: (json['symbol'] ?? json['ticker'] ?? '').toString(),
      balance: (json['balance'] ?? '0').toString(),
      pending: (json['pending'] ?? '0').toString(),
      connectionType: (json['connection_type'] ?? '').toString(),
      haveData: json['have_data'] != false,
      updating: json['updating'] == true,
    );
  }

  double get total =>
      (double.tryParse(balance) ?? 0) + (double.tryParse(pending) ?? 0);

  bool get settled => haveData && !updating;

  bool get hasPending => (double.tryParse(pending) ?? 0) > 0;

  static bool isXmrLikeCoin(String coin) {
    final c = coin.toLowerCase();
    return c.contains('monero') ||
        c == 'xmr' ||
        c.contains('wownero') ||
        c == 'wow';
  }

  bool get isXmrLike => isXmrLikeCoin(name) || isXmrLikeCoin(ticker);

  /// The `type_from` for spending. Walletbalances tells the variants apart only by name.
  String? get particlType {
    final n = name.toLowerCase();
    if (!n.contains('particl')) return null;
    if (n.contains('anon')) return 'anon';
    if (n.contains('blind')) return 'blind';
    return 'plain';
  }

  bool get isParticl => particlType != null;

  bool get isMweb => name.toLowerCase().contains('mweb');

  /// `/json/walletbalances` lists every variant under its base ticker.
  String get label {
    const variants = {'anon', 'blind', 'mweb'};
    final last = name.split(' ').last;
    return variants.contains(last.toLowerCase()) ? '$symbol $last' : symbol;
  }

  bool get canSwap => !isMweb;

  /// Truncated on the string: a double cannot hold eight places of a large balance.
  static String atEightPlaces(String amount) {
    final value = amount.trim();
    if (double.tryParse(value) == null) return amount;
    if (value.contains('e') || value.contains('E')) {
      return double.parse(value).toStringAsFixed(8);
    }
    final dot = value.indexOf('.');
    if (dot < 0) return '$value.00000000';
    final whole = value.substring(0, dot);
    final fraction = value.substring(dot + 1);
    return fraction.length >= 8
        ? '$whole.${fraction.substring(0, 8)}'
        : '$whole.${fraction.padRight(8, '0')}';
  }

  /// Coins sent to the plain deposit address would land in the public balance.
  bool get usesStealthAddress => const {'anon', 'blind'}.contains(particlType);
}

class WalletDetail {
  final String depositAddress;
  final String? mainAddress;

  final String? stealthAddress;

  final String? mwebAddress;

  /// `/json/wallets/<ticker>` reports the plain balance even for a Particl variant.
  final String balance;
  final String unconfirmed;

  final String? anonBalance;
  final String? anonPending;
  final String? blindBalance;
  final String? blindPending;
  final String? mwebBalance;
  final String? mwebPending;

  final bool locked;
  final bool encrypted;

  final int? account;

  const WalletDetail({
    required this.depositAddress,
    this.mainAddress,
    this.stealthAddress,
    this.mwebAddress,
    required this.balance,
    required this.unconfirmed,
    this.anonBalance,
    this.anonPending,
    this.blindBalance,
    this.blindPending,
    this.mwebBalance,
    this.mwebPending,
    required this.locked,
    required this.encrypted,
    this.account,
  });

  factory WalletDetail.fromJson(Map<String, dynamic> json) {
    return WalletDetail(
      depositAddress: (json['deposit_address'] ?? '').toString(),
      mainAddress: json['main_address']?.toString(),
      stealthAddress: json['stealth_address']?.toString(),
      mwebAddress: json['mweb_address']?.toString(),
      balance: (json['balance'] ?? '0').toString(),
      unconfirmed: (json['unconfirmed'] ?? '0').toString(),
      anonBalance: json['anon_balance']?.toString(),
      anonPending: json['anon_pending']?.toString(),
      blindBalance: json['blind_balance']?.toString(),
      blindPending: json['blind_unconfirmed']?.toString(),
      mwebBalance: json['mweb_balance']?.toString(),
      mwebPending: json['mweb_pending']?.toString(),
      locked: json['locked'] == true,
      encrypted: json['encrypted'] == true,
      account: (json['account'] as num?)?.toInt(),
    );
  }

  String balanceFor(Wallet wallet) =>
      _variant(wallet, mwebBalance, anonBalance, blindBalance) ?? balance;

  String pendingFor(Wallet wallet) =>
      _variant(wallet, mwebPending, anonPending, blindPending) ?? unconfirmed;

  static String? _variant(
          Wallet wallet, String? mweb, String? anon, String? blind) =>
      wallet.isMweb
          ? mweb
          : switch (wallet.particlType) {
              'anon' => anon,
              'blind' => blind,
              _ => null,
            };

  String get receiveAddress =>
      depositAddress.isNotEmpty ? depositAddress : mainAddress ?? '';

  String? fixedAddressFor(Wallet wallet) {
    if (wallet.isMweb) return mwebAddress;
    if (wallet.usesStealthAddress) return stealthAddress;
    return null;
  }

  bool get hasPrimaryAddress {
    final m = mainAddress;
    return m != null && m.isNotEmpty && m != depositAddress;
  }
}
