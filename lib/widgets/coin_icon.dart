import 'package:flutter/material.dart';
import '../theme.dart';

/// Artwork from the web UI's `static/images/coins`.
class CoinIcon extends StatelessWidget {
  final String coinName;
  final double size;

  const CoinIcon({super.key, required this.coinName, this.size = 32});

  static const _assets = <String>{
    'bitcoin',
    'bitcoin_cash',
    'dash',
    'decred',
    'dogecoin',
    'ethereum',
    'firo',
    'litecoin',
    'litecoin_mweb',
    'monero',
    'namecoin',
    'particl',
    'particl_anon',
    'particl_blind',
    'pivx',
    'usdc_arc',
    'usdt0_stable',
    'wownero',
    'zano',
  };

  /// Tickers, and names that don't normalise onto their asset (BCH's `BitcoinCash`).
  static const _aliases = <String, String>{
    'bitcoincash': 'bitcoin_cash',
    'btc': 'bitcoin',
    'bch': 'bitcoin_cash',
    'dcr': 'decred',
    'doge': 'dogecoin',
    'eth': 'ethereum',
    'ltc': 'litecoin',
    'ltc_mweb': 'litecoin_mweb',
    'xmr': 'monero',
    'nmc': 'namecoin',
    'part': 'particl',
    'part_anon': 'particl_anon',
    'part_blind': 'particl_blind',
    'wow': 'wownero',
  };

  static const _colors = <String, Color>{
    'bitcoin': Color(0xFFF7931A),
    'monero': Color(0xFFFF6600),
    'particl': Color(0xFF05BCD4),
    'litecoin': Color(0xFF345D9D),
    'bitcoin_cash': Color(0xFF8DC351),
    'firo': Color(0xFFB50126),
    'pivx': Color(0xFF3C1F49),
    'dash': Color(0xFF1C75BC),
    'ethereum': Color(0xFF627EEA),
    'dogecoin': Color(0xFFC2A633),
    'decred': Color(0xFF2970FF),
    'namecoin': Color(0xFF186C9D),
    'zano': Color(0xFF00BCD4),
    'wownero': Color(0xFF00B300),
    'usdt0_stable': Color(0xFF26A17B),
    'usdc_arc': Color(0xFF2775CA),
  };

  static String? _assetKey(String coin) {
    final key = coin
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[()]'), '')
        .replaceAll(RegExp(r'[\s\-]+'), '_');
    if (_assets.contains(key)) return key;
    return _aliases[key];
  }

  @override
  Widget build(BuildContext context) {
    final key = _assetKey(coinName);
    if (key != null) {
      return Image.asset(
        'assets/coins/$key.png',
        width: size,
        height: size,
        errorBuilder: (_, _, _) => _fallback(key),
      );
    }
    return _fallback(null);
  }

  Widget _fallback(String? key) {
    final trimmed = coinName.trim();
    final color = _colors[key ?? ''] ?? AppColors.card;
    final letter =
        trimmed.isEmpty ? '?' : trimmed.substring(0, 1).toUpperCase();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Text(
          letter,
          style: TextStyle(
            color: ThemeData.estimateBrightnessForColor(color) ==
                    Brightness.light
                ? Colors.black
                : Colors.white,
            fontSize: size * 0.45,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
