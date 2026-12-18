import 'package:belucar_app/config/api_config.dart';
import 'package:belucar_app/services/api_service.dart';
import 'package:belucar_app/services/customer_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const header = 'X-Installation-Id';
  const login = '/api/accountcustomerapi/customer/login';
  final requests = <http.Request>[];
  late CustomerHttpClient client;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    requests.clear();
    client = CustomerHttpClient(
      inner: MockClient((request) async {
        requests.add(request);
        return http.Response('{}', 200);
      }),
    );
    addTearDown(client.close);
  });

  test(
    'registration, OTP and login use the same installation header',
    () async {
      await http.runWithClient(
        () async {
          const phone = '0000000000';
          const email = 'test@example.invalid';
          await ApiService.sendRegistrationCode(phone: phone, email: email);
          await ApiService.customerRegister(
            fullName: 'Test',
            phone: phone,
            email: email,
            password: 'Test-only',
            challengeId: 'challenge',
            otp: '000000',
            avatarFilePath: '',
          );
          await ApiService.customerLogin(
            phone: phone,
            password: 'Test-only',
            deviceToken: '',
          );
        },
        () => MockClient((request) async {
          requests.add(request);
          return http.Response('{}', 200);
        }),
      );
      expect(requests, hasLength(3));
      expect(
        requests[1].headers['content-type'],
        startsWith('multipart/form-data'),
      );
      final id = requests.first.headers[header];
      expect(id, isNotNull);
      expect(requests.map((r) => r.headers[header]), everyElement(id));
    },
  );

  test(
    'concurrent writes share a random UUID across logout and reload',
    () async {
      await Future.wait([
        client.post(Uri.parse('$apiOrigin$login')),
        client.post(Uri.parse('$apiOrigin/api/identity/challenges')),
      ]);
      final id = requests.first.headers[header];
      expect(
        id,
        matches(
          r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
        ),
      );
      await CustomerSession.login('access', 'refresh');
      await CustomerSession.clear();
      await (await SharedPreferences.getInstance()).reload();
      await client.post(Uri.parse('$apiOrigin$login'));
      for (final path in [
        '/api/accountcustomerapi/customer-register',
        '/api/v2/ride/create',
        '/api/v2/ride/voucher-quote',
        '/api/carrier/bookings',
        '/api/tetapi/apply-voucher',
      ]) {
        await client.post(Uri.parse('$apiOrigin$path'));
      }
      expect(requests.map((r) => r.headers[header]), everyElement(id));
      expect(requests.map((r) => r.followRedirects), everyElement(isFalse));
      SharedPreferences.setMockInitialValues({});
      await client.post(Uri.parse('$apiOrigin$login'));
      expect(requests.last.headers[header], isNotNull);
      expect(requests.last.headers[header], isNot(id));
    },
  );

  test(
    'never shares the identifier with external origins or unrelated calls',
    () async {
      await client.get(Uri.parse('$apiOrigin$login'));
      await client.post(Uri.parse('$apiOrigin/api/track-asia/autocomplete'));
      for (final url in [
        Uri.parse('https://example.invalid$login'),
        Uri.parse('$apiOrigin$login').replace(port: 16485),
      ]) {
        await client.post(url, headers: {header: 'must-be-removed'});
      }
      expect(requests.map((r) => r.headers[header]), everyElement(isNull));
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    },
  );
}
