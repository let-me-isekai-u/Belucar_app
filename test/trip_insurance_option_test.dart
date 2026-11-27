import 'dart:convert';

import 'package:belucar_app/features/carrier/carrier_screens.dart';
import 'package:belucar_app/models/booking_model.dart';
import 'package:belucar_app/screens/booking/booking2_screen.dart';
import 'package:belucar_app/ui/ui.dart';
import 'package:belucar_app/widgets/trip_insurance_option.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/customer_http_fixture.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('trip insurance is hidden by the owner flag', () {
    expect(kShowTripInsurance, isFalse);
  });

  testWidgets('trip insurance module still toggles when rendered directly', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: Brand.theme(),
        home: const Scaffold(body: TripInsuranceOption()),
      ),
    );
    final checkbox = find.widgetWithText(CheckboxListTile, _label);
    expect(tester.widget<CheckboxListTile>(checkbox).value, isFalse);
    await tester.tap(find.text(_label));
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(checkbox).value, isTrue);
    await tester.tap(find.text(_label));
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(checkbox).value, isFalse);
  });

  testWidgets('xe ghép checkout does not show trip insurance', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: Brand.theme(),
        home: ChangeNotifierProvider(
          create: (_) => BookingModel(),
          child: Booking2Screen(onRideBooked: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _expectInsuranceHidden(
      tester,
      find.byType(SingleChildScrollView),
      find.text('Phương thức thanh toán'),
    );
  });

  for (final entry in categoryLabel.entries) {
    testWidgets('${entry.value} checkout does not show trip insurance', (
      tester,
    ) async {
      final requests = <String>[];
      final client = MockClient((request) async {
        requests.add(request.url.path);
        final data = switch (request.url.path) {
          '/api/carrier/runs/1' => {
            'carrierName': 'Nhà xe mẫu',
            'vehicleCategory': entry.key,
            'routeName': 'Tuyến mẫu',
            'stops': <Map<String, Object>>[],
          },
          '/api/carrier/quotes' => {
            'unitPrice': 200000,
            'passengerCount': 1,
            'totalAmount': 200000,
          },
          '/api/carrier/refund-policy' => {'tiers': []},
          _ => throw StateError('Unexpected request: ${request.url.path}'),
        };
        return http.Response(
          jsonEncode({'data': data}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      await withCustomerHttp(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: Brand.theme(),
            home: const CarrierCheckoutScreen(
              runId: 1,
              pickup: 2,
              dropoff: 3,
              pax: 1,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('${entry.value} · Tuyến mẫu'), findsOneWidget);
        final initialRequests = List.of(requests);
        expect(initialRequests, contains('/api/carrier/quotes'));

        await _expectInsuranceHidden(
          tester,
          find.byType(ListView),
          find.text('Ghi chú cho nhà xe'),
        );

        // Hiding the option must not trigger a new quote.
        expect(requests, initialRequests);
      }, client);
    });
  }
}

const _label = 'Bảo hiểm chuyến đi';

/// Scrolls to the field that used to sit right above the insurance option,
/// so the hidden option would have been built if it were still present.
Future<void> _expectInsuranceHidden(
  WidgetTester tester,
  Finder scrollView,
  Finder anchor,
) async {
  await tester.scrollUntilVisible(
    anchor,
    150,
    scrollable: find
        .descendant(of: scrollView, matching: find.byType(Scrollable))
        .first,
  );
  await tester.pumpAndSettle();
  expect(anchor, findsWidgets);
  expect(find.text(_label), findsNothing);
  expect(find.byType(TripInsuranceOption), findsNothing);
  expect(tester.takeException(), isNull);
}
