import 'bid.dart';

enum BidStatus {
  active('In progress'),
  completed('Completed'),
  expired('Expired'),
  failed('Failed'),
  abandoned('Abandoned');

  const BidStatus(this.label);

  final String label;

  static BidStatus of(Bid bid) {
    if (bid.isAbandoned) return BidStatus.abandoned;
    if (bid.isCompleted) return BidStatus.completed;
    // The node counts an expired bid as failed.
    if (bid.bidState.contains('Expired')) return BidStatus.expired;
    if (bid.isFailed) return BidStatus.failed;
    if (bid.isExpired) return BidStatus.expired;
    return BidStatus.active;
  }
}

enum BidKind {
  smartBuy('Smart Buy'),
  single('Single bid');

  const BidKind(this.label);

  final String label;

  static BidKind of(Bid bid) =>
      bid.isSmartBuyLeg ? BidKind.smartBuy : BidKind.single;
}

class BidFilter {
  final Set<BidStatus> statuses;
  final Set<BidKind> kinds;

  const BidFilter({this.statuses = const {}, this.kinds = const {}});

  bool get isEmpty => statuses.isEmpty && kinds.isEmpty;

  int get count => statuses.length + kinds.length;

  bool matches(Bid bid) =>
      (statuses.isEmpty || statuses.contains(BidStatus.of(bid))) &&
      (kinds.isEmpty || kinds.contains(BidKind.of(bid)));

  bool matchesEntry(Object entry) =>
      entry is List<Bid> ? entry.any(matches) : matches(entry as Bid);

  BidFilter toggleStatus(BidStatus status) =>
      BidFilter(statuses: _toggled(statuses, status), kinds: kinds);

  BidFilter toggleKind(BidKind kind) =>
      BidFilter(statuses: statuses, kinds: _toggled(kinds, kind));

  String get summary =>
      [...statuses.map((s) => s.label), ...kinds.map((k) => k.label)].join(', ');

  static Set<T> _toggled<T>(Set<T> set, T value) {
    final next = {...set};
    if (!next.remove(value)) next.add(value);
    return next;
  }
}
