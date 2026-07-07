/// The node pre-formats these: the amount as a display string, the time as text.
library;

import '../util/json_num.dart';

class WalletTx {
  final String txid;

  final String type;

  /// Always positive; [type] gives the direction.
  final String amount;

  final int confirmations;

  /// In the node's timezone.
  final String stamp;

  final String address;

  final String? txClass;

  final bool isSwap;

  final int? height;

  const WalletTx({
    required this.txid,
    required this.type,
    required this.amount,
    required this.confirmations,
    required this.stamp,
    this.address = '',
    this.txClass,
    this.isSwap = false,
    this.height,
  });

  bool get isIncoming => type == 'Incoming';
  bool get isOutgoing => type == 'Outgoing';
  bool get isPending => confirmations < 1;

  factory WalletTx.fromJson(Map json) {
    return WalletTx(
      txid: (json['txid'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
      amount: (json['amount'] ?? '0').toString(),
      confirmations: _int(json['confirmations']),
      stamp: (json['timestamp'] ?? '').toString(),
      address: (json['address'] ?? '').toString(),
      txClass: json['tx_class']?.toString(),
      isSwap: json['is_swap'] == true,
      height: json['height'] == null ? null : _int(json['height']),
    );
  }
}

class WalletTxPage {
  final List<WalletTx> transactions;
  final int pageNo;
  final int totalPages;
  final int total;
  final String filter;

  const WalletTxPage({
    this.transactions = const [],
    this.pageNo = 1,
    this.totalPages = 1,
    this.total = 0,
    this.filter = 'all',
  });

  bool get hasMore => pageNo < totalPages;

  factory WalletTxPage.fromJson(Map json) {
    return WalletTxPage(
      transactions: ((json['transactions'] as List?) ?? const [])
          .whereType<Map>()
          .map(WalletTx.fromJson)
          .toList(),
      pageNo: _int(json['page_no'], 1),
      totalPages: _int(json['total_pages'], 1),
      total: _int(json['total']),
      filter: (json['filter'] ?? 'all').toString(),
    );
  }
}

/// Numbers from the node, strings from a coin daemon.
int _int(dynamic v, [int fallback = 0]) => optInt(v) ?? fallback;
