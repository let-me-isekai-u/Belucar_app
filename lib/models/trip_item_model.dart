import 'ride_cancellation_reason.dart';

/// Dùng cho:
///API 14: Chuyến đang diễn ra
///API 15: Lịch sử chuyến đi

class TripItemModel {
  final int rideId;
  final String code;
  final int? routeDistanceM;
  final int? routeDurationS;
  final DateTime createdAt;
  final String fromProvince;
  final String fromDistrict;
  final String fromAddress;
  final String toProvince;
  final String toDistrict;
  final String toAddress;
  final double price;
  final int status;
  final String? cancellationReason;

  TripItemModel({
    required this.rideId,
    required this.code,
    this.routeDistanceM,
    this.routeDurationS,
    required this.createdAt,
    required this.fromProvince,
    required this.fromDistrict,
    required this.fromAddress,
    required this.toProvince,
    required this.toDistrict,
    required this.toAddress,
    required this.price,
    required this.status,
    this.cancellationReason,
  });

  String? get cancellationReasonLabel =>
      rideCancellationReasonLabel(status, cancellationReason);

  factory TripItemModel.fromJson(Map<String, dynamic> json) {
    return TripItemModel(
      rideId: json['rideId'],
      routeDistanceM: (json['routeDistanceM'] as num?)?.toInt(),
      routeDurationS: (json['routeDurationS'] as num?)?.toInt(),
      code: json['code'],
      createdAt: DateTime.parse(json['createdAt']),
      fromProvince: json['fromProvince'],
      fromDistrict: json['fromDistrict'],
      fromAddress: json['fromAddress'],
      toProvince: json['toProvince'],
      toDistrict: json['toDistrict'],
      toAddress: json['toAddress'],
      price: (json['price'] as num).toDouble(),
      status: json['status'],
      cancellationReason: json['cancellationReason']?.toString(),
    );
  }
}
