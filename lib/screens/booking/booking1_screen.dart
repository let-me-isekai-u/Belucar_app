import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../features/carrier/carrier_screens.dart';
import '../../models/booking_model.dart';
import '../../models/location_models.dart';
import 'booking2_screen.dart';
import 'booking_address_map_picker_screen.dart';
import 'booking_ui.dart';
import '../../ui/ui.dart';

class Booking1Screen extends StatefulWidget {
  final Function(int) onRideBooked;
  final VoidCallback? onTickets;

  const Booking1Screen({super.key, required this.onRideBooked, this.onTickets});

  @override
  State<Booking1Screen> createState() => _Booking1ScreenState();
}

class _Booking1ScreenState extends State<Booking1Screen> {
  final FocusNode _pickupFocusNode = FocusNode();
  final FocusNode _dropFocusNode = FocusNode();
  bool _isPickupActive = true;
  bool _isNavigatingNext = false;

  @override
  void initState() {
    super.initState();
    _pickupFocusNode.addListener(() {
      if (_pickupFocusNode.hasFocus && !_isPickupActive) {
        setState(() => _isPickupActive = true);
      }
    });
    _dropFocusNode.addListener(() {
      if (_dropFocusNode.hasFocus && _isPickupActive) {
        setState(() => _isPickupActive = false);
      }
    });
    _pickupFocusNode.addListener(_onFocusChanged);
    _dropFocusNode.addListener(_onFocusChanged);
  }

  /// Vẽ lại để cập nhật trạng thái focus (nền + viền) của ô địa chỉ.
  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _pickupFocusNode.dispose();
    _dropFocusNode.dispose();
    super.dispose();
  }

  InputDecoration _addressFieldDecoration({
    required BuildContext context,
    required String hint,
    required IconData icon,
    required Color iconColor,
    Widget? suffixIcon,
    bool focused = false,
  }) {
    OutlineInputBorder border(Color color, [double width = 1.2]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );
    return InputDecoration(
      hintText: hint,
      filled: true,
      // Ô đang nhập: nền trắng + viền navy; ô còn lại: nền xám nhạt, không viền để bớt rối.
      fillColor: focused ? Colors.white : Brand.canvas,
      hintStyle: const TextStyle(color: Brand.inkSubtle, fontWeight: FontWeight.w500),
      prefixIcon: Icon(icon, color: iconColor, size: 20),
      prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      suffixIcon: suffixIcon,
      isDense: true,
      border: border(Colors.transparent),
      enabledBorder: border(Colors.transparent),
      focusedBorder: border(Brand.navy, 1.6),
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
    );
  }

  Future<void> _pickPointOnMap(
    BuildContext context,
    BookingModel model, {
    required bool isPickup,
  }) async {
    dismissBookingKeyboard();
    model.closeAutocompleteSuggestions();

    final initialPoint = isPickup
        ? model.selectedPickupPoint
        : model.selectedDropPoint;

    final resolved = await Navigator.push<AddressResolvedLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => BookingAddressMapPickerScreen(
          title: isPickup
              ? 'Chọn điểm đón trên bản đồ'
              : 'Chọn điểm đến trên bản đồ',
          initialPoint: initialPoint,
        ),
      ),
    );

    if (resolved == null) return;

    if (isPickup) {
      model.selectPickupMapLocation(resolved);
      setState(() => _isPickupActive = true);
    } else {
      model.selectDropMapLocation(resolved);
      setState(() => _isPickupActive = false);
    }

    await _maybeAutoAdvance(model);
  }

  bool _canAutoAdvance(BookingModel model) {
    return model.hasPickupSelection &&
        model.hasDropSelection &&
        model.validateRouteSelection() == null;
  }

  Future<void> _maybeAutoAdvance(BookingModel model) async {
    if (!_canAutoAdvance(model) || _isNavigatingNext || !mounted) return;
    await _goNext(model);
  }

  Widget _buildAddressField({
    required BuildContext context,
    required BookingModel model,
    required bool isPickup,
    required FocusNode focusNode,
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    required Color iconColor,
    required bool isLoading,
    required VoidCallback onClearSelection,
  }) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      textInputAction: isPickup ? TextInputAction.next : TextInputAction.done,
      onSubmitted: (_) {
        if (isPickup) {
          _dropFocusNode.requestFocus();
        } else {
          _dropFocusNode.unfocus();
          _maybeAutoAdvance(model);
        }
      },
      onTap: () => setState(() => _isPickupActive = isPickup),
      onChanged: (value) {
        setState(() => _isPickupActive = isPickup);
        model.onAddressTextChanged(isPickup: isPickup, query: value);
      },
      onTapOutside: (_) {
        FocusManager.instance.primaryFocus?.unfocus();
      },
      style: const TextStyle(
        color: Brand.navy,
        fontWeight: FontWeight.w600,
        fontSize: 15.5,
      ),
      cursorColor: Brand.navy,
      decoration: _addressFieldDecoration(
        context: context,
        hint: hint,
        icon: icon,
        iconColor: iconColor,
        focused: focusNode.hasFocus,
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoading)
              const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (controller.text.trim().isNotEmpty)
              IconButton(
                tooltip: 'Xóa',
                onPressed: onClearSelection,
                icon: const Icon(Icons.close_rounded, color: Brand.inkMuted, size: 20),
              ),
            if ((isPickup ? model.hasPickupSelection : model.hasDropSelection))
              IconButton(
                tooltip: 'Lưu yêu thích',
                onPressed: () => model.toggleFavoriteForSelection(isPickup: isPickup),
                icon: Icon(
                  model.isCurrentSelectionFavorite(isPickup: isPickup) ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  color: Brand.navy,
                  size: 20,
                ),
              )
            else
              IconButton(
                tooltip: 'Chọn trên bản đồ',
                onPressed: () => _pickPointOnMap(context, model, isPickup: isPickup),
                icon: const Icon(Icons.map_outlined, color: Brand.navy, size: 20),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestionList(BuildContext context, BookingModel model) {
    final suggestions = _isPickupActive
        ? model.pickupSuggestions
        : model.dropSuggestions;

    if (suggestions.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 360),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: Brand.cardShadow,
      ),
      child: ListView.separated(
        physics: const BouncingScrollPhysics(),
        primary: false,
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: suggestions.length,
        separatorBuilder: (_, _) =>
            const Divider(height: 1, indent: 56, color: Brand.lineSoft),
        itemBuilder: (context, index) {
          final suggestion = suggestions[index];
          return ListTile(
            dense: true,
            onTap: () {
              if (_isPickupActive) {
                model.selectPickupSuggestion(suggestion);
                _pickupFocusNode.unfocus();
              } else {
                model.selectDropSuggestion(suggestion);
                _dropFocusNode.unfocus();
              }
              _maybeAutoAdvance(model);
            },
            minLeadingWidth: 0,
            leading: const IconTile(Icons.location_on_outlined, size: 32, radius: 10),
            title: Text(
              suggestion.primaryText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Brand.ink,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
            subtitle: suggestion.secondaryText.isEmpty
                ? null
                : Text(
                    suggestion.secondaryText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Brand.inkMuted,
                      fontSize: 12.5,
                    ),
                  ),
          );
        },
      ),
    );
  }

  Widget _buildSavedCollectionHeader({
    required BuildContext context,
    required String title,
    required IconData icon,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Brand.inkMuted),
          const SizedBox(width: 6),
          FieldLabel(title),
        ],
      ),
    );
  }

  Widget _buildRouteCard(
    BuildContext context,
    BookingSavedRoute route,
    BookingModel model,
  ) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () {
          dismissBookingKeyboard();
          model.closeAutocompleteSuggestions();
          model.applySavedRoute(route);
          _pickupFocusNode.unfocus();
          _dropFocusNode.unfocus();
          setState(() => _isPickupActive = false);
          _maybeAutoAdvance(model);
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Brand.lineSoft),
          ),
          child: Row(
            children: [
              const IconTile(Icons.route_rounded, size: 36, radius: 10),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildRoutePointLine(
                      icon: Icons.trip_origin_rounded,
                      color: Brand.navy,
                      text: route.pickup.title,
                    ),
                    const SizedBox(height: 6),
                    _buildRoutePointLine(
                      icon: Icons.location_on_rounded,
                      color: Brand.b400,
                      text: route.drop.title,
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: Brand.inkSubtle,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoutePointLine({
    required IconData icon,
    required Color color,
    required String text,
  }) {
    return Row(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Brand.ink,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSavedPlaceCard(
    BuildContext context,
    BookingSavedPlace place,
    BookingModel model, {
    required bool isFavorite,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () {
          dismissBookingKeyboard();
          model.closeAutocompleteSuggestions();
          model.applySavedPlace(place, isPickup: _isPickupActive);
          if (_isPickupActive) {
            _pickupFocusNode.unfocus();
          } else {
            _dropFocusNode.unfocus();
          }
          _maybeAutoAdvance(model);
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Brand.lineSoft),
          ),
          child: Row(
            children: [
              IconTile(
                isFavorite ? Icons.favorite_rounded : Icons.history_rounded,
                size: 36,
                radius: 10,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Brand.ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                    if (place.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        place.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Brand.inkMuted,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                onPressed: () => model.toggleFavoritePlace(place),
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  model.favoritePlaces.any(
                        (item) => item.identityKey == place.identityKey,
                      )
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: Brand.navy,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSavedCollections(BuildContext context, BookingModel model) {
    final activeText =
        (_isPickupActive
                ? model.pickupAddressController.text
                : model.dropAddressController.text)
            .trim();
    final activeSuggestions = _isPickupActive
        ? model.pickupSuggestions
        : model.dropSuggestions;
    final hasActiveSelection = _isPickupActive
        ? model.hasPickupSelection
        : model.hasDropSelection;

    if (activeSuggestions.isNotEmpty) {
      return const SizedBox.shrink();
    }

    if (activeText.isNotEmpty && !hasActiveSelection) {
      return const SizedBox.shrink();
    }

    if (model.recentRoutes.isEmpty &&
        model.favoritePlaces.isEmpty &&
        model.recentPlaces.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 32),
        child: Center(child: BookingIllustration(width: 180)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (model.recentRoutes.isNotEmpty) ...[
          _buildSavedCollectionHeader(
            context: context,
            title: 'Tuyến quen',
            icon: Icons.route_rounded,
          ),
          const SizedBox(height: 8),
          ...model.recentRoutes
              .take(3)
              .map(
                (route) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _buildRouteCard(context, route, model),
                ),
              ),
        ],
        if (model.favoritePlaces.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildSavedCollectionHeader(
            context: context,
            title: 'Yêu thích',
            icon: Icons.favorite_rounded,
          ),
          const SizedBox(height: 8),
          ...model.favoritePlaces
              .take(4)
              .map(
                (place) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _buildSavedPlaceCard(
                    context,
                    place,
                    model,
                    isFavorite: true,
                  ),
                ),
              ),
        ],
        if (model.recentPlaces.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildSavedCollectionHeader(
            context: context,
            title: 'Gần đây',
            icon: Icons.history_rounded,
          ),
          const SizedBox(height: 8),
          ...model.recentPlaces
              .take(4)
              .map(
                (place) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _buildSavedPlaceCard(
                    context,
                    place,
                    model,
                    isFavorite: false,
                  ),
                ),
              ),
        ],
      ],
    );
  }

  bool _validate(BookingModel model) {
    if (!model.hasPickupSelection) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng chọn điểm đón'),
          backgroundColor: Brand.danger,
        ),
      );
      return false;
    }

    if (!model.hasDropSelection) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng chọn điểm đến'),
          backgroundColor: Brand.danger,
        ),
      );
      return false;
    }

    final routeValidationMessage = model.validateRouteSelection();
    if (routeValidationMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(routeValidationMessage),
          backgroundColor: Brand.danger,
        ),
      );
      return false;
    }

    return true;
  }

  Future<void> _goNext(BookingModel model) async {
    if (_isNavigatingNext || !mounted) return;

    dismissBookingKeyboard();
    model.closeAutocompleteSuggestions();

    if (!_validate(model)) return;

    setState(() => _isNavigatingNext = true);
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChangeNotifierProvider.value(
            value: model,
            child: Booking2Screen(onRideBooked: widget.onRideBooked),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isNavigatingNext = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = context.watch<BookingModel>();
    final activeLoading = _isPickupActive
        ? model.loadingPickupSuggestions
        : model.loadingDropSuggestions;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Chọn địa chỉ',
          style: TextStyle(color: Brand.navy),
        ),
        centerTitle: true,
        iconTheme: IconThemeData(color: Brand.navy),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: _isNavigatingNext ? null : () => _goNext(model),
              style: TextButton.styleFrom(
                backgroundColor: Brand.b50,
                foregroundColor: Brand.navy,
                minimumSize: const Size(44, 38),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text(
                'Tiếp theo',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                ),
              ),
            ),
          ),
        ],
        // 3 lựa chọn dịch vụ: Xe ghép (luồng hiện tại) / Xe limousine / Xe khách (nhà xe đối tác).
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Row(
              children: [
                for (final (label, category) in const [
                  ('Xe ghép', null),
                  ('Xe limousine', 'LIMOUSINE'),
                  ('Xe khách', 'COACH'),
                ])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: SizedBox(width: double.infinity, child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1))),
                        selected: category == null,
                        showCheckmark: false,
                        onSelected: category == null
                            ? (_) {}
                            : (_) => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => CarrierSearchScreen(
                                    category: category,
                                    onTickets: widget.onTickets == null ? null : () {
                                      Navigator.pop(context);
                                      widget.onTickets!();
                                    },
                                  )),
                                ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      body: BookingKeyboardDismissArea(
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Brand.canvas, Brand.canvas],
            ),
          ),
          child: SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: Brand.cardShadow,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  children: [
                                    _buildAddressField(
                                      context: context,
                                      model: model,
                                      isPickup: true,
                                      focusNode: _pickupFocusNode,
                                      controller: model.pickupAddressController,
                                      hint: 'Điểm đón',
                                      icon: Icons.trip_origin_rounded,
                                      iconColor: Brand.navy,
                                      isLoading: _isPickupActive && activeLoading,
                                      onClearSelection: model.clearPickupSelection,
                                    ),
                                    const SizedBox(height: 8),
                                    _buildAddressField(
                                      context: context,
                                      model: model,
                                      isPickup: false,
                                      focusNode: _dropFocusNode,
                                      controller: model.dropAddressController,
                                      hint: 'Điểm đến',
                                      icon: Icons.place_rounded,
                                      iconColor: Brand.b400,
                                      isLoading: !_isPickupActive && activeLoading,
                                      onClearSelection: model.clearDropSelection,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                tooltip: 'Đảo chiều',
                                style: IconButton.styleFrom(
                                  backgroundColor: Brand.b50,
                                  fixedSize: const Size(44, 44),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                onPressed: () {
                                  model.swapRoutePoints();
                                  _maybeAutoAdvance(model);
                                },
                                icon: const Icon(Icons.swap_vert_rounded, color: Brand.navy),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        _buildSuggestionList(context, model),
                        if ((_isPickupActive
                                    ? model.pickupSuggestions
                                    : model.dropSuggestions)
                                .isNotEmpty ==
                            false) ...[
                          const SizedBox(height: 16),
                          _buildSavedCollections(context, model),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
