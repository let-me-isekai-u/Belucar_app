import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/booking_model.dart';
import '../../providers/booking_controls.dart';
import '../../services/api_service.dart';
import '../../widgets/trip_insurance_option.dart';
import '../../widgets/checkout_totals.dart';
import '../../widgets/platform_voucher_picker.dart';
import 'booking_ui.dart';
import '../../ui/ui.dart';

class Booking2Screen extends StatefulWidget {
  final Function(int) onRideBooked;

  const Booking2Screen({super.key, required this.onRideBooked});

  @override
  State<Booking2Screen> createState() => _Booking2ScreenState();
}

class _Booking2ScreenState extends State<Booking2Screen> {
  final _phoneController = TextEditingController();
  final _noteController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _noteFocusNode = FocusNode();

  bool _didSeedControllers = false;
  bool _isCalculatingPrice = false;
  bool _isCreatingRide = false;
  bool _isBookingForOther = false;
  bool _didRequestInitialPrice = false;
  String? _voucherContext;
  Map<String, dynamic>? _voucher;
  String? _checkingVoucherContext;
  String _userFullName = '';
  String _userPhone = '';
  String _proxyPhoneDraft = '';

  @override
  void initState() {
    super.initState();
    _loadUserContact();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didRequestInitialPrice) return;
    _didRequestInitialPrice = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _fetchPriceIfReady(context.read<BookingModel>());
    });
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _noteController.dispose();
    _quantityController.dispose();
    _noteFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadUserContact() async {
    final prefs = await SharedPreferences.getInstance();
    var fullName = prefs.getString('fullName') ?? '';
    var phone = prefs.getString('phone') ?? '';

    if (phone.isEmpty) {
      final accessToken = prefs.getString('accessToken') ?? '';
      if (accessToken.isNotEmpty) {
        try {
          final res = await ApiService.getCustomerProfile(
            accessToken: accessToken,
          );
          if (res.statusCode == 200) {
            final data = jsonDecode(res.body) as Map<String, dynamic>;
            fullName = data['fullName']?.toString() ?? fullName;
            phone = data['phone']?.toString() ?? phone;
            await prefs.setString('fullName', fullName);
            await prefs.setString('phone', phone);
          }
        } catch (_) {
          // Keep local fallback values if profile fetch fails.
        }
      }
    }

    if (!mounted) return;

    setState(() {
      _userFullName = fullName;
      _userPhone = phone;
    });

    _applyPhoneMode();
  }

  void _seedControllers(BookingModel model) {
    if (_didSeedControllers) return;
    _didSeedControllers = true;
    _noteController.text = model.note ?? '';
    _quantityController.text = model.quantity.toString();

    _isBookingForOther = model.isBookingForOther;
    if (_isBookingForOther) {
      _proxyPhoneDraft = model.customerPhone?.trim() ?? '';
    }

    _applyPhoneMode();
  }

  void _applyPhoneMode() {
    final nextPhone = _isBookingForOther ? _proxyPhoneDraft : _userPhone;
    _phoneController.value = TextEditingValue(
      text: nextPhone,
      selection: TextSelection.collapsed(offset: nextPhone.length),
    );
  }

  void _toggleBookingForOther() {
    setState(() {
      if (_isBookingForOther) {
        _proxyPhoneDraft = _phoneController.text.trim();
      }
      _isBookingForOther = !_isBookingForOther;
      _applyPhoneMode();
    });
  }

  int? _parseQuantity() {
    final raw = _quantityController.text.trim();
    if (raw.isEmpty) return null;
    return int.tryParse(raw);
  }

  void _setQuantity(BookingModel model, int value) {
    final next = value < 1 ? 1 : value;
    model.quantity = next;
    _quantityController.value = TextEditingValue(
      text: next.toString(),
      selection: TextSelection.collapsed(offset: next.toString().length),
    );
  }

  bool _hasPriceInputs(BookingModel model) {
    return model.hasPickupSelection &&
        model.hasDropSelection &&
        model.goDate != null &&
        model.goTime != null &&
        BookingRideType.isValid(model.selectedRideType) &&
        model.validateRouteSelection() == null;
  }

  Future<void> _fetchPriceIfReady(BookingModel model) async {
    if (!_hasPriceInputs(model) ||
        model.isLoadingPrice ||
        (model.tripPrice != null && model.routePreview != null)) {
      return;
    }

    await model.fetchTripPrice();
  }

  String formatCurrency(double value) {
    final formatter = NumberFormat.currency(
      locale: 'vi_VN',
      symbol: 'đ',
      decimalDigits: 0,
    );
    return formatter.format(value);
  }


  IconData _getPaymentMethodIcon(int paymentMethod) {
    switch (paymentMethod) {
      case 2:
        return Icons.wallet_outlined;
      case 3:
        return Icons.payments_outlined;
      default:
        return Icons.account_balance_wallet_outlined;
    }
  }

  // ───────────────────────── UI helpers ─────────────────────────

  IconData _rideTypeIcon(int value) {
    switch (value) {
      case BookingRideType.passenger:
        return Icons.person_2_outlined;
      case BookingRideType.charter5Seats:
        return Icons.directions_car_outlined;
      default:
        return Icons.airport_shuttle_outlined;
    }
  }

  Widget _buildRideTypeCard(
    BuildContext context,
    BookingModel model,
    BookingRideTypeOption option,
  ) {
    final isSelected = model.selectedRideType == option.value;
    final paused = context.watch<BookingControls?>()?.rideOpen(option.value) == false;

    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: isSelected ? Brand.b50 : Colors.white,
            border: Border.all(
              color: isSelected ? Brand.navy : Brand.line,
              width: isSelected ? 1.6 : 1.2,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: paused ? null : () => model.setSelectedRideType(option.value),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _rideTypeIcon(option.value),
                      size: 22,
                      color: isSelected ? Brand.navy : Brand.inkMuted,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      paused ? '${option.label} · Tạm dừng' : option.label,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isSelected ? Brand.navy : Brand.ink,
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                        fontSize: 13,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Hàng số lượng gọn: nhãn bên trái, bộ tăng/giảm + ô nhập ở bên phải.
  Widget _buildQuantityInput(BuildContext context, BookingModel model) {
    return Row(
      children: [
        const Icon(Icons.groups_2_outlined, size: 20, color: Brand.navy),
        const SizedBox(width: 10),
        const Expanded(
          child: Text(
            'Số lượng',
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Brand.ink),
          ),
        ),
        _QuantityButton(
          icon: Icons.remove_rounded,
          onTap: () => _setQuantity(model, model.quantity - 1),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 72,
          child: Semantics(
            label: 'Số người',
            child: TextField(
            controller: _quantityController,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Brand.ink,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
            decoration: const InputDecoration(
              hintText: 'Từ 1 trở lên',
              hintStyle: TextStyle(fontSize: 11, color: Brand.inkSubtle),
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 12),
            ),
            onChanged: (value) {
              final parsed = int.tryParse(value.trim());
              if (parsed != null) {
                model.quantity = parsed;
              }
            },
          ),
          ),
        ),
        const SizedBox(width: 8),
        _QuantityButton(
          icon: Icons.add_rounded,
          onTap: () => _setQuantity(model, model.quantity + 1),
        ),
      ],
    );
  }

  Widget _buildAddressSummaryCard(BookingModel model) {
    return BrandCard(
      padding: const EdgeInsets.all(4),
      child: RouteStops(
        background: Colors.white,
        from: RouteStop(label: 'Điểm đón', title: model.pickupDisplayAddress),
        to: RouteStop(
          label: 'Điểm đến',
          title: model.dropDisplayAddress,
          trailing: IconButton(
            tooltip: 'Đổi địa chỉ',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.edit_outlined, size: 20, color: Brand.navy),
          ),
        ),
      ),
    );
  }

  Widget _buildRiderContactSection(BuildContext context) {
    return BookingSectionCard(
      step: 2,
      title: 'Thông tin người đi',
      icon: Icons.support_agent_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            decoration: BoxDecoration(
              color: Brand.canvas,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(
                  _isBookingForOther ? Icons.people_outline_rounded : Icons.person_outline_rounded,
                  color: Brand.navy,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _isBookingForOther
                        ? 'Đặt cho người khác'
                        : (_userFullName.isNotEmpty ? _userFullName : 'Người dùng BeluCar'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton.icon(
                  onPressed: _toggleBookingForOther,
                  style: TextButton.styleFrom(
                    foregroundColor: Brand.navy,
                    backgroundColor: Colors.white,
                    minimumSize: const Size(44, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: Icon(_isBookingForOther ? Icons.undo_rounded : Icons.swap_horiz_rounded, size: 18),
                  label: Text(_isBookingForOther ? 'Cho tôi' : 'Đặt hộ'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phoneController,
            readOnly: !_isBookingForOther,
            enableInteractiveSelection: _isBookingForOther,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _noteFocusNode.requestFocus(),
            scrollPadding: const EdgeInsets.only(bottom: 120),
            style: TextStyle(
              color: !_isBookingForOther ? Brand.inkMuted : Brand.ink,
              fontWeight: FontWeight.w600,
            ),
            decoration: bookingInputDecoration(
              context,
              label: _isBookingForOther ? 'Số điện thoại người đi' : 'Số điện thoại',
              hint: _isBookingForOther ? 'Nhập đúng 10 chữ số' : '09xxxxxxxx',
              icon: Icons.phone_outlined,
            ).copyWith(
              filled: true,
              fillColor: _isBookingForOther ? Colors.white : Brand.canvas,
              suffixIcon: _isBookingForOther
                  ? null
                  : const Icon(Icons.lock_outline_rounded, size: 18, color: Brand.inkSubtle),
            ),
            onChanged: _isBookingForOther ? (value) => _proxyPhoneDraft = value.trim() : null,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteController,
            focusNode: _noteFocusNode,
            minLines: 1,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => dismissBookingKeyboard(),
            scrollPadding: const EdgeInsets.only(bottom: 120),
            style: const TextStyle(color: Brand.ink),
            decoration: bookingInputDecoration(
              context,
              label: 'Ghi chú',
              hint: 'Thêm ghi chú nếu cần',
              icon: Icons.edit_note_outlined,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDate(BookingModel model) async {
    dismissBookingKeyboard();
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDate: model.goDate ?? DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: Brand.navy,
              onPrimary: Colors.white,
              onSurface: Brand.navy,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      model.setGoDate(picked);
    }
  }

  Future<void> _pickTime(BookingModel model) async {
    dismissBookingKeyboard();
    int selectedHour = model.goTime?.hour ?? TimeOfDay.now().hour;
    int selectedMinute = model.goTime?.minute ?? TimeOfDay.now().minute;

    Widget wheel({
      required int initial,
      required int count,
      required ValueChanged<int> onChanged,
    }) {
      return CupertinoPicker(
        scrollController: FixedExtentScrollController(initialItem: initial),
        itemExtent: 44,
        selectionOverlay: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: Brand.b50.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onSelectedItemChanged: onChanged,
        children: List.generate(count, (index) {
          return Center(
            child: Text(
              index.toString().padLeft(2, '0'),
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: Brand.navy,
              ),
            ),
          );
        }),
      );
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: StatefulBuilder(
            builder: (context, setDialogState) {
              return Container(
                height: 320,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(dialogContext),
                            child: const Text(
                              'Hủy',
                              style: TextStyle(color: Brand.inkMuted, fontWeight: FontWeight.w600),
                            ),
                          ),
                          const Text(
                            'Chọn giờ đón',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Brand.ink),
                          ),
                          TextButton(
                            onPressed: () {
                              model.setGoTime(TimeOfDay(hour: selectedHour, minute: selectedMinute));
                              Navigator.pop(dialogContext);
                            },
                            child: const Text(
                              'Xong',
                              style: TextStyle(color: Brand.navy, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            Expanded(
                              child: wheel(
                                initial: selectedHour,
                                count: 24,
                                onChanged: (index) => setDialogState(() => selectedHour = index),
                              ),
                            ),
                            const Text(
                              ':',
                              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Brand.navy),
                            ),
                            Expanded(
                              child: wheel(
                                initial: selectedMinute,
                                count: 60,
                                onChanged: (index) => setDialogState(() => selectedMinute = index),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildTripSection(BuildContext context, BookingModel model) {
    final rideTypeCards = BookingRideType.options
        .map((option) => _buildRideTypeCard(context, model, option))
        .expand((widget) => [widget, const SizedBox(width: 8)])
        .toList()
      ..removeLast();

    final goTime = model.goTime;

    return BookingSectionCard(
      step: 1,
      title: 'Thông tin chuyến',
      icon: Icons.directions_car_filled_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FieldLabel('Loại chuyến'),
          const SizedBox(height: 8),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rideTypeCards,
            ),
          ),
          const SizedBox(height: 16),
          const FieldLabel('Ngày giờ đón'),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: BookingPickerField(
                  label: 'Ngày đón',
                  hint: 'Chọn ngày',
                  icon: Icons.event_outlined,
                  value: model.goDate == null ? null : DateFormat('dd/MM/yyyy').format(model.goDate!),
                  onTap: () => _pickDate(model),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: BookingPickerField(
                  label: 'Giờ đón',
                  hint: 'Chọn giờ',
                  icon: Icons.access_time_rounded,
                  value: goTime == null
                      ? null
                      : '${goTime.hour.toString().padLeft(2, '0')}:${goTime.minute.toString().padLeft(2, '0')}',
                  onTap: () => _pickTime(model),
                ),
              ),
            ],
          ),
          if (model.showQuantityField) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Divider(height: 1),
            ),
            _buildQuantityInput(context, model),
          ],
        ],
      ),
    );
  }

  Widget _buildPaymentOption({
    required BookingModel model,
    required int value,
    required String title,
    required IconData icon,
    required String subtitle,
  }) {
    final isSelected = model.paymentMethod == value;

    return Semantics(
      button: true,
      selected: isSelected,
      child: SelectTile(
        selected: isSelected,
        onTap: () => model.paymentMethod = value,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            IconTile(
              icon,
              size: 36,
              radius: 10,
              bg: isSelected ? Brand.b100 : Brand.canvas,
              fg: isSelected ? Brand.navy : Brand.inkMuted,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: isSelected ? Brand.navy : Brand.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Brand.inkMuted, height: 1.35, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? Brand.navy : Colors.transparent,
                border: Border.all(color: isSelected ? Brand.navy : Brand.b300, width: 2),
              ),
              child: isSelected ? const Icon(Icons.check_rounded, size: 14, color: Colors.white) : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentSection(BookingModel model) {
    final showVoucher = model.routePreview?.platformVouchersAvailable == true;
    return BookingSectionCard(
      step: 3,
      title: 'Phương thức thanh toán',
      icon: _getPaymentMethodIcon(model.paymentMethod),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPaymentOption(
            model: model,
            value: 2,
            title: 'Thanh toán bằng ví',
            icon: Icons.wallet_outlined,
            subtitle: 'Trừ vào số dư ví',
          ),
          const SizedBox(height: 8),
          _buildPaymentOption(
            model: model,
            value: 3,
            title: 'Trả sau (tiền mặt)',
            icon: Icons.payments_outlined,
            subtitle: 'Trả khi hoàn thành chuyến',
          ),
          if (showVoucher) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Divider(height: 1),
            ),
            const Row(
              children: [
                Icon(Icons.local_offer_outlined, size: 18, color: Brand.navy),
                SizedBox(width: 8),
                Text('Ưu đãi', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 10),
            PlatformVoucherPicker(
              key: ValueKey(_voucherKey(model)),
              disabled: _isCreatingRide,
              preview: (code, id) => _quoteVoucher(model, code, id),
              onBusy: (busy) => setState(() => _checkingVoucherContext = busy ? _voucherKey(model) : null),
              onChange: (value) => setState(() {
                _voucherContext = _voucherKey(model);
                _voucher = value;
              }),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPriceRow(
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Brand.inkMuted, fontWeight: FontWeight.w500, fontSize: 14),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: valueColor ?? Brand.ink,
              fontWeight: FontWeight.w700,
              fontSize: 14.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPriceSection(BookingModel model, Map<String, dynamic>? voucher, num? payable) {
    final tripPrice = model.tripPrice;
    return BookingSectionCard(
      title: 'Chi tiết giá',
      icon: Icons.receipt_long_outlined,
      child: model.isLoadingPrice
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            )
          : tripPrice != null
              ? Column(
                  children: [
                    _buildPriceRow('Giá cước gốc', formatCurrency(model.basePrice ?? 0)),
                    if (model.surcharge != 0)
                      _buildPriceRow(
                        'Phụ phí ngày lễ',
                        formatCurrency(model.surcharge),
                        valueColor: Brand.warning,
                      ),
                    if (model.showQuantityField) _buildPriceRow('Số lượng tính giá', 'x${model.quantity}'),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Divider(height: 1),
                    ),
                    CheckoutTotals(
                      gross: ((voucher?['gross'] as num?) ?? tripPrice) + model.discount,
                      discount: model.discount + ((voucher?['discount'] as num?) ?? 0),
                      payable: payable!,
                    ),
                  ],
                )
              : BookingInfoBanner(
                  text: model.priceErrorMessage ?? 'Chọn đủ điểm đón, điểm đến và giờ để xem giá.',
                  icon: Icons.info_outline,
                  color: Brand.warning,
                ),
    );
  }


  bool _validate(BookingModel model) {
    final phoneError = BookingModel.bookingPhoneError(
      _phoneController.text,
      forOther: _isBookingForOther,
    );
    if (phoneError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(phoneError),
          backgroundColor: Brand.danger,
        ),
      );
      return false;
    }

    if (model.showQuantityField) {
      final q = _parseQuantity();
      if (q == null || q < 1) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Số lượng người phải từ 1 trở lên'),
            backgroundColor: Brand.danger,
          ),
        );
        return false;
      }
      model.quantity = q;
    }

    if (model.goDate == null || model.goTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng chọn ngày giờ đón'),
          backgroundColor: Brand.danger,
        ),
      );
      return false;
    }

    return true;
  }

  Future<void> _handleCreateRide(BookingModel model) async {
    if (_isCalculatingPrice || _isCreatingRide || model.isLoadingPrice || _checkingVoucherContext == _voucherKey(model)) return;
    dismissBookingKeyboard();

    if (!_validate(model)) return;

    model.customerPhone = _phoneController.text.trim();
    model.isBookingForOther = _isBookingForOther;
    model.note = _noteController.text.trim();

    if (model.tripPrice == null || model.routePreview == null) {
      setState(() => _isCalculatingPrice = true);
      try {
        await model.fetchTripPrice();
      } finally {
        if (mounted) {
          setState(() => _isCalculatingPrice = false);
        }
      }
    }

    if (!mounted) return;

    if (model.tripPrice == null || model.routePreview == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            model.priceErrorMessage ??
                'Không thể tính giá. Vui lòng kiểm tra lại thông tin.',
          ),
          backgroundColor: Brand.danger,
        ),
      );
      return;
    }

    setState(() => _isCreatingRide = true);

    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final accessToken = prefs.getString('accessToken');

    if (accessToken == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Bạn chưa đăng nhập')));
      setState(() => _isCreatingRide = false);
      return;
    }

    try {
      final result = await model.createRide(accessToken,
        platformVoucherQuote: _selectedVoucher(model)?['token'] as String?);

      if (result['success'] == true) {
        if (!mounted) return;
        Navigator.of(context).popUntil((route) => route.isFirst);
        widget.onRideBooked(2);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    model.paymentMethod == 2
                        ? 'Đặt chuyến thành công. Thanh toán bằng ví đã được chọn.'
                        : 'Đặt chuyến thành công. Bạn sẽ thanh toán khi hoàn thành chuyến đi.',
                  ),
                ),
              ],
            ),
            backgroundColor: Brand.success,
            duration: const Duration(seconds: 4),
          ),
        );
      } else {
        final errorMsg = result['message'] ?? 'Đặt chuyến thất bại';
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMsg), backgroundColor: Brand.danger),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi: $e'), backgroundColor: Brand.danger),
      );
    } finally {
      if (mounted) {
        setState(() => _isCreatingRide = false);
      }
    }
  }

  String _voucherKey(BookingModel model) => [
    model.selectedPickupPoint?.identityKey, model.selectedDropPoint?.identityKey,
    model.buildPickupIso(), model.selectedRideType, model.normalizedQuantity, model.paymentMethod,
  ].join('|');

  Map<String, dynamic>? _selectedVoucher(BookingModel model) =>
      _voucherContext == _voucherKey(model) ? _voucher : null;

  Future<Map<String, dynamic>> _quoteVoucher(BookingModel model, String code, int? replacementId) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('accessToken');
    if (token == null || token.isEmpty) throw 'Vui lòng đăng nhập để dùng ưu đãi.';
    return ApiService.quoteRideVoucher(accessToken: token, from: model.selectedPickupPoint!, to: model.selectedDropPoint!,
      type: model.selectedRideType, pickupTime: model.buildPickupIso()!, paymentMethod: model.paymentMethod,
      quantity: model.normalizedQuantity, code: code, replacementId: replacementId);
  }

  @override
  Widget build(BuildContext context) {
    final model = context.watch<BookingModel>();
    final controls = context.watch<BookingControls?>();
    final paused = controls?.rideOpen(model.selectedRideType) == false;
    final showQuantityField = model.showQuantityField;
    final voucher = _selectedVoucher(model);
    final payable = (voucher?['payable'] as num?) ?? model.tripPrice;
    final isBusy = _isCalculatingPrice ||
        _isCreatingRide ||
        model.isLoadingPrice ||
        _checkingVoucherContext == _voucherKey(model);

    _seedControllers(model);

    if (showQuantityField &&
        _quantityController.text != model.quantity.toString()) {
      _quantityController.value = TextEditingValue(
        text: model.quantity.toString(),
        selection: TextSelection.collapsed(
          offset: model.quantity.toString().length,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Đặt xe'),
        centerTitle: true,
      ),
      body: BookingKeyboardDismissArea(
        child: BookingFlowBackground(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildAddressSummaryCard(model),
                const SizedBox(height: 12),
                _buildTripSection(context, model),
                if (paused) InfoBanner(controls!.pauseMessage, tone: Tone.warning),
                const SizedBox(height: 12),
                _buildRiderContactSection(context),
                const SizedBox(height: 12),
                if (kShowTripInsurance) ...[
                  const TripInsuranceOption(),
                  const SizedBox(height: 12),
                ],
                _buildPaymentSection(model),
                const SizedBox(height: 12),
                _buildPriceSection(model, voucher, payable),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: BookingBottomActionBar(
        hideWhenKeyboardOpen: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tổng thanh toán',
                      style: TextStyle(
                        color: Brand.inkMuted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        payable != null ? formatCurrency(payable.toDouble()) : '--',
                        maxLines: 1,
                        style: const TextStyle(
                          color: Brand.navy,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: isBusy ? null : Brand.ctaShadow,
                  ),
                  child: ElevatedButton(
                    onPressed: isBusy || paused ? null : () => _handleCreateRide(model),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 54),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: _isCalculatingPrice || _isCreatingRide
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('Đặt xe'),
                              SizedBox(width: 6),
                              Icon(Icons.arrow_forward_rounded, size: 20),
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuantityButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _QuantityButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Brand.b50,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: Brand.navy, size: 22),
        ),
      ),
    );
  }
}
