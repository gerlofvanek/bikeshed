import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'socks_proxy.dart';

/// Shared with the watcher's isolate, which can't reach [AppState].
class NodeCredentials {
  static const passwordKey = 'server_password';
  static const urlKey = 'server_url';
  static const proxyKey = 'socks_proxy';

  /// Without it the watcher can't tell "no password needed" from "never saved".
  static const requiresAuthKey = 'node_requires_auth';

  static const _secureStore = FlutterSecureStorage();

  static Future<
          ({String? url, SocksProxy? proxy, String? password, bool requiresAuth})>
      load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    String? password;
    try {
      password = await _secureStore.read(key: passwordKey);
    } catch (_) {
    }
    return (
      url: prefs.getString(urlKey),
      proxy: SocksProxy.parse(prefs.getString(proxyKey) ?? ''),
      password: password,
      requiresAuth: prefs.getBool(requiresAuthKey) ?? true,
    );
  }
}
