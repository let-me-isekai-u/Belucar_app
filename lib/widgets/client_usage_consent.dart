import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/client_usage.dart';
import '../ui/ui.dart';

const usagePrivacy =
    'Nếu bạn đồng ý, ứng dụng gửi loại thiết bị, hãng sản xuất, mẫu máy, hệ điều hành, phiên bản hệ điều hành và phiên bản ứng dụng. Máy chủ ghi thời điểm bạn sử dụng dịch vụ. Khi dùng web, thông tin có thể gồm trình duyệt. Dữ liệu gắn với tài khoản để thống kê nội bộ và cải thiện dịch vụ. Chúng tôi không dùng các thông tin này để định danh duy nhất máy, theo dõi bạn trên nền tảng khác hoặc bán cho bên quảng cáo.';
const usageRetention =
    'Nhật ký theo ngày được lưu tối đa 365 ngày. Bản tổng hợp được xóa sau 365 ngày không hoạt động. Khi xóa tài khoản, cả hai loại dữ liệu này sẽ được xóa. Bạn có thể từ chối mà vẫn sử dụng dịch vụ và đổi lựa chọn tại Tài khoản → Cài đặt → Quyền riêng tư.';

class ClientUsagePrompt extends StatelessWidget {
  const ClientUsagePrompt({super.key});
  @override
  Widget build(BuildContext context) {
    final usage = context.watch<ClientUsage?>();
    if (usage == null || !usage.needsChoice) return const SizedBox.shrink();
    return Material(
      color: Brand.canvas,
      child: ListTile(
        dense: true,
        leading: const Icon(Icons.privacy_tip_outlined, color: Brand.navy),
        title: const Text('Chia sẻ thông tin thiết bị để cải thiện dịch vụ?'),
        subtitle: const Text('Tùy chọn · Chưa chia sẻ'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => showUsageConsent(context),
      ),
    );
  }
}

Future<void> showUsageConsent(BuildContext context) async {
  final usage = context.read<ClientUsage?>();
  if (usage == null) return;
  if (!usage.ready) await usage.sync();
  if (!context.mounted) return;
  final choice = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      title: const Text('Quyền riêng tư'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            !usage.ready
                ? 'Chưa đọc được phiên đăng nhập. Hãy thử lại sau.'
                : usage.enabled
                ? 'Đang chia sẻ trên máy này'
                : 'Chưa chia sẻ trên máy này',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          const Text(usagePrivacy),
          const SizedBox(height: 12),
          const Text(usageRetention),
          const SizedBox(height: 12),
          const Text(
            'Lựa chọn chỉ áp dụng cho tài khoản này trên máy này. Khi tắt, ứng dụng ngừng gửi dữ liệu mới.',
          ),
        ],
      ),
      actions: [
        if (!usage.ready)
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Đóng'),
          ),
        if (usage.ready)
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(usage.enabled ? 'Ngừng chia sẻ' : 'Từ chối'),
          ),
        if (usage.ready)
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(usage.enabled ? 'Tiếp tục chia sẻ' : 'Đồng ý'),
          ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  final saved = await usage.choose(choice);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        saved
            ? (choice ? 'Đã bật chia sẻ thống kê' : 'Đã tắt chia sẻ thống kê')
            : 'Chưa lưu được lựa chọn. Vui lòng thử lại.',
      ),
    ),
  );
}
