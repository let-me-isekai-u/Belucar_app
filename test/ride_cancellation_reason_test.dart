
import 'package:belucar_app/models/trip_detail_model.dart';
import 'package:belucar_app/models/trip_item_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final trip = <String, dynamic>{
    'id': 1,
    'rideId': 1,
    'code': 'FIXTURE',
    'type': 1,
    'status': 5,
    'createdAt': '2026-12-11T12:00:00',
    'pickupTime': '2026-12-11T13:00:00',
    'fromProvince': 'Hà Nội',
    'fromDistrict': 'Từ Liêm',
    'fromAddress': 'A',
    'toProvince': 'Phú Thọ',
    'toDistrict': 'Xuân Lũng',
    'toAddress': 'B',
    'price': 100,
    'finnalPrice': 100,
    'discount': 0,
    'surcharge': 0,
  };

  test('trip history and detail decode a reason without requiring the field', () {
    expect(TripItemModel.fromJson(trip).cancellationReasonLabel, isNull);
    expect(TripDetailModel.fromJson(trip).cancellationReasonLabel, isNull);
    final cancelled = {...trip, 'cancellationReason': 'CUSTOMER'};
    expect(TripItemModel.fromJson(cancelled).cancellationReasonLabel,
        'Khách hàng hủy');
    expect(TripDetailModel.fromJson(cancelled).cancellationReasonLabel,
        'Khách hàng hủy');
    expect(TripItemModel.fromJson({...cancelled, 'status': 4}).cancellationReasonLabel, isNull);
  });
}
