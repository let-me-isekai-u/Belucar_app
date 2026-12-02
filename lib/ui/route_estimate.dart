import 'package:intl/intl.dart';

String travelTimeLabel(num? seconds) {
  if (seconds == null || seconds <= 0) return 'Chưa có ước tính';
  final minutes = (seconds / 60).round().clamp(1, 1 << 31);
  final hours = minutes ~/ 60;
  final remainder = minutes % 60;
  if (hours == 0) return '$minutes phút';
  return remainder == 0 ? '$hours giờ' : '$hours giờ $remainder phút';
}

String routeEstimateLabel(num? meters, num? seconds) {
  final parts = <String>[];
  if (meters != null && meters > 0) {
    final km = NumberFormat('#,##0.#', 'vi_VN').format(meters / 1000);
    parts.add(meters < 100 ? '${meters.round()} m' : '$km km');
  }
  if (seconds != null && seconds > 0) parts.add(travelTimeLabel(seconds));
  return parts.isEmpty ? 'Chưa có ước tính' : parts.join(' · ');
}
