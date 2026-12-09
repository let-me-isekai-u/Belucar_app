import 'dart:convert';

import 'package:belucar_app/screens/profile_screen.dart';
import 'package:belucar_app/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/customer_http_fixture.dart';

void main() {
  testWidgets(
    'Profile keeps the referral row visible and copies the code when available',
    (tester) async {
      SharedPreferences.setMockInitialValues({'accessToken': 'fixture-token'});
      await tester.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fields = <String, Object?>{
        'fullName': 'Khách thử',
        'email': 'customer@example.invalid',
        'phone': '0900000000',
      };
      final client = MockClient((request) async {
        expect(request.url.path, '/api/accountcustomerapi/profile');
        expect(request.headers['authorization'], 'Bearer fixture-token');
        return http.Response(
          jsonEncode(fields),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final copied = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await withCustomerHttp(() async {
        await tester.pumpWidget(
          MaterialApp(theme: Brand.theme(), home: const ProfileScreen()),
        );
        await tester.pumpAndSettle();

        final copyButton = find.widgetWithIcon(IconButton, Icons.copy_rounded);
        final placeholder = find.text('Chưa có mã giới thiệu');
        final refresh = tester
            .widget<RefreshIndicator>(find.byType(RefreshIndicator))
            .onRefresh;
        expect(find.text('Mã giới thiệu'), findsOneWidget);
        expect(placeholder, findsOneWidget);
        expect(tester.widget<IconButton>(copyButton).onPressed, isNull);

        for (final emptyCode in [null, '', '  ']) {
          fields['referralCode'] = emptyCode;
          await refresh();
          await tester.pumpAndSettle();
          expect(placeholder, findsOneWidget);
          expect(tester.widget<IconButton>(copyButton).onPressed, isNull);
        }

        fields['referralCode'] = ' BELU1234 ';
        await refresh();
        await tester.pumpAndSettle();
        final code = find.text('BELU1234');
        expect(placeholder, findsNothing);
        expect(code, findsOneWidget);
        expect(find.byTooltip('Sao chép mã giới thiệu'), findsOneWidget);
        expect(
          tester.getRect(copyButton).left,
          greaterThanOrEqualTo(tester.getRect(code).right),
        );

        await tester.ensureVisible(copyButton);
        await tester.tap(copyButton);
        await tester.pumpAndSettle();

        expect(copied, ['BELU1234']);
        expect(find.text('Đã sao chép mã giới thiệu'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, client);
    },
  );
}
