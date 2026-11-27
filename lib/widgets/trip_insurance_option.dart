import 'package:flutter/material.dart';

import '../ui/ui.dart';

/// Owner yêu cầu tạm ẩn "Bảo hiểm chuyến đi" ở xe ghép, xe khách và limousine.
/// Module được giữ nguyên; đặt `true` để hiển thị lại. Tuỳ chọn này chỉ là trạng thái
/// cục bộ, không gửi vào payload đặt xe và không ảnh hưởng tổng tiền.
const bool kShowTripInsurance = false;

class TripInsuranceOption extends StatefulWidget {
  const TripInsuranceOption({super.key});

  @override
  State<TripInsuranceOption> createState() => _TripInsuranceOptionState();
}

class _TripInsuranceOptionState extends State<TripInsuranceOption> {
  bool _selected = false;

  @override
  Widget build(BuildContext context) {
    return BrandCard(
      padding: EdgeInsets.zero,
      child: CheckboxListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        secondary: const IconTile(Icons.shield_outlined),
        title: const Text(
          'Bảo hiểm chuyến đi',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        value: _selected,
        onChanged: (value) => setState(() => _selected = value ?? false),
      ),
    );
  }
}
