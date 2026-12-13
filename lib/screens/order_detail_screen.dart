import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/api_config.dart';
import '../models/trip_detail_model.dart';
import '../services/api_service.dart';
import '../ui/route_estimate.dart';
import '../ui/ui.dart';
import 'booking/booking_ui.dart' show BookingIllustration;

class OrderDetailScreen extends StatefulWidget {
  final int rideId;

  const OrderDetailScreen({
    super.key,
    required this.rideId,
  });

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  static const String _baseUrl = apiOrigin;

  late Future<TripDetailModel> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetchTripDetail();
  }

  Future<String?> _getAccessToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString("accessToken");
  }

  String formatCurrency(double value) {
    final formatter = NumberFormat.currency(
      locale: 'vi_VN',
      symbol: 'VND',
      decimalDigits: 0,
    );
    return formatter.format(value);
  }

  Future<TripDetailModel> _fetchTripDetail() async {
    final token = await _getAccessToken();
    if (token == null) {
      throw Exception("Chưa đăng nhập");
    }

    final data = await ApiService.getTripDetail(
      accessToken: token,
      rideId: widget.rideId,
    );

    return TripDetailModel.fromJson(data);
  }

  Future<void> _reload() async {
    final next = _fetchTripDetail();
    setState(() => _future = next);
    try {
      await next;
    } catch (_) {
      // Lỗi được FutureBuilder hiển thị.
    }
  }

  String _statusText(int status) {
    switch (status) {
      case 1:
        return "Đang tìm tài xế";
      case 2:
        return "Đã tìm thấy tài xế";
      case 3:
        return "Đang di chuyển";
      case 4:
        return "Hoàn thành";
      case 5:
        return "Đã huỷ";
      default:
        return "Không xác định";
    }
  }

  Tone _statusTone(int status) {
    if (status == 1 || status == 2 || status == 3) return Tone.info;
    if (status == 4) return Tone.success;
    return Tone.danger;
  }

  IconData _statusIcon(int status) {
    switch (status) {
      case 1:
        return Icons.search_rounded;
      case 2:
        return Icons.person_pin_circle_outlined;
      case 3:
        return Icons.directions_car_rounded;
      case 4:
        return Icons.check_circle_rounded;
      default:
        return Icons.cancel_outlined;
    }
  }

  String? _buildAvatarUrl(String? avatar) {
    if (avatar == null || avatar.isEmpty) return null;
    if (avatar.startsWith('http')) return avatar;
    return '$_baseUrl$avatar';
  }

  void _copyCode(String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Đã sao chép mã chuyến')));
  }

  void _callDriver(String phone) {
    launchUrl(Uri(scheme: 'tel', path: phone));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Chi tiết chuyến xe"),
        centerTitle: true,
      ),
      body: FutureBuilder<TripDetailModel>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return const LoadingState(message: 'Đang tải chi tiết chuyến đi...');
          }

          if (snapshot.hasError) {
            return Center(
              child: SingleChildScrollView(
                child: ErrorState(
                  title: 'Không tải được chi tiết chuyến đi',
                  message: snapshot.error.toString(),
                  onRetry: _reload,
                ),
              ),
            );
          }

          final trip = snapshot.data!;

          return RefreshIndicator(
            onRefresh: _reload,
            child: ContentWidth(
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  _buildStatusHeader(trip),
                  const SizedBox(height: 12),
                  _buildRouteCard(trip),
                  const SizedBox(height: 12),
                  _buildDriverInfoCard(trip),
                  const SizedBox(height: 12),
                  _buildDetailInfoCard(trip),
                  const SizedBox(height: 12),
                  _buildPriceDetailCard(trip),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ───────────────────────── Trạng thái ─────────────────────────

  Widget _buildStatusHeader(TripDetailModel trip) {
    final inProgress = trip.status >= 1 && trip.status <= 4;
    return BrandCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FieldLabel('Mã chuyến'),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            trip.code,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: Brand.navy,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                        if (trip.code.isNotEmpty)
                          IconButton(
                            tooltip: 'Sao chép mã chuyến',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _copyCode(trip.code),
                            icon: const Icon(Icons.copy_rounded, size: 18, color: Brand.inkMuted),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    StatusChip(
                      _statusText(trip.status),
                      tone: _statusTone(trip.status),
                      icon: _statusIcon(trip.status),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const BookingIllustration(width: 104),
            ],
          ),
          if (trip.cancellationReasonLabel case final reason?) ...[
            const SizedBox(height: 12),
            Text('Lý do hủy: $reason', style: const TextStyle(color: Brand.inkMuted)),
          ],
          if (inProgress) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Divider(height: 1),
            ),
            _StatusTracker(status: trip.status),
          ],
        ],
      ),
    );
  }

  // ───────────────────────── Lộ trình ─────────────────────────

  String _placeTitle(String province, String district) {
    final parts = [province, district].where((e) => e.trim().isNotEmpty).toList();
    return parts.join(' - ');
  }

  Widget _buildRouteCard(TripDetailModel trip) {
    final fromTitle = _placeTitle(trip.fromProvince, trip.fromDistrict);
    final toTitle = _placeTitle(trip.toProvince, trip.toDistrict);
    return _DetailSection(
      title: 'Lộ trình',
      icon: Icons.route_outlined,
      child: Column(
        children: [
          RouteStops(
            from: RouteStop(
              label: 'Điểm đón',
              title: fromTitle.isEmpty ? trip.fromAddress : fromTitle,
              subtitle: fromTitle.isEmpty ? null : trip.fromAddress,
            ),
            to: RouteStop(
              label: 'Điểm đến',
              title: toTitle.isEmpty ? trip.toAddress : toTitle,
              subtitle: toTitle.isEmpty ? null : trip.toAddress,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MiniStat(
                  icon: Icons.calendar_today_outlined,
                  label: 'Ngày đón',
                  value: DateFormat('dd/MM/yyyy').format(trip.pickupTime),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniStat(
                  icon: Icons.access_time_rounded,
                  label: 'Giờ đón',
                  value: DateFormat('HH:mm').format(trip.pickupTime),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _MiniStat(
            icon: Icons.route_outlined,
            label: 'Hành trình dự kiến',
            value: routeEstimateLabel(trip.routeDistanceM, trip.routeDurationS),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── Tài xế ─────────────────────────

  Widget _buildDriverInfoCard(TripDetailModel trip) {
    final bool hasDriver = trip.status >= 2 && trip.driverName != null;
    final avatarUrl = _buildAvatarUrl(trip.avatar);
    final phone = trip.phoneNumber;

    return _DetailSection(
      title: 'Tài xế',
      icon: Icons.badge_outlined,
      child: hasDriver
          ? Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: Brand.b50,
                  backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
                  child: avatarUrl == null ? const Icon(Icons.person, color: Brand.navy) : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trip.driverName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: Brand.ink),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "SĐT: ${phone ?? 'Đang cập nhật'}",
                        style: const TextStyle(color: Brand.inkMuted, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      _PlateBadge("BSX: ${trip.licenseNumber ?? 'Đang cập nhật'}"),
                    ],
                  ),
                ),
                if (phone != null && phone.trim().isNotEmpty) ...[
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Gọi tài xế',
                    onPressed: () => _callDriver(phone.trim()),
                    style: IconButton.styleFrom(
                      backgroundColor: Brand.navy,
                      foregroundColor: Colors.white,
                      fixedSize: const Size(48, 48),
                    ),
                    icon: const Icon(Icons.call_rounded, size: 22),
                  ),
                ],
              ],
            )
          : Row(
              children: [
                IconTile(
                  trip.status == 1 ? Icons.search_rounded : Icons.person_off_outlined,
                  size: 44,
                  bg: Brand.canvas,
                  fg: Brand.inkMuted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    trip.status == 1 ? "Hệ thống đang tìm tài xế..." : "Chưa có thông tin tài xế",
                    style: const TextStyle(color: Brand.inkMuted, fontSize: 14),
                  ),
                ),
                if (trip.status == 1)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
    );
  }

  // ───────────────────────── Thông tin chuyến ─────────────────────────

  Widget _buildDetailInfoCard(TripDetailModel trip) {
    final phone = trip.customerPhone;
    final note = trip.note;
    final noNote = note == null || note.trim().isEmpty;
    return _DetailSection(
      title: 'Thông tin chuyến',
      icon: Icons.info_outline_rounded,
      child: Column(
        children: [
          _InfoRow(icon: Icons.people_outline_rounded, label: 'Số lượng người', value: '${trip.quantity}'),
          if (phone != null && phone.isNotEmpty)
            _InfoRow(icon: Icons.phone_outlined, label: 'Số điện thoại người đi', value: phone),
          _InfoRow(
            icon: Icons.history_rounded,
            label: 'Ngày đặt',
            value: DateFormat('HH:mm - dd/MM/yyyy').format(trip.createdAt),
          ),
          _InfoRow(
            icon: Icons.sticky_note_2_outlined,
            label: 'Ghi chú',
            value: noNote ? 'Không có ghi chú' : note!,
            muted: noNote,
            multiline: true,
            last: true,
          ),
        ],
      ),
    );
  }

  // ───────────────────────── Thanh toán ─────────────────────────

  Widget _buildPriceDetailCard(TripDetailModel trip) {
    return _DetailSection(
      title: 'Chi tiết thanh toán',
      icon: Icons.receipt_long_outlined,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: Brand.canvas, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                const Icon(Icons.account_balance_wallet_outlined, size: 20, color: Brand.navy),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Phương thức thanh toán',
                    style: TextStyle(fontSize: 13, color: Brand.inkMuted, fontWeight: FontWeight.w500),
                  ),
                ),
                Flexible(
                  child: Text(
                    trip.paymentMethod,
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Brand.ink),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _textRow("Số lượng", "x${trip.quantity}"),
          _priceRow("Giá cước gốc", trip.price),
          _priceRow("Phụ phí", trip.surcharge, color: Brand.warning),
          _priceRow("Tổng tiền trước giảm", trip.finalPrice + trip.discount),
          _priceRow("Giảm giá", trip.discount == 0 ? 0 : -trip.discount, color: Brand.success),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1),
          ),
          Row(
            children: [
              const Expanded(
                child: Text(
                  "Tổng thanh toán",
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Brand.ink),
                ),
              ),
              Text(
                formatCurrency(trip.finalPrice),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Brand.navy),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _priceRow(String label, double amount, {Color? color}) {
    return _textRow(label, formatCurrency(amount), color: color);
  }

  Widget _textRow(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: Brand.inkMuted, fontSize: 14)),
          ),
          Text(
            value,
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: color ?? Brand.ink),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Widget con ─────────────────────────

/// Thẻ nhóm thông tin có tiêu đề + icon.
class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.title, required this.icon, required this.child});
  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => BrandCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              IconTile(icon, size: 32, radius: 10),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: 14),
            child,
          ],
        ),
      );
}

/// Tiến trình chuyến: Tìm tài xế → Có tài xế → Đang đi → Hoàn thành.
class _StatusTracker extends StatelessWidget {
  const _StatusTracker({required this.status});
  final int status;

  static const _labels = ['Tìm tài xế', 'Có tài xế', 'Đang đi', 'Hoàn thành'];

  @override
  Widget build(BuildContext context) {
    final current = status - 1; // 0..3
    final finished = status == 4;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < _labels.length; i++)
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: i == 0
                          ? const SizedBox.shrink()
                          : Container(height: 2, color: i <= current ? Brand.navy : Brand.b100),
                    ),
                    _node(
                      done: i < current || (finished && i == current),
                      active: i == current && !finished,
                    ),
                    Expanded(
                      child: i == _labels.length - 1
                          ? const SizedBox.shrink()
                          : Container(height: 2, color: i < current ? Brand.navy : Brand.b100),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _labels[i],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: i == current ? FontWeight.w700 : FontWeight.w500,
                    color: i <= current ? Brand.ink : Brand.inkSubtle,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _node({required bool done, required bool active}) {
    if (done) {
      return Container(
        width: 20,
        height: 20,
        decoration: const BoxDecoration(color: Brand.navy, shape: BoxShape.circle),
        child: const Icon(Icons.check_rounded, size: 13, color: Colors.white),
      );
    }
    if (active) {
      return Container(
        width: 20,
        height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: Brand.navy, width: 2),
          boxShadow: [BoxShadow(color: Brand.navy.withValues(alpha: 0.16), spreadRadius: 4)],
        ),
        child: Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(color: Brand.navy, shape: BoxShape.circle),
        ),
      );
    }
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: Brand.b100, width: 2),
      ),
    );
  }
}

/// Ô thông tin nhỏ nền xám (ngày đón, giờ đón, hành trình).
class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: Brand.canvas, borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            Icon(icon, size: 18, color: Brand.navy),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 12, color: Brand.inkMuted, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Brand.ink),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

/// Dòng thông tin: icon + nhãn bên trái, giá trị bên phải (hoặc xuống dòng nếu dài).
class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.muted = false,
    this.multiline = false,
    this.last = false,
  });
  final IconData icon;
  final String label;
  final String value;
  final bool muted;
  final bool multiline;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final valueStyle = TextStyle(
      fontSize: 14,
      fontWeight: muted ? FontWeight.w500 : FontWeight.w600,
      color: muted ? Brand.inkSubtle : Brand.ink,
      fontStyle: muted ? FontStyle.italic : FontStyle.normal,
      height: 1.4,
    );
    final labelWidget = Text(label, style: const TextStyle(fontSize: 14, color: Brand.inkMuted));

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: Brand.lineSoft)),
      ),
      child: Row(
        crossAxisAlignment: multiline ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: Brand.navy),
          const SizedBox(width: 10),
          Expanded(
            child: multiline
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [labelWidget, const SizedBox(height: 4), Text(value, style: valueStyle)],
                  )
                : Row(
                    children: [
                      Expanded(child: labelWidget),
                      const SizedBox(width: 12),
                      Flexible(child: Text(value, textAlign: TextAlign.end, style: valueStyle)),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Biển số xe dạng nhãn viền.
class _PlateBadge extends StatelessWidget {
  const _PlateBadge(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Brand.b50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Brand.b200),
        ),
        child: Text(
          text,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Brand.navy, letterSpacing: 0.3),
        ),
      );
}
