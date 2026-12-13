import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/api_config.dart';

/// Public, deployment-independent settings. Only the notice survives a cold
/// start offline. Booking authorization is always enforced by the server.
class BookingControls extends ChangeNotifier with WidgetsBindingObserver {
  BookingControls({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _key = 'booking_notice_v1:$apiOrigin';
  Timer? _timer;
  bool _loading = false;
  bool _disposed = false;
  int? _version;
  Map<String, dynamic> _settings = const {};
  String _notice = '';

  String get notice => _notice;
  String get pauseMessage =>
      _settings['pauseMessage'] ?? 'Dịch vụ đang tạm dừng.';
  bool _open(String key) =>
      _settings['customer'] != false && _settings[key] != false;
  bool rideOpen(int type) => _open(switch (type) {
    2 => 'private5',
    3 => 'private7',
    _ => 'shared',
  });
  bool get anyRideOpen => rideOpen(1) || rideOpen(2) || rideOpen(3);
  bool carrierOpen(String category) =>
      _open(category == 'COACH' ? 'coach' : 'limousine');

  Future<void> start() async {
    WidgetsBinding.instance.addObserver(this);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      if (_version == null) _notice = prefs.getString(_key) ?? '';
      if (_notice.isNotEmpty) notifyListeners();
    } catch (_) {
      // Storage may be unavailable. Still refresh from the server.
    }
    if (_disposed) return;
    _schedule();
    await refresh();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _timer?.cancel();
    if (state == AppLifecycleState.resumed) {
      _schedule();
      unawaited(refresh());
    }
  }

  Future<void> refresh() async {
    if (_loading || _disposed) return;
    _loading = true;
    try {
      final response = await _client
          .get(Uri.parse('$apiOrigin/api/v2/booking-controls'))
          .timeout(const Duration(seconds: 8));
      if (_disposed || response.statusCode != 200) return;
      final json =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final version = json['version'] as int;
      if (version == _version) return;
      final next = json['settings'] as Map<String, dynamic>;
      final text = next['noticeEnabled'] as bool
          ? next['notice'] as String
          : '';
      if (next['pauseMessage'] is! String ||
          (next['noticeEnabled'] && text.trim().isEmpty)) {
        return;
      }
      _settings = next;
      _notice = text;
      notifyListeners();
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      final stored = text.isEmpty
          ? await prefs.remove(_key)
          : await prefs.setString(_key, text);
      if (stored) _version = version;
    } catch (_) {
      // A failed request must not clear an announcement.
    } finally {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _client.close();
    super.dispose();
  }
}
