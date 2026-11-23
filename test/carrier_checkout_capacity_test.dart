import 'dart:convert';

import 'package:belucar_app/features/carrier/carrier_screens.dart';
import 'package:belucar_app/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/customer_http_fixture.dart';

void main() {
  for (final seats in [0, 1, 2]) {
    testWidgets('checkout for two passengers with $seats seats available', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final label = seats == 0 ? 'Hết chỗ' : 'Còn $seats chỗ';
      final client = MockClient((request) async {
        final data = switch (request.url.path) {
          '/api/carrier/runs/1' => {
            'carrierName': 'Nhà xe mẫu',
            'vehicleCategory': 'LIMOUSINE',
            'routeName': 'Tuyến mẫu',
            'stops': [],
          },
          '/api/carrier/quotes' => {
            'unitPrice': 200000,
            'passengerCount': 2,
            'totalAmount': 400000,
            'availableSeats': seats,
            'availabilityLabel': label,
          },
          '/api/carrier/refund-policy' => {'tiers': []},
          _ => throw StateError('Unexpected request: ${request.url.path}'),
        };
        return http.Response.bytes(
          utf8.encode(jsonEncode({'data': data})),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.close);

      await withCustomerHttp(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: Brand.theme(),
            home: const CarrierCheckoutScreen(
              runId: 1,
              pickup: 2,
              dropoff: 3,
              pax: 2,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(label), findsOneWidget);
        final button = tester.widget<PrimaryCta>(find.byType(PrimaryCta));
        expect(button.onPressed, seats >= 2 ? isNotNull : isNull);
      }, client);
    });
  }
}
