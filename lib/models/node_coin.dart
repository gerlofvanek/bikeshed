class NodeCoin {
  final int id;
  final String name;
  final double? minAmount;

  const NodeCoin({required this.id, required this.name, required this.minAmount});

  factory NodeCoin.fromJson(Map json) => NodeCoin(
        id: (json['id'] as num?)?.toInt() ?? -1,
        name: (json['name'] ?? json['ticker'] ?? '').toString(),
        minAmount: double.tryParse((json['min_amount'] ?? '').toString()),
      );
}
