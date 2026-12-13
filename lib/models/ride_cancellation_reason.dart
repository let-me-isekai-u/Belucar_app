String? rideCancellationReasonLabel(int status, String? reason) {
  if (status != 5 || reason == null) return null;

  return switch (reason) {
    'CUSTOMER' => 'Khách hàng hủy',
    'DRIVER' => 'Tài xế hủy',
    'ADMIN' => 'Quản trị viên hủy',
    'PICKUP_EXPIRED' => 'Hệ thống hủy vì quá giờ đón',
    _ => 'Chưa xác định lý do',
  };
}
