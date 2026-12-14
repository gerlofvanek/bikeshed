/// `/amm/config` is POST-only, so the config is read from `window.ammTablesConfig` on `GET /amm`.
library;

import 'dart:convert';

import '../util/json_num.dart';

class AmmOfferTemplate {
  /// Kept whole so saving preserves fields this app does not model.
  final Map<String, dynamic> raw;

  const AmmOfferTemplate(this.raw);

  String get id => (raw['id'] ?? '').toString();
  String get name => (raw['name'] ?? '').toString();
  bool get enabled => _bool(raw['enabled']);
  String get coinFrom => (raw['coin_from'] ?? '').toString();
  String get coinTo => (raw['coin_to'] ?? '').toString();
  String get offerMode => (raw['offer_mode'] ?? 'standing').toString();

  double get amount => _double(raw['amount']);
  double get minRate => _double(raw['minrate']);
  double get rateTweakPercent => _double(raw['ratetweakpercent']);
  double? get revokeDriftPercent => optDouble(raw['revoke_drift_percent']);
  /// Older configs and the node's default store this as a bool.
  String get rateMode {
    final v = raw['adjust_rates_based_on_market'];
    if (v is bool) return v ? 'true' : 'false';
    final s = (v ?? 'false').toString();
    return s.isEmpty ? 'false' : s;
  }

  double? get amountStep => optDouble(raw['amount_step']);
  double? get minSwapAmount => optDouble(raw['min_swap_amount']);
  double? get minCoinFromAmt => optDouble(raw['min_coin_from_amt']);
  double? get totalToSell => optDouble(raw['total_to_sell']);
  int? get offerValidSeconds => optDouble(raw['offer_valid_seconds'])?.toInt();
  int? get lockHours => optDouble(raw['lock_hours'])?.toInt();
  String get address => (raw['address'] ?? 'static').toString();
  String get automationStrategy =>
      (raw['automation_strategy'] ?? 'accept_all').toString();
}

class AmmRuntime {
  final int activeOffers;
  final List<String> offerIds;
  final bool exhausted;
  final double? fixedTotalSold;

  const AmmRuntime({
    this.activeOffers = 0,
    this.offerIds = const [],
    this.exhausted = false,
    this.fixedTotalSold,
  });

  factory AmmRuntime.fromJson(Map json) {
    final ids = ((json['offer_ids'] as List?) ?? const [])
        .map((e) => e.toString())
        .toList();
    return AmmRuntime(
      activeOffers: optDouble(json['active_offer_count'])?.toInt() ?? ids.length,
      offerIds: ids,
      exhausted: _bool(json['exhausted']),
      fixedTotalSold: optDouble(json['fixed_total_sold']),
    );
  }
}

class AmmStatus {
  final String status;
  final String? version;
  final Map<String, AmmRuntime> runtime;

  const AmmStatus({
    required this.status,
    this.version,
    this.runtime = const {},
  });

  bool get isRunning => status == 'running';

  factory AmmStatus.fromJson(Map<String, dynamic> json) {
    final templates = (json['template_runtime'] as Map?) ?? const {};
    return AmmStatus(
      status: (json['status'] ?? 'unknown').toString(),
      version: json['amm_version']?.toString(),
      runtime: {
        for (final e in templates.entries)
          e.key.toString(): AmmRuntime.fromJson(e.value as Map),
      },
    );
  }
}

class AmmConfig {
  final Map<String, dynamic> raw;
  final bool autostart;

  const AmmConfig({required this.raw, required this.autostart});

  List<AmmOfferTemplate> get offers => ((raw['offers'] as List?) ?? const [])
      .whereType<Map>()
      .map((o) => AmmOfferTemplate(Map<String, dynamic>.from(o)))
      .toList();

  Map<String, dynamic> withOffers(List<Map<String, dynamic>> offers) =>
      {...raw, 'offers': offers};

  static final _configContent =
      RegExp(r'configContent:\s*("(?:[^"\\]|\\.)*")');
  static final _autostartInput = RegExp(r'id="autostart-amm"[^>]*>');

  factory AmmConfig.parseHtml(String html) {
    final match = _configContent.firstMatch(html);
    if (match == null) {
      throw const FormatException('no AMM config embedded in the page');
    }
    final text = (jsonDecode(match.group(1)!) as String).trim();
    final raw = text.isEmpty
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(text) as Map);
    final input = _autostartInput.firstMatch(html)?.group(0) ?? '';
    return AmmConfig(raw: raw, autostart: input.contains('checked'));
  }
}

bool _bool(dynamic v) =>
    v == true || (v is String && v.toLowerCase() == 'true');

double _double(dynamic v) => optDouble(v) ?? 0;
