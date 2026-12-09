import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:belucar_app/config/map_config.dart';
import 'package:belucar_app/models/location_models.dart';
import 'package:belucar_app/screens/booking/booking_address_map_picker_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart'
    show VectorTileLayer;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

import 'support/customer_http_fixture.dart';

const _hanoi = LatLng(21.0285, 105.8542);
const _sanFrancisco = LatLng(37.785834, -122.406417);
const _trackAsiaAttribution = 'TrackAsia';

http.Response _pngTile() => http.Response.bytes(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==',
  ),
  200,
  headers: {
    'content-type': 'image/png',
    'cache-control': 'max-age=60',
    'age': '0',
  },
);

Widget _mapForTest(LatLng center, {MapController? controller}) => MaterialApp(
  home: Scaffold(
    body: FlutterMap(
      mapController: controller,
      options: MapOptions(initialCenter: center, initialZoom: 16),
      children: const [
        TrackAsiaBasemap(
          noticeTop: 16,
          attributionTop: 64,
          cachingProvider: DisabledMapCachingProvider(),
        ),
      ],
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Streets Raster requests 512 px XYZ tiles through native zoom 16', () {
    final layer = trackAsiaTileLayer();
    addTearDown(layer.tileProvider.dispose);

    expect(layer.tileDimension, 512);
    expect(layer.tms, isFalse);
    expect(layer.minNativeZoom + layer.zoomOffset, 1);
    expect(layer.maxNativeZoom + layer.zoomOffset, 16);
    final hanoi = TileCoordinates(52038, 28850, layer.maxNativeZoom);
    final url = Uri.parse(layer.tileProvider.getTileUrl(hanoi, layer));
    expect(url.host, 'tiles.track-asia.com');
    expect(url.path, '/raster-tiles/v2/16/52038/28850.png');
    expect(url.queryParameters['key'], trackAsiaKey);
  });

  test('valid images decode and failed tiles preserve their errors', () async {
    final directory = await Directory.systemTemp.createTemp(
      'belucar-tile-test-',
    );
    final cache = BuiltInMapCachingProvider.getOrCreateInstance(
      cacheDirectory: directory.path,
      maxCacheSize: null,
      readOnly: true,
    );
    addTearDown(() async {
      await cache.destroy();
      await directory.delete(recursive: true);
    });

    final requests = <Uri>[];
    final client = MockClient((request) async {
      requests.add(request.url);
      return switch (request.url.path) {
        '/raster-tiles/v2/16/52038/28850.png' => _pngTile(),
        '/raster-tiles/v2/15/5241/12664.png' => http.Response(
          '<html>Not Found</html>',
          404,
          headers: {'cache-control': 'max-age=60'},
        ),
        '/raster-tiles/v2/15/5242/12664.png' => http.Response(
          '<html>Forbidden</html>',
          403,
        ),
        _ => throw http.ClientException('Network unavailable', request.url),
      };
    });

    await http.runWithClient(() async {
      final layer = trackAsiaTileLayer();
      addTearDown(layer.tileProvider.dispose);
      Future<ImageInfo> loadTile(TileCoordinates coordinates) async {
        final provider = layer.tileProvider.getImageWithCancelLoadingSupport(
          coordinates,
          layer,
          Completer<void>().future,
        );
        final image = Completer<ImageInfo>();
        final listener = ImageStreamListener(
          (info, _) => image.complete(info),
          onError: image.completeError,
        );
        final stream = provider.resolve(ImageConfiguration.empty);
        stream.addListener(listener);
        try {
          return await image.future;
        } finally {
          stream.removeListener(listener);
        }
      }

      final missing = throwsA(
        isA<NetworkImageLoadException>().having(
          (error) => error.statusCode,
          'statusCode',
          404,
        ),
      );
      await expectLater(
        loadTile(const TileCoordinates(5241, 12664, 16)),
        missing,
      );
      await expectLater(
        loadTile(const TileCoordinates(5241, 12664, 16)),
        missing,
      );
      expect(requests.single.path, '/raster-tiles/v2/15/5241/12664.png');

      final hanoi = await loadTile(const TileCoordinates(52038, 28850, 17));
      addTearDown(hanoi.dispose);
      expect(hanoi.image.width, 1);

      await expectLater(
        loadTile(const TileCoordinates(5242, 12664, 16)),
        throwsA(
          isA<NetworkImageLoadException>().having(
            (error) => error.statusCode,
            'statusCode',
            403,
          ),
        ),
      );
      await expectLater(
        loadTile(const TileCoordinates(5243, 12664, 16)),
        throwsA(isA<http.ClientException>()),
      );
    }, () => client);
  });

  testWidgets('404 loads OpenFreeMap tiles and Hanoi restores TrackAsia', (
    tester,
  ) async {
    final controller = MapController();
    addTearDown(controller.dispose);
    final vectorRequests = <String>[];
    final client = MockClient((request) async {
      final uri = request.url;
      if (uri.host == 'tiles.track-asia.com') {
        return uri.path.startsWith('/raster-tiles/v2/15/260')
            ? _pngTile()
            : http.Response('', 404);
      }
      expect(uri.host, 'tiles.openfreemap.org');
      if (uri.path == '/styles/positron') {
        return http.Response(
          jsonEncode({
            'version': 8,
            'sources': {
              'openmaptiles': {
                'type': 'vector',
                'tiles': ['https://tiles.openfreemap.org/test/{z}/{x}/{y}.pbf'],
                'maxzoom': 14,
              },
            },
            'layers': [
              {
                'id': 'roads',
                'type': 'line',
                'source': 'openmaptiles',
                'source-layer': 'transportation',
                'paint': {'line-color': '#000000'},
              },
            ],
          }),
          200,
        );
      }
      vectorRequests.add(uri.path);
      // Minimal Mapbox Vector Tile containing one transportation line.
      return http.Response.bytes(
        base64Decode(
          'Gid4AgoOdHJhbnNwb3J0YXRpb24SEAgBGAIiCgnIAcgBCqAfoB8ogCA=',
        ),
        200,
      );
    });
    addTearDown(client.close);

    await withCustomerHttp(() async {
      await tester.pumpWidget(_mapForTest(_hanoi, controller: controller));
      await tester.pumpAndSettle();
      expect(find.text(_trackAsiaAttribution), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(_trackAsiaAttribution)).dy,
        lessThan(100),
      );
      expect(find.byType(VectorTileLayer), findsNothing);

      expect(controller.move(_sanFrancisco, 16), isTrue);
      await tester.pumpAndSettle();
      expect(controller.camera.center, _sanFrancisco);
      expect(find.byType(VectorTileLayer), findsOneWidget);
      expect(find.text('© OpenMapTiles'), findsOneWidget);
      expect(tester.getTopLeft(find.text('© OpenMapTiles')).dy, lessThan(100));
      expect(find.text('© OpenStreetMap'), findsOneWidget);
      expect(vectorRequests, contains('/test/14/2621/6332.pbf'));
      expect(find.text(_trackAsiaAttribution), findsNothing);

      expect(controller.move(_hanoi, 16), isTrue);
      // PNG decoding completes on the engine's real-time worker.
      for (var attempt = 0; attempt < 20; attempt++) {
        await tester.pumpAndSettle();
        if (find.text(_trackAsiaAttribution).evaluate().isNotEmpty) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      expect(controller.camera.center, _hanoi);
      expect(find.byType(VectorTileLayer), findsNothing);
      expect(find.text(_trackAsiaAttribution), findsOneWidget);
    }, client);
  });

  for (final (status, message) in [
    (401, 'TrackAsia từ chối quyền truy cập bản đồ.'),
    (403, 'TrackAsia từ chối quyền truy cập bản đồ.'),
    (429, 'TrackAsia đang giới hạn lượt tải bản đồ. Vui lòng thử lại sau.'),
    (500, 'Máy chủ bản đồ TrackAsia đang gặp sự cố.'),
    (null, 'Không kết nối được với bản đồ TrackAsia.'),
  ]) {
    testWidgets('TrackAsia reports $status without switching provider', (
      tester,
    ) async {
      final client = MockClient((request) async {
        expect(request.url.host, 'tiles.track-asia.com');
        if (status == null) throw http.ClientException('Offline');
        return http.Response('', status);
      });
      addTearDown(client.close);

      await withCustomerHttp(() async {
        await tester.pumpWidget(_mapForTest(_sanFrancisco));
        await tester.pumpAndSettle();
        expect(find.text(message), findsOneWidget);
        expect(find.byType(VectorTileLayer), findsNothing);
      }, client);
    });
  }

  testWidgets('reports when the fallback style is unavailable', (tester) async {
    final client = MockClient(
      (request) async => http.Response(
        '',
        request.url.host == 'tiles.track-asia.com' ? 404 : 503,
      ),
    );
    addTearDown(client.close);

    await withCustomerHttp(() async {
      await tester.pumpWidget(_mapForTest(_sanFrancisco));
      await tester.pumpAndSettle();
      expect(
        find.text('Không tải được bản đồ dự phòng OpenFreeMap.'),
        findsOneWidget,
      );
    }, client);
  });

  testWidgets(
    'the picker rejects a distant address and refreshes after moving',
    (tester) async {
      const hanoi = _hanoi;
      const sanFrancisco = _sanFrancisco;
      final requests = <LatLng>[];
      final client = MockClient((request) async {
        if (request.url.host == 'tiles.track-asia.com') {
          return request.url.path.startsWith('/raster-tiles/v2/15/260')
              ? _pngTile()
              : http.Response('', 404);
        }
        if (request.url.host == 'tiles.openfreemap.org') {
          return http.Response('', 503);
        }
        expectSync(request.url.path, '/api/v2/address/resolve-point');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final point = LatLng(body['lat'] as double, body['lng'] as double);
        requests.add(point);
        final nearHanoi = const Distance()(point, hanoi) < 1;
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'formattedAddress': nearHanoi ? 'Địa chỉ gần ghim' : 'Hoa Kỳ',
              'lat': nearHanoi ? 21.028607 : 37.246365,
              'lng': nearHanoi ? 105.854239 : -99.698428,
              'provinceName': 'Thành phố Hà Nội',
              'districtName': 'Phường Hoàn Kiếm',
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      addTearDown(client.close);

      await withCustomerHttp(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: BookingAddressMapPickerScreen(
              title: 'Chọn điểm đón',
              initialPoint: RidePointPayload.coordinates(
                lat: sanFrancisco.latitude,
                lng: sanFrancisco.longitude,
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(
          find.text('Không tìm thấy địa chỉ gần vị trí ghim.'),
          findsOneWidget,
        );
        expect(find.textContaining('Hà Nội'), findsNothing);

        await tester.tap(find.text('CHỌN ĐIỂM NÀY'));
        await tester.pumpAndSettle();
        expect(
          find.text('Không tìm thấy địa chỉ gần vị trí ghim.'),
          findsOneWidget,
        );

        final controller = MapController.of(
          tester.element(find.byType(TrackAsiaBasemap)),
        );
        expect(controller.move(hanoi, 16), isTrue);
        await tester.pump();
        expect(find.text('21.028500, 105.854200'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(requests, hasLength(3));
        expect(requests.take(2), [sanFrancisco, sanFrancisco]);
        expect(const Distance()(requests.last, hanoi), lessThan(1));
        expect(find.text('Địa chỉ gần ghim'), findsOneWidget);
      }, client);
    },
  );
}
