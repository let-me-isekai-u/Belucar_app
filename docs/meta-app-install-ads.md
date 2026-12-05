# Meta App Events cho Xe Đông Dương

Tích hợp dùng SDK App Events chính thức của Meta. Android dùng `facebook-core` 19.0.1 và iOS dùng `FBSDKCoreKit` 19.0.0. Cả hai nền tảng dùng mã ứng dụng Android hoặc bundle ID iOS là `com.belucar.beluga`.

## Cấu hình bản build

Lấy **App ID** và **Client Token** của Xe Đông Dương trong Meta for Developers. Thêm Android và iOS vào cùng Meta App nếu chạy quảng cáo cho cùng sản phẩm. App Events chỉ được kích hoạt khi đã cung cấp cả hai giá trị.

| Nền tảng | Giá trị trên Meta |
| --- | --- |
| Android | Tên gói `com.belucar.beluga`, lớp `com.belucar.beluga.MainActivity`, key hash của chứng chỉ ký APK do Google Play phân phối |
| iOS | Bundle ID `com.belucar.beluga`, App Store ID `6756587084` |

Đặt cấu hình Android trong `android/meta.local.properties`. Git bỏ qua tệp này. Gradle cũng chấp nhận biến môi trường hoặc Gradle properties để ghi đè cấu hình local khi build trên CI.

```properties
META_APP_ID=<App ID>
META_CLIENT_TOKEN=<Client Token>
```

Build Android bằng `flutter build appbundle --release` với phiên bản và số build cao hơn bản mới nhất trên Play Console.

Đặt cấu hình iOS trong `ios/Flutter/Meta.local.xcconfig`. Debug, Profile và Release đều đọc tệp này. Git bỏ qua tệp cấu hình.

```xcconfig
META_APP_ID = <App ID>
META_CLIENT_TOKEN = <Client Token>
```

Chạy `flutter pub get`, `cd ios && pod install`, rồi về thư mục gốc và build IPA với Xcode theo quy trình ký phát hành hiện tại.

## Kiểm tra trước khi chạy quảng cáo

1. Cài mới bản Android đã cấu hình và mở app. Trong **Meta Events Manager → Test Events**, chọn Xe Đông Dương và xác nhận sự kiện cài đặt hoặc kích hoạt app. Meta yêu cầu đăng nhập ứng dụng Facebook trên thiết bị thử để xem sự kiện của thiết bị đó trong tab này.
2. Cài mới bản iOS trên thiết bị thật. Sau hộp thoại quyền thông báo, chọn **Cho phép** trong hộp thoại App Tracking Transparency và kiểm tra sự kiện trong Meta. Kiểm thêm trường hợp từ chối và xác nhận người dùng vẫn vào app bình thường. iOS đăng ký lượt cài đặt qua SKAdNetwork với hệ điều hành, kể cả khi người dùng từ chối ATT. Meta cấu hình báo cáo SKAdNetwork cho chiến dịch iOS trong Events Manager.
3. Cập nhật khai báo **Advertising ID/Data safety** trên Play Console, **App Privacy** trên App Store Connect và chính sách quyền riêng tư phù hợp với dữ liệu SDK thực tế. Kiểm báo cáo privacy manifest trong bản archive iOS.
4. Phát hành bản cập nhật trên từng cửa hàng. Gắn Xe Đông Dương với tài khoản quảng cáo trong Meta và chọn **Quảng cáo ứng dụng → Lượt cài đặt** cùng đúng cửa hàng.

Ứng dụng dùng sự kiện mặc định của SDK cho cài đặt và kích hoạt. Cấu hình tắt phần thông tin bổ sung về màn hình và dữ liệu cải tiến sản phẩm của Meta SDK. Luồng đặt xe và đăng nhập không gọi App Events.

- [Meta App Events cho Android](https://developers.facebook.com/docs/app-events/getting-started-app-events-android/)
- [Meta App Events cho iOS](https://developers.facebook.com/docs/app-events/getting-started-app-events-ios/)
- [Google Play về Advertising ID](https://support.google.com/googleplay/android-developer/answer/6048248)
- [Apple về quyền riêng tư và ATT](https://developer.apple.com/app-store/user-privacy-and-data-use/)
