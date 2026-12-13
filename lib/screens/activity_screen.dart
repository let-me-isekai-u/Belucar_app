import '../ui/route_estimate.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_theme.dart';
import 'order_detail_screen.dart';
import '../models/trip_item_model.dart';
import '../providers/home_provider.dart';
import '../services/api_service.dart';
import 'package:intl/intl.dart';
import '../ui/ui.dart';

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => ActivityScreenState();
}

class ActivityScreenState extends State<ActivityScreen>
    with SingleTickerProviderStateMixin {
  static const double _bottomBarReservedSpace = 118;

  late TabController _tabController;

  late Future<List<TripItemModel>> _ongoingFuture;
  late Future<List<TripItemModel>> _historyFuture;

  bool _isHistoryLoaded = false;
  final Set<int> _cancellingRides = {};
  final Map<(int, bool), String> _cancellationKeys = {};

  // ✅ NEW: Expose a method for parent (BottomNav) to force refresh after booking
  void refreshOngoing() {
    if (!mounted) return;
    setState(() {
      _ongoingFuture = _fetchOngoingTrips();
      if (_isHistoryLoaded) {
        _historyFuture = _fetchHistoryTrips();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _ongoingFuture = _fetchOngoingTrips();
    _historyFuture = Future.value([]);
    _tabController.addListener(_handleTabSelection);
  }

  void _handleTabSelection() {
    if (_tabController.index == 1 && !_isHistoryLoaded) {
      setState(() {
        _historyFuture = _fetchHistoryTrips();
        _isHistoryLoaded = true;
      });
    }
  }

  String formatCurrency(double value) {
    final formatter = NumberFormat.currency(
      locale: 'vi_VN',
      symbol: 'VND',
      decimalDigits: 0,
    );
    return formatter.format(value);
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabSelection);
    _tabController.dispose();
    super.dispose();
  }

  String _getStatusText(int status) {
    switch (status) {
      case 1:
        return "Đang chờ tài xế";
      case 2:
        return "Đã có tài xế";
      case 3:
        return "Đang di chuyển";
      case 4:
        return "Đã đến nơi";
      case 5:
        return "Đã huỷ";
      default:
        return "Có lỗi, vui lòng thử lại";
    }
  }

  void _openBookingTab() {
    context.read<HomeProvider>().selectTab(1);
  }

  Future<String?> _getAccessToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString("accessToken");
  }

  Future<List<TripItemModel>> _fetchOngoingTrips() async {
    final token = await _getAccessToken();
    if (token == null) return [];

    try {
      final res = await ApiService.getTripCurrent(accessToken: token);
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        final List list = body["data"] ?? [];
        return list.map((e) => TripItemModel.fromJson(e)).toList();
      }
    } catch (e) {
      debugPrint("Error fetching ongoing trips: $e");
    }
    return [];
  }

  Future<List<TripItemModel>> _fetchHistoryTrips() async {
    final token = await _getAccessToken();
    if (token == null) return [];

    try {
      final res = await ApiService.getTripHistory(accessToken: token);
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        final List list = body["data"] ?? [];
        return list.map((e) => TripItemModel.fromJson(e)).toList();
      }
    } catch (e) {
      debugPrint("Error fetching history trips: $e");
    }
    return [];
  }

  Future<void> _cancelTrip(int rideId, {required bool confirmed}) async {
    if (_cancellingRides.contains(rideId)) return;
    setState(() => _cancellingRides.add(rideId));

    final request = (rideId, confirmed);
    try {
      final token = await _getAccessToken();
      if (!mounted) return;
      if (token == null || token.isEmpty) {
        _showCancellationMessage('Vui lòng đăng nhập lại để hủy chuyến.');
        return;
      }
      final key = _cancellationKeys.putIfAbsent(
        request,
        ApiService.newIdempotencyKey,
      );
      await ApiService.cancelTrip(
        accessToken: token,
        rideId: rideId,
        idempotencyKey: key,
        confirmed: confirmed,
      );
      _cancellationKeys.remove(request);
      if (!mounted) return;
      _showCancellationMessage('Huỷ chuyến thành công');
      refreshOngoing();
    } on RideCancellationException catch (error) {
      if (error.wasRejected) _cancellationKeys.remove(request);
      if (!mounted) return;
      _showCancellationMessage(error.message);
      if (error.wasRejected) refreshOngoing();
    } finally {
      if (mounted) setState(() => _cancellingRides.remove(rideId));
    }
  }

  void _showCancellationMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _showCancelTripDialog({
    required int rideId,
    required bool isConfirmCancel,
  }) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Xác nhận huỷ chuyến"),
        content: const Text(
          "Bạn có chắc chắn muốn huỷ chuyến đi này không?\nHành động này không thể hoàn tác.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              "Không",
              style: TextStyle(
                color: Brand.navy,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _cancelTrip(rideId, confirmed: isConfirmCancel);
            },
            child: const Text(
              "Huỷ chuyến",
              style: TextStyle(color: Brand.danger, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  double _listBottomPadding(BuildContext context) {
    return MediaQuery.of(context).viewPadding.bottom + _bottomBarReservedSpace;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          "Hoạt động",
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Brand.navy, // ✅ Màu vàng gold
          ),
        ),
        centerTitle: false,
        elevation: 0,
        backgroundColor: Theme.of(context).appBarTheme.backgroundColor,
        bottom: TabBar(
          controller: _tabController,
          labelColor: Brand.navy,
          labelStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
          unselectedLabelColor: Brand.inkMuted,
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
          indicatorColor: Brand.navy,
          indicatorWeight: 3,
          tabs: const [
            Tab(text: "Đang diễn ra"),
            Tab(text: "Lịch sử"),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildOngoingTrips(), _buildHistoryTrips()],
      ),
    );
  }

  Widget _buildOngoingTrips() {
    return RefreshIndicator(
      onRefresh: () async {
        setState(() {
          _ongoingFuture = _fetchOngoingTrips();
        });
        await _ongoingFuture;
      },
      child: FutureBuilder<List<TripItemModel>>(
        future: _ongoingFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingState(message: 'Đang tải chuyến đi...');
          }
          final trips = snapshot.data ?? [];
          if (trips.isEmpty) {
            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.7,
                child: _buildEmptyState(
                  title: 'Chưa có chuyến',
                  subtitle: 'Tạo đơn mới để bắt đầu.',
                  actionLabel: 'Đặt chuyến',
                ),
              ),
            );
          }
          return _buildTripList(trips, isHistory: false);
        },
      ),
    );
  }

  Widget _buildHistoryTrips() {
    return RefreshIndicator(
      onRefresh: () async {
        setState(() {
          _historyFuture = _fetchHistoryTrips();
        });
        await _historyFuture;
      },
      child: FutureBuilder<List<TripItemModel>>(
        future: _historyFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingState(message: 'Đang tải chuyến đi...');
          }
          final trips = snapshot.data ?? [];
          if (trips.isEmpty && _isHistoryLoaded) {
            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.7,
                child: _buildEmptyState(
                  title: 'Chưa có lịch sử',
                  subtitle: 'Các chuyến hoàn tất sẽ hiện ở đây.',
                  actionLabel: 'Đặt chuyến',
                  isHistory: true,
                ),
              ),
            );
          }
          if (!_isHistoryLoaded) {
            return const LoadingState(message: 'Đang tải chuyến đi...');
          }
          return _buildTripList(trips, isHistory: true);
        },
      ),
    );
  }

  Widget _buildTripList(List<TripItemModel> trips, {required bool isHistory}) {
    return Stack(
      children: [
        // Watermark trang trí: dùng opacity của Image (không tạo saveLayer như Opacity)
        // và giải mã theo kích thước màn hình để nhẹ bộ nhớ khi cuộn.
        Positioned.fill(
          child: IgnorePointer(
            child: Image.asset(
              'lib/assets/icons/ActivityLogo.png',
              fit: BoxFit.cover,
              opacity: const AlwaysStoppedAnimation(0.12),
              excludeFromSemantics: true,
              cacheWidth: (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context)).round(),
            ),
          ),
        ),
        ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 16, 16, _listBottomPadding(context)),
          itemCount: trips.length,
          itemBuilder: (context, index) {
            final trip = trips[index];
            if (isHistory) {
              return _buildHistoryCard(trip);
            }
            return _buildOngoingCard(trip);
          },
        ),
      ],
    );
  }

  // ✅ CARD CHO LỊCH SỬ
  Widget _buildHistoryCard(TripItemModel trip) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 3,
      color: Colors.white, // ✅ Nền trắng đục 100%
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => OrderDetailScreen(rideId: trip.rideId),
          ),
        ),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.history,
                    color: Brand.navy,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "${trip.fromProvince} → ${trip.toProvince}",
                      maxLines: 2,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                        color: Brand.ink,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                "Mã chuyến: ${trip.code}",
                style: TextStyle(
                  color: Brand.navy,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                "${trip.fromAddress}, ${trip.fromDistrict} → ${trip.toAddress}, ${trip.toDistrict}",
                maxLines: 2,
                style: const TextStyle(color: Brand.ink, fontSize: 14),
              ),
              Text('Hành trình dự kiến · ${routeEstimateLabel(trip.routeDistanceM, trip.routeDurationS)}'),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "Ngày đặt: ${trip.createdAt.day}/${trip.createdAt.month}/${trip.createdAt.year}",
                    style: const TextStyle(color: Colors.black54, fontSize: 13),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: trip.status == 4
                          ? Brand.success50
                          : Brand.danger50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: trip.status == 4 ? Brand.success : Brand.danger,
                        width: 1.5,
                      ),
                    ),
                    child: Text(
                      _getStatusText(trip.status),
                      style: TextStyle(
                        color: trip.status == 4
                            ? Brand.success
                            : Brand.danger,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
              if (trip.cancellationReasonLabel case final reason?) ...[
                const SizedBox(height: 8),
                Text('Lý do hủy: $reason', style: const TextStyle(color: Brand.inkMuted)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ✅ CARD CHO ĐANG DIỄN RA
  Widget _buildOngoingCard(TripItemModel trip) {

    return Semantics(button: true, child: GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OrderDetailScreen(rideId: trip.rideId),
        ),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white, // ✅ Nền trắng đục 100%
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26, // ✅ Shadow đậm hơn
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "${trip.fromProvince} → ${trip.toProvince}",
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Brand.ink,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              "Mã chuyến: ${trip.code}",
              style: TextStyle(
                color: Brand.navy,
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "${trip.fromAddress}, ${trip.fromDistrict} → ${trip.toAddress}, ${trip.toDistrict}",
              maxLines: 2,
              style: const TextStyle(color: Brand.ink, fontSize: 14),
            ),
            Text('Hành trình dự kiến · ${routeEstimateLabel(trip.routeDistanceM, trip.routeDurationS)}'),
            const SizedBox(height: 8),
            Text(
              "Giá: ${formatCurrency(trip.price)}",
              style: const TextStyle(
                color: Brand.navy,
                fontWeight: FontWeight.w600,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _getStatusBgColor(trip.status),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _getStatusBorderColor(trip.status),
                        width: 1.5,
                      ),
                    ),
                    child: Text(
                      "Trạng thái: ${_getStatusText(trip.status)}",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: _getStatusBorderColor(trip.status),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (trip.status == 1 || trip.status == 2)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _cancellingRides.contains(trip.rideId)
                      ? null
                      : () => _showCancelTripDialog(
                          rideId: trip.rideId,
                          isConfirmCancel: trip.status == 2,
                        ),
                  icon: const Icon(Icons.cancel, color: Brand.danger, size: 18),
                  label: const Text(
                    "Huỷ chuyến",
                    style: TextStyle(
                      color: Brand.danger,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ));
  }

  // ✅ HÀM TRẢ VỀ MÀU NỀN CHO TRẠNG THÁI
  Color _getStatusBgColor(int status) {
    if (status == 1) return Brand.warning50;
    if (status == 2) return Colors.purple.shade50;
    if (status == 3) return Brand.info50;
    return Brand.canvas;
  }

  // ✅ HÀM TRẢ VỀ MÀU VIỀN CHO TRẠNG THÁI
  Color _getStatusBorderColor(int status) {
    if (status == 1) return Brand.warning;
    if (status == 2) return Colors.purple.shade700;
    if (status == 3) return Brand.info;
    return Brand.inkMuted;
  }

  Widget _buildEmptyState({
    required String title,
    required String subtitle,
    required String actionLabel,
    bool isHistory = false,
  }) {
    return Center(
      child: SingleChildScrollView(
        child: EmptyState(
          icon: isHistory ? Icons.history_rounded : Icons.directions_car_outlined,
          title: title,
          message: subtitle,
          action: SizedBox(
            width: 240,
            child: ElevatedButton.icon(
              onPressed: _openBookingTab,
              icon: const Icon(Icons.add_rounded),
              label: Text(actionLabel),
            ),
          ),
        ),
      ),
    );
  }
}
