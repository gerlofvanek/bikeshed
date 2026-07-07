import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:built_in_tor/built_in_tor.dart';

/// package:http and dart:io ignore Android's proxy setting.
class SocksProxy {
  const SocksProxy(this.host, this.port);

  final String host;
  final int port;

  static const builtInTor = _BuiltInTor();

  static SocksProxy? parse(String text) {
    if (text == builtInTor.toString()) return builtInTor;
    final uri = Uri.tryParse('socks://${text.trim()}');
    if (uri == null ||
        uri.host.isEmpty ||
        !uri.hasPort ||
        uri.port == 0 ||
        uri.port > 0xffff ||
        uri.userInfo.isNotEmpty ||
        uri.path.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    return SocksProxy(uri.host, uri.port);
  }

  @override
  String toString() => host.contains(':') ? '[$host]:$port' : '$host:$port';

  /// Never falls back to a direct connection.
  HttpClient httpClient() => HttpClient()
    ..findProxy = ((_) => 'DIRECT')
    ..connectionFactory = (target, _, _) => _connect(target);

  Future<ConnectionTask<Socket>> _startConnect() =>
      Socket.startConnect(host, port);

  Future<ConnectionTask<Socket>> _connect(Uri target) async {
    final task = await _startConnect();
    Socket? opened;
    return ConnectionTask.fromSocket(
      task.socket.then((socket) => _tunnel(opened = socket, target)),
      () {
        task.cancel();
        opened?.destroy();
      },
    );
  }

  /// The target goes as a name (ATYP 3), so local DNS never sees it.
  static Future<Socket> _tunnel(Socket socket, Uri target) async {
    final replies = _Replies(socket);
    try {
      final name = utf8.encode(target.host);
      if (name.length > 255) {
        throw const SocketException('The node\'s host name is too long.');
      }
      socket.add(const [5, 1, 0]);
      final method = await replies.take(2);
      if (method[0] != 5 || method[1] != 0) {
        throw const SocketException(
            'The proxy asks for a login, which is not supported.');
      }
      final port = target.port;
      socket.add([5, 1, 0, 3, name.length, ...name, port >> 8, port & 0xff]);
      final head = await replies.take(4);
      if (head[0] != 5) {
        throw const SocketException('The proxy is not SOCKS5.');
      }
      if (head[1] != 0) {
        throw SocketException(_onionReplies[head[1]] ??
            'The proxy could not reach ${target.host} (SOCKS reply ${head[1]}).');
      }
      final boundLength = switch (head[3]) {
        1 => 4,
        4 => 16,
        3 => (await replies.take(1))[0],
        _ => throw const SocketException('The proxy sent a malformed reply.'),
      };
      await replies.take(boundLength + 2);
      replies.finish();
    } catch (_) {
      socket.destroy();
      rethrow;
    }
    if (target.isScheme('https')) {
      return SecureSocket.secure(socket, host: target.host);
    }
    return _TunnelledSocket(socket, replies.subscription);
  }
}

class _BuiltInTor extends SocksProxy {
  const _BuiltInTor() : super('', 0);

  @override
  String toString() => 'Built-in Tor';

  @override
  Future<ConnectionTask<Socket>> _startConnect() async =>
      Socket.startConnect(await BuiltInTor.socks(), 0);
}

const _onionReplies = {
  0xF0: 'Tor could not find the onion address. Check that the node is up.',
  0xF1: 'Tor received an onion descriptor it could not read.',
  0xF2: 'Tor could not reach the onion service\'s introduction points.',
  0xF3: 'Tor could not complete the rendezvous with the onion service.',
  0xF4: 'The onion address needs a client key. On the node\'s Tor page, '
      'add a client and scan its code.',
  0xF5: 'The onion address did not accept this client key. It may have been '
      'removed on the node\'s Tor page.',
  0xF6: 'That is not a valid onion address.',
  0xF7: 'The onion service did not answer in time.',
};

class _Replies {
  _Replies(Socket socket) {
    subscription = socket.listen(
      _onData,
      onError: _fail,
      onDone: () =>
          _fail(const SocketException('The proxy closed the connection.')),
    );
  }

  late final StreamSubscription<Uint8List> subscription;
  final _pending = <int>[];
  Completer<List<int>>? _waiting;
  int _wanted = 0;
  Object? _error;

  Future<List<int>> take(int count) {
    final waiting = Completer<List<int>>();
    _waiting = waiting;
    _wanted = count;
    _serve();
    return waiting.future;
  }

  void finish() {
    subscription.pause();
    if (_pending.isNotEmpty) {
      throw const SocketException('The proxy sent more than its reply.');
    }
  }

  void _onData(Uint8List data) {
    _pending.addAll(data);
    _serve();
  }

  void _fail(Object error) {
    _error ??= error;
    _serve();
  }

  void _serve() {
    final waiting = _waiting;
    if (waiting == null) return;
    if (_pending.length >= _wanted) {
      _waiting = null;
      waiting.complete(_pending.sublist(0, _wanted));
      _pending.removeRange(0, _wanted);
    } else if (_error != null) {
      _waiting = null;
      waiting.completeError(_error!);
    }
  }
}

/// A Socket can be listened to once and the handshake already has.
/// SecureSocket.secure cannot take this wrapper, so https secures the original.
class _TunnelledSocket extends StreamView<Uint8List> implements Socket {
  _TunnelledSocket(this._socket, StreamSubscription<Uint8List> subscription)
      : super(_resume(subscription));

  final Socket _socket;

  static Stream<Uint8List> _resume(StreamSubscription<Uint8List> subscription) {
    late final StreamController<Uint8List> out;
    out = StreamController<Uint8List>(
      sync: true,
      onListen: () => subscription
        ..onData(out.add)
        ..onError(out.addError)
        ..onDone(out.close)
        ..resume(),
      onPause: subscription.pause,
      onResume: subscription.resume,
      onCancel: subscription.cancel,
    );
    return out.stream;
  }

  @override
  Encoding get encoding => _socket.encoding;

  @override
  set encoding(Encoding encoding) => _socket.encoding = encoding;

  @override
  void add(List<int> data) => _socket.add(data);

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _socket.addError(error, stackTrace);

  @override
  Future<dynamic> addStream(Stream<List<int>> stream) =>
      _socket.addStream(stream);

  @override
  Future<dynamic> close() => _socket.close();

  @override
  Future<dynamic> get done => _socket.done;

  @override
  Future<dynamic> flush() => _socket.flush();

  @override
  void write(Object? object) => _socket.write(object);

  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) =>
      _socket.writeAll(objects, separator);

  @override
  void writeCharCode(int charCode) => _socket.writeCharCode(charCode);

  @override
  void writeln([Object? object = '']) => _socket.writeln(object);

  @override
  void destroy() => _socket.destroy();

  @override
  bool setOption(SocketOption option, bool enabled) =>
      _socket.setOption(option, enabled);

  @override
  Uint8List getRawOption(RawSocketOption option) =>
      _socket.getRawOption(option);

  @override
  void setRawOption(RawSocketOption option) => _socket.setRawOption(option);

  @override
  int get port => _socket.port;

  @override
  int get remotePort => _socket.remotePort;

  @override
  InternetAddress get address => _socket.address;

  @override
  InternetAddress get remoteAddress => _socket.remoteAddress;
}
