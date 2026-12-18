import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../config/api_config.dart';

/// Optional fraud signal, independent of user sessions. Never a credential.
abstract final class SecurityInstallation {
  static const _header = 'X-Installation-Id';
  static const _key = 'security_installation_v1:$apiOrigin';
  static final _v4 = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );
  static Future<String?>? _pending;

  static bool _eligible(http.BaseRequest request) {
    if (!const {'POST', 'PUT', 'PATCH', 'DELETE'}.contains(request.method) ||
        request.url.origin != Uri.parse(apiOrigin).origin) {
      return false;
    }
    final path = request.url.path.toLowerCase();
    return const {
          '/api/identity/challenges',
          '/api/accountcustomerapi/customer/login',
          '/api/accountcustomerapi/customer-register',
          '/api/accountcustomerapi/profile/email/verification',
          '/api/accountcustomerapi/forgot-password',
          '/api/accountcustomerapi/reset-password',
          '/api/tetapi/create',
          '/api/tetapi/apply-voucher',
          '/api/carrier/bookings',
          '/api/carrier/voucher-quote',
        }.contains(path) ||
        path.startsWith('/api/carrier/bookings/') ||
        path.startsWith('/api/rideapi/') ||
        path.startsWith('/api/v2/ride/');
  }

  static Future<void> attach(http.BaseRequest request) async {
    request.headers.remove(_header);
    if (!_eligible(request)) return;
    try {
      final pending = _pending ??= _load().whenComplete(() => _pending = null);
      final id = await pending.timeout(const Duration(seconds: 1));
      if (id == null) return;
      // A redirect must not forward a stable identifier to a different origin.
      request.followRedirects = false;
      request.headers[_header] = id;
    } catch (_) {
      // Missing storage or platform plugin must not prevent a normal request.
    }
  }

  static Future<String?> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.get(_key);
    if (stored is String && _v4.hasMatch(stored)) return stored;
    final id = const Uuid().v4();
    return await prefs.setString(_key, id) ? id : null;
  }
}
