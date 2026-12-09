import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart' as vt;
import 'package:http/http.dart' as http;
import 'package:http/retry.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

const double mapMinZoom = 5;
const double mapMaxZoom = 18;
const double webMercatorMaxLatitude = 85.0511287798066;

/// Reject invalid input instead of inventing/clamping a user's GPS location.
bool isValidMapCoordinate(double? latitude, double? longitude) =>
    latitude != null &&
    longitude != null &&
    latitude.isFinite &&
    longitude.isFinite &&
    latitude >= -90 &&
    latitude <= 90 &&
    longitude >= -180 &&
    longitude <= 180 &&
    latitude.abs() <= webMercatorMaxLatitude;

bool isValidMapPoint(LatLng point) =>
    isValidMapCoordinate(point.latitude, point.longitude);

bool isValidMapZoom(double zoom) =>
    zoom.isFinite && zoom >= mapMinZoom && zoom <= mapMaxZoom;

/// Runs inside moveRaw, BEFORE camera state/events/tile projection are updated.
/// onPositionChanged is too late to reject a bad gesture/animation camera.
class FiniteMapCameraConstraint extends CameraConstraint {
  const FiniteMapCameraConstraint();

  @override
  MapCamera? constrain(MapCamera camera) =>
      isValidMapPoint(camera.center) &&
          isValidMapZoom(camera.zoom) &&
          camera.rotation.isFinite
      ? camera
      : null;
}

/// Call only after onMapReady. Already at the target counts as success.
bool moveMapTo(
  MapController controller,
  LatLng target,
  double zoom, {
  Offset offset = Offset.zero,
}) {
  if (!isValidMapPoint(target) ||
      !isValidMapZoom(zoom) ||
      !offset.dx.isFinite ||
      !offset.dy.isFinite) {
    return false;
  }
  final camera = controller.camera;
  if (!isValidMapPoint(camera.center) ||
      !isValidMapZoom(camera.zoom) ||
      !camera.rotation.isFinite ||
      !camera.nonRotatedSize.width.isFinite ||
      !camera.nonRotatedSize.height.isFinite ||
      camera.nonRotatedSize.width <= 0 ||
      camera.nonRotatedSize.height <= 0) {
    return false;
  }
  // Match flutter_map's offset transform and validate the resulting camera
  // center before moveRaw can project or store it. GPS/marker stays unchanged.
  var expectedCenter = target;
  if (offset != Offset.zero) {
    final projected = camera.projectAtZoom(target, zoom);
    final shifted = camera.rotatePoint(projected, projected - offset);
    if (!shifted.dx.isFinite || !shifted.dy.isFinite) return false;
    expectedCenter = camera.unprojectAtZoom(shifted, zoom);
    if (!isValidMapPoint(expectedCenter)) return false;
  }
  // flutter_map interrupts gesture animations synchronously for a controller
  // move event. Keep this move synchronous; do not enqueue an app animation.
  controller.move(target, zoom, offset: offset);
  return controller.camera.center == expectedCenter &&
      controller.camera.zoom == zoom;
}

/// Nền bản đồ TrackAsia (ADR 0005 của backend). Đang dùng key mẫu `public` vì tài khoản chỉ có 1 key;
/// có key riêng thì build với --dart-define=TRACKASIA_KEY=... (key nằm trong app nên coi là công khai).
const String trackAsiaKey = String.fromEnvironment(
  'TRACKASIA_KEY',
  defaultValue: 'public',
);
const String trackAsiaRasterTiles =
    'https://tiles.track-asia.com/raster-tiles/v2/{z}/{x}/{y}.png?key=$trackAsiaKey';

/// TrackAsia Streets Raster dùng XYZ, tile 512 px và URL zoom 1–16.
/// flutter_map giới hạn zoom trước khi áp dụng zoomOffset.
TileLayer trackAsiaTileLayer({
  TileBuilder? tileBuilder,
  ErrorTileCallBack? onTileError,
  MapCachingProvider? cachingProvider,
}) => TileLayer(
  urlTemplate: trackAsiaRasterTiles,
  tileDimension: 512,
  zoomOffset: -1,
  minNativeZoom: 2,
  maxNativeZoom: 17,
  panBuffer: 0,
  tileProvider: _TrackAsiaTileProvider(cachingProvider),
  tileBuilder: tileBuilder,
  errorTileCallback: onTileError,
  userAgentPackageName: 'com.belucar.beluga',
);

class _TrackAsiaTileProvider extends NetworkTileProvider {
  _TrackAsiaTileProvider(MapCachingProvider? cachingProvider)
    : this._(_TrackAsiaTileClient(), cachingProvider);

  _TrackAsiaTileProvider._(this._client, MapCachingProvider? cachingProvider)
    : super(
        httpClient: _client,
        cachingProvider: cachingProvider,
        attemptDecodeOfHttpErrorResponses: false,
      );

  final _TrackAsiaTileClient _client;

  @override
  Future<void> dispose() async {
    _client.close();
    await super.dispose();
  }
}

/// Briefly remember cacheable 404s for individual URLs, never for a region.
class _TrackAsiaTileClient extends http.BaseClient {
  final _client = RetryClient(http.Client());
  final _missingUntil = <Uri, DateTime>{};

  static final _maxAge = RegExp(r'(?:^|,)\s*max-age=(\d+)\s*(?:,|$)');
  static final _noCache = RegExp(r'(?:^|,)\s*no-(?:store|cache)\b');

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final url = request.url;
    final expiry = _missingUntil[url];
    if (expiry != null && expiry.isAfter(DateTime.now())) {
      return http.StreamedResponse(const Stream.empty(), 404, request: request);
    }
    _missingUntil.remove(url);

    final response = await _client.send(request);
    if (response.statusCode != 404) return response;

    final control = response.headers['cache-control']?.toLowerCase() ?? '';
    final maxAge = int.tryParse(_maxAge.firstMatch(control)?.group(1) ?? '');
    final age = int.tryParse(response.headers['age'] ?? '') ?? 0;
    if (maxAge != null && maxAge > age && !_noCache.hasMatch(control)) {
      if (_missingUntil.length >= 256) {
        _missingUntil.remove(_missingUntil.keys.first);
      }
      _missingUntil[url] = DateTime.now().add(
        Duration(seconds: math.min(120, maxAge - age)),
      );
    }
    return response;
  }

  @override
  void close() => _client.close();
}

enum _TileFailure {
  missing('TrackAsia chưa có dữ liệu bản đồ tại vị trí này.'),
  network('Không kết nối được với bản đồ TrackAsia.'),
  access('TrackAsia từ chối quyền truy cập bản đồ.'),
  rateLimit('TrackAsia đang giới hạn lượt tải bản đồ. Vui lòng thử lại sau.'),
  server('Máy chủ bản đồ TrackAsia đang gặp sự cố.'),
  other('Không tải được bản đồ TrackAsia.');

  const _TileFailure(this.message);
  final String message;

  static _TileFailure from(Object error) => switch (error) {
    NetworkImageLoadException(:final statusCode) => switch (statusCode) {
      404 => missing,
      401 || 403 => access,
      429 => rateLimit,
      >= 500 && < 600 => server,
      _ => other,
    },
    http.ClientException() || TimeoutException() => network,
    _ => other,
  };
}

class TrackAsiaBasemap extends StatefulWidget {
  const TrackAsiaBasemap({
    super.key,
    required this.noticeTop,
    this.attributionTop,
    this.cachingProvider,
  });

  final double noticeTop;
  final double? attributionTop;
  final MapCachingProvider? cachingProvider;

  @override
  State<TrackAsiaBasemap> createState() => _TrackAsiaBasemapState();
}

class _TrackAsiaBasemapState extends State<TrackAsiaBasemap> {
  final _tileFailures = Expando<_TileFailure>();
  TileCoordinates? _centerTile;
  (TileCoordinates, _TileFailure?)? _centerResult;

  // Keep the displayed source during a pan until the new center tile settles.
  bool get _showFallback => _centerResult?.$2 == _TileFailure.missing;

  late final TileLayer _tiles = trackAsiaTileLayer(
    cachingProvider: widget.cachingProvider,
    onTileError: (tile, error, _) {
      _tileFailures[tile] = _TileFailure.from(error);
    },
    tileBuilder: (context, image, tile) {
      if (tile.coordinates == _centerTile && tile.readyToDisplay) {
        final failure = tile.loadError
            ? _tileFailures[tile] ?? _TileFailure.other
            : null;
        final result = (tile.coordinates, failure);
        if (result != _centerResult) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                tile.coordinates == _centerTile &&
                result != _centerResult) {
              setState(() => _centerResult = result);
            }
          });
        }
      }
      return image;
    },
  );

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final zoom = camera.zoom.round().clamp(
      _tiles.minNativeZoom,
      _tiles.maxNativeZoom,
    );
    final projected = camera.projectAtZoom(camera.center, zoom.toDouble());
    // Match the tile layer's keys when the viewport wraps across longitude 180°.
    _centerTile =
        TileCoordinatesResolver(
          camera.crs.replicatesWorldLongitude,
          zoomOffset: _tiles.zoomOffset.round(),
        ).get(
          TileCoordinates(
            (projected.dx / _tiles.tileDimension).floor(),
            (projected.dy / _tiles.tileDimension).floor(),
            zoom,
          ),
        );
    final error = _centerResult?.$1 == _centerTile ? _centerResult?.$2 : null;
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(offstage: _showFallback, child: _tiles),
        if (_showFallback)
          _OpenFreeMapBasemap(
            noticeTop: widget.noticeTop,
            attributionTop: widget.attributionTop,
          )
        else ...[
          _MapAttribution(
            top: widget.attributionTop,
            sources: const {
              'TrackAsia': 'https://track-asia.com/',
              '© OpenStreetMap': 'https://www.openstreetmap.org/copyright',
            },
          ),
          if (error != null)
            _MapTileNotice(top: widget.noticeTop, message: error.message),
        ],
      ],
    );
  }
}

class _MapTileNotice extends StatelessWidget {
  const _MapTileNotice({required this.top, required this.message});

  final double top;
  final String message;

  @override
  Widget build(BuildContext context) => Positioned(
    top: top,
    left: 16,
    right: 16,
    child: IgnorePointer(
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
      ),
    ),
  );
}

class _OpenFreeMapBasemap extends StatefulWidget {
  const _OpenFreeMapBasemap({required this.noticeTop, this.attributionTop});

  final double noticeTop;
  final double? attributionTop;

  @override
  State<_OpenFreeMapBasemap> createState() => _OpenFreeMapBasemapState();
}

class _OpenFreeMapBasemapState extends State<_OpenFreeMapBasemap> {
  static const _sourceId = 'openmaptiles';
  static const _unavailable = 'Không tải được bản đồ dự phòng OpenFreeMap.';

  vt.Style? _loadedStyle;
  vt.TileProviders? _providers;
  vt.TileKey? _centerTile;
  vt.TileKey? _failedTile;

  late final Future<vt.Style> _style =
      const vt.StyleReader(
        uri: 'https://tiles.openfreemap.org/styles/positron',
        headers: kIsWeb
            ? {}
            : {'User-Agent': 'XeDongDuong (com.belucar.beluga)'},
        cache: false,
        logger: vt.Logger.console(),
      ).read().then((style) {
        if (mounted) {
          _loadedStyle = style;
        } else {
          style.dispose();
        }
        return style;
      });

  void _onTileResult(vt.TileKey tile, bool failed) {
    if (!mounted || tile != _centerTile) return;
    final failedTile = failed ? tile : null;
    if (_failedTile != failedTile) setState(() => _failedTile = failedTile);
  }

  @override
  void dispose() {
    _loadedStyle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    return FutureBuilder<vt.Style>(
      future: _style,
      builder: (context, snapshot) {
        final style = snapshot.data;
        final source = style?.providers[_sourceId];
        if (style == null || source == null) {
          final loading = snapshot.connectionState != ConnectionState.done;
          return Stack(
            children: [
              _MapTileNotice(
                top: widget.noticeTop,
                message: loading
                    ? '${_TileFailure.missing.message} Đang tải OpenFreeMap…'
                    : _unavailable,
              ),
            ],
          );
        }

        final zoom = (camera.zoom + vt.TileOffset.maplibre.zoomOffset)
            .floor()
            .clamp(source.minimumZoom, source.maximumZoom);
        final projected = camera.projectAtZoom(camera.center, zoom.toDouble());
        _centerTile = vt.TileKey.wrapped(
          zoom,
          (projected.dx / 256).floor(),
          (projected.dy / 256).floor(),
        );
        final providers = _providers ??= vt.TileProviders({
          ...style.providers.providers,
          _sourceId: _ObservedVectorTiles(source, _onTileResult),
        }, promoteIds: style.providers.promoteIds);

        return Stack(
          fit: StackFit.expand,
          children: [
            vt.VectorTileLayer(
              theme: style.theme,
              tileProviders: providers,
              rasterSources: style.rasterSources,
              sprites: style.sprites,
              glyphs: style.glyphs,
              diskCacheMaximumSizeInBytes: 0,
              logger: const vt.Logger.console(),
            ),
            _MapAttribution(
              top: widget.attributionTop,
              sources: const {
                'OpenFreeMap': 'https://openfreemap.org/',
                '© OpenMapTiles': 'https://www.openmaptiles.org/',
                '© OpenStreetMap': 'https://www.openstreetmap.org/copyright',
              },
            ),
            if (_failedTile == _centerTile)
              _MapTileNotice(top: widget.noticeTop, message: _unavailable),
          ],
        );
      },
    );
  }
}

// The style owns the underlying provider. Keep its retries and cache identity.
class _ObservedVectorTiles extends vt.VectorTileProvider {
  _ObservedVectorTiles(this._source, this._onResult);

  final vt.VectorTileProvider _source;
  final void Function(vt.TileKey tile, bool failed) _onResult;

  @override
  String get cacheKey => _source.cacheKey;

  @override
  int get maximumZoom => _source.maximumZoom;

  @override
  int get minimumZoom => _source.minimumZoom;

  @override
  Future<vt.TileResponse> load(
    vt.TileKey tile, {
    vt.CancellationToken? cancellation,
  }) async {
    final result = await _source.load(tile, cancellation: cancellation);
    if (result is! vt.TileResponseCancelled) {
      _onResult(tile, result is! vt.TileResponseData);
    }
    return result;
  }
}

class _MapAttribution extends StatelessWidget {
  const _MapAttribution({required this.top, required this.sources});

  final double? top;
  final Map<String, String> sources;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(8, top ?? 0, 8, 0),
      child: Align(
        alignment: top == null ? Alignment.bottomRight : Alignment.topRight,
        child: Material(
          color: const Color(0xD9FFFFFF),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Wrap(
              spacing: 5,
              children: [
                for (final source in sources.entries)
                  InkWell(
                    onTap: () => launchUrl(Uri.parse(source.value)),
                    child: Text(
                      source.key,
                      style: const TextStyle(fontSize: 10),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
