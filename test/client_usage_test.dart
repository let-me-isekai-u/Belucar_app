import 'dart:async';
import 'dart:convert';

import 'package:belucar_app/services/client_usage.dart';
import 'package:belucar_app/config/api_config.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:belucar_app/widgets/client_usage_consent.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('beluga/client_usage');
  late List<http.Request> requests;
  late Map<String, Object> fields;
  late ClientUsage usage;
  late StreamController<void> renewals;
  late DateTime now;
  String jwt(int account, [int stamp = 1]) {
    final data = {
      'xgdd_owner': '1',
      'http://schemas.xmlsoap.org/ws/2005/05/identity/claims/nameidentifier':
          '$account',
    };
    return 'test.${base64Url.encode(utf8.encode(jsonEncode(data)))}.$stamp';
  }

  String? token;
  int reads = 0;
  Completer<void>? pending;
  int status = 204;
  setUp(() {
    now = DateTime.utc(2026, 12, 14, 8);
    requests = [];
    reads = 0;
    token = jwt(12);
    SharedPreferences.setMockInitialValues({
      'client_usage_v1:$apiOrigin:BelugaCar:12': true,
    });
    pending = null;
    status = 204;
    fields = {
      'os': 'Android',
      'osVersion': '15',
      'manufacturer': 'Samsung',
      'deviceType': 'Mobile',
      'deviceModel': 'SM-S000',
      'appVersion': '1.2.5',
    };
    messenger.setMockMethodCallHandler(channel, (call) async {
      reads++;
      expect(call.method, 'read');
      return fields;
    });
    renewals = StreamController<void>.broadcast();
    usage = ClientUsage(
      renewals: renewals.stream,
      readAccess: () async => token,
      clock: () => now,
      client: MockClient((request) async {
        requests.add(request);
        await pending?.future;
        if (status == 0) throw http.ClientException('offline');
        return http.Response('', status);
      }),
    );
  });

  tearDown(() {
    usage.dispose();
    unawaited(renewals.close());
    messenger.setMockMethodCallHandler(channel, null);
  });

  test(
    'Android sync sends only the approved fields and existing JWT',
    () async {
      final expected = {...fields, 'appName': 'BelugaCar', 'platform': 'app'};
      fields.addAll({
        'customName': 'ignored',
        'accountId': 777,
        'serial': 'ignored',
        'deviceToken': 'ignored',
      });
      await usage.sync();
      final request = requests.single;
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v2/client-usage');
      expect(request.headers['Authorization'], 'Bearer $token');
      expect(jsonDecode(request.body), expected);
    },
  );

  test('iOS hardware model, throttle and immediate version change', () async {
    fields = {
      'os': 'iOS',
      'manufacturer': 'Apple',
      'deviceType': 'Tablet',
      'deviceModel': 'iPad14,3',
      'appVersion': '1.2.5',
    };
    await usage.sync();
    expect(jsonDecode(requests.single.body), {
      ...fields,
      'appName': 'BelugaCar',
      'platform': 'app',
    });
    now = now.add(const Duration(minutes: 12));
    await usage.sync();
    expect(requests.length, 1);
    fields['appVersion'] = '1.2.6';
    await usage.sync();
    expect(requests.length, 2);
    now = now.add(const Duration(minutes: 20));
    token = jwt(12, 2);
    await usage.sync();
    expect(requests.last.headers['Authorization'], 'Bearer $token');
    expect(requests.length, 3);
  });

  test('first foreground of a new Vietnamese day can be recorded', () async {
    now = DateTime.utc(2026, 12, 14, 16, 58);
    await usage.sync();
    now = now.add(const Duration(minutes: 4));
    await usage.sync();
    expect(requests.length, 2);
  });

  test('missing credentials or unavailable platform API is harmless', () async {
    token = null;
    await usage.sync();
    token = jwt(12);
    messenger.setMockMethodCallHandler(channel, null);
    await usage.sync();
    expect(requests, isEmpty);
  });

  test(
    'old backend, rejected token and network errors do not touch auth',
    () async {
      for (final code in [404, 401, 0, 503]) {
        status = code;
        await usage.sync();
        await usage.sync();
        now = now.add(const Duration(minutes: 21));
      }
      expect(requests.length, 4);
      expect(token, jwt(12));
    },
  );

  test(
    'requires opt-in per account before native reads, stops on withdrawal',
    () async {
      token = jwt(18);
      await usage.sync();
      expect(usage.needsChoice, isTrue);
      expect(reads, 0);
      expect(requests, isEmpty);
      await usage.choose(false);
      expect(usage.needsChoice, isFalse);
      await usage.sync();
      expect(reads, 0);
      await usage.choose(true);
      await Future<void>.delayed(Duration.zero);
      expect(requests.length, 1);
      await usage.choose(false);
      now = now.add(const Duration(hours: 1));
      await usage.sync();
      expect(reads, 1);
      expect(requests.length, 1);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('client_usage_v1:$apiOrigin:BelugaCar:18'), false);
      await usage.forget();
      expect(
        prefs.containsKey('client_usage_v1:$apiOrigin:BelugaCar:18'),
        false,
      );
    },
  );

  test('parallel triggers only post once', () async {
    pending = Completer<void>();
    final attempts = List.generate(10, (_) => usage.sync());
    pending!.complete();
    await Future.wait(attempts);
    expect(requests.length, 1);
  });

  test('restored home syncs on foreground, suspending in background', () async {
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
    usage.start();
    await Future<void>.delayed(Duration.zero);
    expect(requests.length, 1);
    usage.didChangeAppLifecycleState(AppLifecycleState.paused);
    now = now.add(const Duration(minutes: 30));
    await usage.sync();
    expect(requests.length, 1);
    usage.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
    expect(requests.length, 2);
  });

  test(
    'a normal refresh after 401 recovers immediately, later rotations are throttled',
    () async {
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      status = 401;
      usage.start();
      await Future<void>.delayed(Duration.zero);
      expect(requests.length, 1);
      status = 204;
      token = jwt(12, 2);
      renewals.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(requests.length, 2);
      token = jwt(12, 3);
      renewals.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(requests.length, 2);
    },
  );

  testWidgets(
    'can decline without interrupting home or reading device details',
    (tester) async {
      token = jwt(21);
      await tester.runAsync(() => usage.sync());
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: usage,
          child: const MaterialApp(home: Scaffold(body: ClientUsagePrompt())),
        ),
      );
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      expect(find.text('Đồng ý'), findsOneWidget);
      await tester.tap(find.text('Từ chối'));
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsNothing);
      expect(reads, 0);
      expect(requests, isEmpty);
    },
  );
}
