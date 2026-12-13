import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/api_config.dart';
import 'customer_session.dart';

/// Owned by the authenticated home. Never renews credentials or reads FCM.
class ClientUsage extends ChangeNotifier with WidgetsBindingObserver {
  ClientUsage({
    Future<String?> Function()? readAccess,
    DateTime Function()? clock,
    http.Client? client,
    Stream<void>? renewals,
  }) : _access =
           readAccess ??
           (() async => (await SharedPreferences.getInstance()).getString(
             'accessToken',
           )),
       _clock = clock ?? DateTime.now,
       _renewals = renewals ?? CustomerSession.renewed,
       _client = client ?? http.Client();

  static const _channel = MethodChannel('beluga/client_usage');
  static const _interval = Duration(minutes: 20);
  final Future<String?> Function() _access;
  final DateTime Function() _clock;
  final http.Client _client;
  final Stream<void> _renewals;
  StreamSubscription<void>? _subscription;
  bool _pendingRenewal = false;
  bool _unauthorized = false;
  Timer? _timer;
  String? _key;
  bool? _choice;
  bool _busy = false;
  bool _active = true;
  bool _disposed = false;
  DateTime? _lastAttempt;
  String? _lastBody;

  bool get needsChoice => _key != null && _choice == null;
  bool get enabled => _choice == true;
  bool get ready => _key != null;

  // Local preference only. The API independently authenticates the bearer.
  static String? _preferenceKey(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    final claims = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    if (claims is! Map || claims['xgdd_owner'].toString() != '1') return null;
    final id = int.tryParse(
      claims['http://schemas.xmlsoap.org/ws/2005/05/identity/claims/nameidentifier']
          .toString(),
    );
    if (id == null || id <= 0) return null;
    return 'client_usage_v1:$apiOrigin:BelugaCar:$id';
  }

  // Allow the first observation of a new Vietnamese day. Only the server
  // determines the stored date and timestamps.
  int _vietnamDay(DateTime instant) =>
      instant.toUtc().add(const Duration(hours: 7)).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;

  void start() {
    WidgetsBinding.instance.addObserver(this);
    _subscription = _renewals.listen((_) {
      if (!enabled || !_active || _disposed) return;
      if (_busy) {
        _pendingRenewal = true;
      } else {
        unawaited(sync(renewed: true));
      }
    });
    didChangeAppLifecycleState(
      WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    _timer?.cancel();
    if (!_active || _disposed) return;
    unawaited(sync());
    _timer = Timer.periodic(_interval, (_) => unawaited(sync()));
  }

  Future<bool> choose(bool allow) async {
    final key = _key;
    if (key == null || _disposed) return false;
    // Disable immediately, even if the local preference write fails.
    _choice = false;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setBool(key, allow) || _disposed || key != _key) {
        return false;
      }
      _choice = allow;
      notifyListeners();
      if (allow) unawaited(sync());
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> forget() async {
    final key = _key;
    _key = null;
    _choice = false;
    _active = false;
    _timer?.cancel();
    if (key == null) return;
    try {
      await (await SharedPreferences.getInstance()).remove(key);
    } catch (_) {
      // Account deletion must not depend on local preferences.
    }
  }

  Future<void> sync({bool renewed = false}) async {
    if (_busy || _disposed || !_active || _choice == false) return;
    _busy = true;
    try {
      final token = await _access();
      if (token == null || _disposed || !_active) return;
      final key = _preferenceKey(token);
      if (key == null || (_key != null && key != _key)) return;
      if (_key == null) {
        final prefs = await SharedPreferences.getInstance();
        if (_disposed || !_active) return;
        _key = key;
        _choice = prefs.getBool(key);
        notifyListeners();
      }
      if (!enabled) return;
      final values = await _channel
          .invokeMapMethod<String, dynamic>('read')
          .timeout(const Duration(seconds: 2));
      if (values == null || _disposed || !_active || !enabled || key != _key) {
        return;
      }
      final body = jsonEncode({
        'appName': 'BelugaCar',
        'platform': 'app',
        for (final field in const [
          'os',
          'osVersion',
          'deviceType',
          'manufacturer',
          'deviceModel',
          'appVersion',
        ])
          if (values[field] case final String value
              when value.trim().isNotEmpty)
            field: value.trim(),
      });
      final now = _clock();
      if (_lastBody == body &&
          _lastAttempt != null &&
          _vietnamDay(_lastAttempt!) == _vietnamDay(now) &&
          !(_unauthorized && renewed) &&
          now.difference(_lastAttempt!) <
              (_unauthorized ? const Duration(minutes: 1) : _interval)) {
        return;
      }
      _lastBody = body;
      _lastAttempt = now;
      _unauthorized = false;
      final result = await _client
          .post(
            Uri.parse('$apiOrigin/api/v2/client-usage'),
            headers: {
              'Content-Type': 'application/json; charset=utf-8',
              'Authorization': 'Bearer $token',
            },
            body: body,
          )
          .timeout(const Duration(seconds: 6));
      _unauthorized = result.statusCode == 401;
    } catch (_) {
      // Optional analytics: offline, old backend or native plugin failure are harmless.
    } finally {
      _busy = false;
      if (_pendingRenewal) {
        _pendingRenewal = false;
        if (_unauthorized) unawaited(sync(renewed: true));
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_subscription?.cancel());
    _client.close();
    super.dispose();
  }
}
