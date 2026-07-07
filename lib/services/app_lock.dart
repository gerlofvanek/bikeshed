import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show Offset, Size;

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Setup and unlock draw the same wrapping tile over the same area; a spot
/// recorded on one only verifies on the other if that holds.
abstract final class LockGrid {
  static const spacing = 78.0;

  /// Fraction of a cell. Above 0.5 two numbers can overlap.
  static const jitter = 0.5;

  static const digits = 9;

  static const tolerance = 8.0;

  /// A random starting digit moves which digits get a spare copy; a spare
  /// copy is an extra chance of a lucky hit, so it must not always be 1.
  static List<int> scatter(int seed, int count) {
    final random = Random(seed);
    final from = random.nextInt(digits);
    return List<int>.generate(count, (i) => (i + from) % digits + 1)
      ..shuffle(random);
  }

  static int newSeed() => Random.secure().nextInt(1 << 32);

  /// Always in [0, 1): Dart's % keeps the sign of the divisor.
  static double frac(double v) => v % 1.0;

  /// Signed distance across the tile seam.
  static double wrapped(double delta) {
    final d = frac(delta);
    return d > 0.5 ? d - 1 : d;
  }
}

/// Rows follow from the columns and the area's shape, so spacing stays even
/// on any aspect ratio. Numbers are jittered off their cells per seed: no
/// two unlocks match, and no bald patch is left to serve as a landmark.
class LockLayout {
  factory LockLayout(Size area, int seed) {
    final cols = max(2, (area.width / LockGrid.spacing).round());
    final rows = max(2, (cols * area.height / area.width).round());
    final random = Random(seed);
    final positions = List<Offset>.generate(cols * rows, (i) {
      final dx = (random.nextDouble() - 0.5) * LockGrid.jitter;
      final dy = (random.nextDouble() - 0.5) * LockGrid.jitter;
      return Offset(
        (i % cols + 0.5 + dx) / cols,
        (i ~/ cols + 0.5 + dy) / rows,
      );
    });
    return LockLayout._(area, cols, rows, positions);
  }

  LockLayout._(this.area, this.cols, this.rows, this._positions);

  final Size area;
  final int cols;
  final int rows;
  final List<Offset> _positions;

  int get count => _positions.length;

  Offset positionOf(int index) => _positions[index];

  /// Nearest, not the cell under [point]: after the jitter they can differ.
  int nearestTo(Offset point, Offset pan) {
    var nearest = 0;
    var best = double.infinity;
    for (var i = 0; i < _positions.length; i++) {
      final dx =
          LockGrid.wrapped(_positions[i].dx + pan.dx - point.dx) * area.width;
      final dy =
          LockGrid.wrapped(_positions[i].dy + pan.dy - point.dy) * area.height;
      final distance = dx * dx + dy * dy;
      if (distance >= best) continue;
      best = distance;
      nearest = i;
    }
    return nearest;
  }
}

class LockAttempt {
  const LockAttempt({required this.seed, required this.pan});

  final int seed;
  final Offset pan;
}

enum LockMethod { picture, pin }

sealed class AppLockConfig {
  const AppLockConfig();

  LockMethod get method;

  Map<String, dynamic> toJson();

  static AppLockConfig? fromJson(Map<String, dynamic> json) {
    // Configs from before the PIN option have no method.
    return json['method'] == 'pin'
        ? PinLockConfig.fromJson(json)
        : PictureLockConfig.fromJson(json);
  }
}

/// Not hashed: no KDF a phone can run slows a search of six digits enough to
/// matter. The keystore and the backoff on wrong tries are the protection.
class PinLockConfig extends AppLockConfig {
  const PinLockConfig(this.pin);

  static const length = 6;

  final String pin;

  @override
  LockMethod get method => LockMethod.pin;

  bool matches(String entered) => entered == pin;

  @override
  Map<String, dynamic> toJson() => {'method': 'pin', 'pin': pin};

  /// Any stored length is accepted, or a lock could be left unopenable.
  static PinLockConfig? fromJson(Map<String, dynamic> json) {
    final pin = json['pin'];
    if (pin is! String || pin.isEmpty) return null;
    return PinLockConfig(pin);
  }
}

class PictureLockConfig extends AppLockConfig {
  const PictureLockConfig({
    required this.digit,
    required this.target,
    required this.patternSeed,
    this.imagePath,
  });

  final int digit;
  final Offset target;

  final int patternSeed;
  final String? imagePath;

  bool matches(LockAttempt attempt, Size area) {
    final layout = LockLayout(area, attempt.seed);
    final scatter = LockGrid.scatter(attempt.seed, layout.count);
    for (var i = 0; i < scatter.length; i++) {
      if (scatter[i] != digit) continue;
      final centre = layout.positionOf(i);
      final dx = LockGrid.wrapped(centre.dx + attempt.pan.dx - target.dx);
      final dy = LockGrid.wrapped(centre.dy + attempt.pan.dy - target.dy);
      final offBy = Offset(dx * area.width, dy * area.height);
      if (offBy.distance <= LockGrid.tolerance) return true;
    }
    return false;
  }

  @override
  LockMethod get method => LockMethod.picture;

  @override
  Map<String, dynamic> toJson() => {
        'method': 'picture',
        'digit': digit,
        'x': target.dx,
        'y': target.dy,
        'seed': patternSeed,
        if (imagePath != null) 'image': imagePath,
      };

  static PictureLockConfig? fromJson(Map<String, dynamic> json) {
    final digit = json['digit'];
    final x = json['x'];
    final y = json['y'];
    if (digit is! int || x is! num || y is! num) return null;
    if (digit < 1 || digit > LockGrid.digits) return null;
    return PictureLockConfig(
      digit: digit,
      target: Offset(x.toDouble(), y.toDouble()),
      patternSeed: (json['seed'] as num?)?.toInt() ?? 0,
      imagePath: json['image'] as String?,
    );
  }
}

class AppLock extends ChangeNotifier {
  static const _enabledKey = 'app_lock_enabled';
  static const _graceKey = 'app_lock_grace_seconds';
  static const _failuresKey = 'app_lock_failures';
  static const _legacyLockoutKey = 'app_lock_lockout_until';
  static const _lockoutLeftKey = 'app_lock_lockout_left_ms';

  /// Keystore, not shared_preferences, which is plain text.
  static const _secretKey = 'app_lock_secret';
  static const _secureStore = FlutterSecureStorage();

  /// The picture lock answers on release, so an interrupted drag is a wrong
  /// try; the backoff after these is what limits guessing.
  static const _freeTries = 10;

  static const graceOptions = [0, 15, 60, 300];
  static const defaultGrace = 15;

  bool _loading = true;
  bool get loading => _loading;

  bool _enabled = false;
  bool get enabled => _enabled;

  AppLockConfig? _config;
  AppLockConfig? get config => _config;

  bool _locked = false;
  bool get locked => _locked;

  int _graceSeconds = defaultGrace;
  int get graceSeconds => _graceSeconds;

  int _failures = 0;

  /// A length on a monotonic clock: a wall-clock deadline ends early when the
  /// phone's clock is wound forward.
  Duration _lockout = Duration.zero;
  final _lockoutClock = Stopwatch();
  Timer? _lockoutTimer;

  Duration get _lockoutLeft {
    final left = _lockout - _lockoutClock.elapsed;
    return left.isNegative ? Duration.zero : left;
  }

  bool get isLockedOut => _lockoutLeft > Duration.zero;
  DateTime? get lockedOutUntil =>
      isLockedOut ? DateTime.now().add(_lockoutLeft) : null;

  Stopwatch? _away;
  DateTime? _leftAt;
  int _suspended = 0;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_enabledKey) ?? false;
      _graceSeconds = prefs.getInt(_graceKey) ?? defaultGrace;
      _failures = prefs.getInt(_failuresKey) ?? 0;
      if (!isLockedOut) await _restoreLockout(prefs);
      if (_enabled) {
        // A failed keystore read leaves the app locked.
        _config = await _readConfig();
        _locked = true;
      }
    } catch (_) {
      // Unreadable state never opens the app.
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// A restart resumes the wait from what was last saved, so killing the app
  /// never shortens it.
  Future<void> _restoreLockout(SharedPreferences prefs) async {
    if (prefs.containsKey(_legacyLockoutKey)) {
      // A wall-clock deadline can't be trusted: serve the full penalty.
      _startLockout(_penaltyFor(_failures));
      await prefs.remove(_legacyLockoutKey);
      await _persistLockout();
      return;
    }
    final left = prefs.getInt(_lockoutLeftKey) ?? 0;
    _startLockout(Duration(milliseconds: max(0, left)));
  }

  void _startLockout(Duration length) {
    _lockoutTimer?.cancel();
    _lockout = length;
    _lockoutClock
      ..reset()
      ..start();
    _lockoutTimer = length > Duration.zero ? Timer(length, _endLockout) : null;
  }

  void _endLockout() {
    _startLockout(Duration.zero);
    unawaited(_persistLockout());
    notifyListeners();
  }

  Future<void> _persistLockout() async {
    final prefs = await SharedPreferences.getInstance();
    final left = _lockoutLeft;
    if (left > Duration.zero) {
      await prefs.setInt(_lockoutLeftKey, left.inMilliseconds);
    } else {
      await prefs.remove(_lockoutLeftKey);
    }
  }

  Future<AppLockConfig?> _readConfig() async {
    try {
      final raw = await _secureStore.read(key: _secretKey);
      if (raw == null) return null;
      return AppLockConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// False when the keystore refused it; the lock then stays off.
  Future<bool> save(AppLockConfig config) async {
    final previousImage = _imageOf(_config);
    try {
      await _secureStore.write(
          key: _secretKey, value: jsonEncode(config.toJson()));
    } catch (_) {
      return false;
    }
    _config = config;
    _enabled = true;
    _locked = false;
    _failures = 0;
    _startLockout(Duration.zero);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, true);
    await prefs.setInt(_failuresKey, 0);
    await prefs.remove(_lockoutLeftKey);
    if (previousImage != null && previousImage != _imageOf(config)) {
      await deleteImage(previousImage);
    }
    notifyListeners();
    return true;
  }

  Future<void> disable() async {
    final image = _imageOf(_config);
    _enabled = false;
    _locked = false;
    _config = null;
    _failures = 0;
    _startLockout(Duration.zero);
    try {
      await _secureStore.delete(key: _secretKey);
    } catch (_) {}
    if (image != null) await deleteImage(image);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, false);
    await prefs.remove(_failuresKey);
    await prefs.remove(_lockoutLeftKey);
    notifyListeners();
  }

  static String? _imageOf(AppLockConfig? config) =>
      config is PictureLockConfig ? config.imagePath : null;

  static Future<void> deleteImage(String path) async {
    try {
      final file = File(path);
      if (file.existsSync()) await file.delete();
    } catch (_) {}
  }

  Future<void> setGraceSeconds(int seconds) async {
    _graceSeconds = seconds;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_graceKey, seconds);
  }

  void lockNow() {
    if (!_enabled || _locked) return;
    _locked = true;
    notifyListeners();
  }

  Future<bool> verify(LockAttempt attempt, Size area) async {
    final config = _config;
    if (config is! PictureLockConfig) return false;
    return _settle(config.matches(attempt, area));
  }

  Future<bool> verifyPin(String entered) async {
    final config = _config;
    if (config is! PinLockConfig) return false;
    return _settle(config.matches(entered));
  }

  Future<bool> _settle(bool ok) async {
    if (isLockedOut) return false;
    if (ok) {
      _locked = false;
      _failures = 0;
      _startLockout(Duration.zero);
    } else {
      _failures++;
      _startLockout(_penaltyFor(_failures));
    }
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_failuresKey, _failures);
    await _persistLockout();
    return ok;
  }

  Duration _penaltyFor(int failures) {
    if (failures < _freeTries) return Duration.zero;
    return Duration(seconds: 30 * (1 << min(failures - _freeTries, 5)));
  }

  /// For trips out the app starts itself, like the photo picker.
  void suspendAutoLock() => _suspended++;

  void resumeAutoLock() {
    if (_suspended > 0) _suspended--;
    _away = null;
    _leftAt = null;
  }

  void noteBackgrounded() {
    // Saved so a process killed in the background resumes the wait from here.
    if (isLockedOut) unawaited(_persistLockout());
    if (_suspended > 0) return;
    _away = Stopwatch()..start();
    _leftAt = DateTime.now();
  }

  /// The monotonic clock stops while the device sleeps, so the wall clock is
  /// checked too; one that went backwards counts as the grace having run out.
  void noteResumed() {
    final away = _away;
    final leftAt = _leftAt;
    _away = null;
    _leftAt = null;
    if (!_enabled || _locked || away == null || leftAt == null) return;
    if (_suspended > 0) return;
    final grace = Duration(seconds: _graceSeconds);
    final wall = DateTime.now().difference(leftAt);
    if (away.elapsed >= grace || wall.isNegative || wall >= grace) lockNow();
  }
}
