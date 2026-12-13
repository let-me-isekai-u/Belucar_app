# belucar_app

[Cấu hình Meta App Events cho quảng cáo lượt cài đặt](docs/meta-app-install-ads.md)

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Thông báo trang chủ và đặt đơn

Backend cần migration 026 và `GET /api/v2/booking-controls`. Quản lý ở `/admin/dieu-hanh-dat-don`. App đọc cấu hình khi mở, quay lại trang chủ, trở lại từ nền và mỗi 30 giây khi hoạt động. Giữ thông báo đã nhận gần nhất theo máy chủ khi mất mạng. Chạm để xem nội dung dài. Backend kiểm tra lại dịch vụ khi đặt, trả `423 booking_paused` khi tạm dừng. Kiểm thử bằng `flutter test test/booking_controls_test.dart`.
