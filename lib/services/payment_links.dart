import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Payment URIs (`monero:…`, `bitcoin:…`) opened from other apps.
class PaymentLinks {
  static const _channel = MethodChannel('blue.bikeshed/links');

  static final incoming = ValueNotifier<String?>(null);

  static Future<void> listen() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'link') incoming.value = call.arguments as String?;
    });
    incoming.value = await _channel.invokeMethod<String>('launchLink');
  }
}
