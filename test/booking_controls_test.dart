import 'dart:convert';
import 'package:belucar_app/providers/booking_controls.dart';
import 'package:belucar_app/widgets/home_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const message = 'App sẽ bắt đầu hoạt động vào 01/01/2027';
  test(
    'persists the last notice while offline, edits it and clears it only on disable',
    () async {
      SharedPreferences.setMockInitialValues({});
      var version = 1;
      var offline = false;
      var enabled = true;
      var customer = true;
      var notice = message;
      BookingControls create() => BookingControls(
        client: MockClient((request) async {
          expect(request.url.path, '/api/v2/booking-controls');
          if (offline) return http.Response('', 503);
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'version': version,
                'settings': {
                  'noticeEnabled': enabled,
                  'notice': notice,
                  'pauseMessage': 'Tạm nghỉ',
                  'customer': customer,
                  'private5': false,
                  'coach': false,
                },
              }),
            ),
            200,
          );
        }),
      );
      var settings = create();
      await settings.start();
      expect(settings.notice, message);
      expect(settings.rideOpen(1), isTrue);
      expect(settings.rideOpen(2), isFalse);
      expect(settings.carrierOpen('COACH'), isFalse);
      expect(settings.carrierOpen('LIMOUSINE'), isTrue);
      settings.dispose();
      offline = true;
      settings = create();
      await settings.start();
      expect(settings.notice, message);
      offline = false;
      notice = 'Đã thay đổi';
      customer = false;
      version++;
      await settings.refresh();
      expect(settings.notice, notice);
      expect(settings.anyRideOpen, isFalse);
      expect(settings.carrierOpen('LIMOUSINE'), isFalse);
      version++;
      enabled = false;
      customer = true;
      await settings.refresh();
      expect(settings.notice, isEmpty);
      expect(settings.anyRideOpen, isTrue);
      settings.dispose();
      offline = true;
      settings = create();
      await settings.start();
      expect(settings.notice, isEmpty);
      settings.dispose();
    },
  );

  testWidgets(
    'notice stays on home after reading full text, no dismiss action',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(width: 320, child: HomeNotice(text: message)),
          ),
        ),
      );
      expect(find.text(message), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
      await tester.tap(find.text(message));
      await tester.pumpAndSettle();
      expect(find.text(message), findsNWidgets(2));
      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: HomeNotice(text: '')),
        ),
      );
      expect(find.byIcon(Icons.campaign_rounded), findsNothing);
    },
  );
}
