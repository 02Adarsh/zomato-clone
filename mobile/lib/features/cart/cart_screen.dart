import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_image.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/veg_badge.dart';
import '../../data/models/cart.dart';
import '../../data/models/catalog.dart';
import '../../data/models/promo.dart';
import '../../data/repositories/cart_repository.dart';
import '../../data/repositories/restaurant_repository.dart';
import '../../state/auth_provider.dart';
import '../../state/cart_provider.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartSkeleton extends StatelessWidget {
  const _CartSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget box(double h, {double? w, EdgeInsets? m}) => Container(
          height: h,
          width: w,
          margin: m ?? const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
        );
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            children: [
              SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
              ),
              SizedBox(width: 8),
              Text('Loading your cart…',
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF6B6B6B))),
            ],
          ),
        ),
        box(64),
        box(96),
        for (var i = 0; i < 3; i++) box(72),
        box(140),
      ],
    );
  }
}

class _CartScreenState extends State<CartScreen> {
  final _couponController = TextEditingController();
  final _instructionsController = TextEditingController();
  bool _applyingCoupon = false;
  bool _firstLoadDone = false;
  List<MenuItem> _suggestions = [];
  String? _suggestLoadedFor;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final cart = context.read<CartProvider>();
      // Never spin forever: after 7s the screen shows the retry UI instead of
      // an empty-looking page (this was the "blank cart" report).
      Future.any([
        cart.load(),
        Future<void>.delayed(const Duration(seconds: 7)),
      ]).whenComplete(() {
        if (!mounted) return;
        setState(() => _firstLoadDone = true);
        if (cart.cart.restaurantSlug != null) _loadSuggestions(cart.cart.restaurantSlug);
      });
      _instructionsController.text = cart.cart.instructions;
    });
  }

  @override
  void dispose() {
    _couponController.dispose();
    _instructionsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cartProvider = context.watch<CartProvider>();
    final cart = cartProvider.cart;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Your cart'),
            if (cart.restaurantName != null)
              Text(
                cart.restaurantName!,
                style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
              ),
          ],
        ),
        actions: [
          if (cart.hasItems)
            TextButton(
              onPressed: () async {
                final confirmed = await _confirmClear();
                if (confirmed == true) await context.read<CartProvider>().clear();
              },
              child: const Text('Clear', style: TextStyle(color: AppColors.primary)),
            ),
        ],
      ),
      body: (!_firstLoadDone && cart.isEmpty)
          ? const _CartSkeleton()
          : cart.isEmpty
              ? ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const SizedBox(height: 40),
                    EmptyState(
                      emoji: '🛒',
                      title: 'Your cart is empty',
                      message: cartProvider.error != null
                          ? 'We could not reach the kitchen server. '
                              'Check that the backend is running and your tunnel is on '
                              '(${cartProvider.error})'
                          : 'Add items from a restaurant to get started.',
                      actionLabel: 'Browse restaurants',
                      onAction: () => context.go('/home'),
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: TextButton.icon(
                        onPressed: () async {
                          setState(() => _firstLoadDone = false);
                          await context.read<CartProvider>().load();
                          if (mounted) setState(() => _firstLoadDone = true);
                        },
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Reload cart'),
                      ),
                    ),
                  ],
                )
              : RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () => context.read<CartProvider>().load(),
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 170),
                    children: [
                      _maybeLoadSuggestions(cart),
                      if (cart.totals.savings > 0) _savingsStrip(cart),
                      _deliveryStrip(cart),
                      _specialOfferCard(cart),
                      const SizedBox(height: 10),
                      _itemsCard(cart),
                      _completeMealRail(),
                      _nextOrderOfferCard(cart),
                      _limitedTimeStrip(cart),
                      const SizedBox(height: 10),
                      _instructionsCard(cart),
                      const SizedBox(height: 10),
                      _couponCard(cart),
                      const SizedBox(height: 10),
                      _tipCard(cart),
                      const SizedBox(height: 10),
                      _billCard(cart),
                      const SizedBox(height: 10),
                      if (cart.totals.amountToFreeDelivery > 0)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            children: [
                              const Icon(Icons.delivery_dining, size: 15, color: AppColors.success),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Add ${Formatters.money(cart.totals.amountToFreeDelivery)} more for free delivery',
                                  style: const TextStyle(fontSize: 11.5, color: AppColors.success),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
      bottomNavigationBar: cart.isEmpty ? null : _checkoutBar(cart),
    );
  }

  Widget _itemsCard(Cart cart) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Column(
        children: [
          for (var i = 0; i < cart.items.length; i++) ...[
            _CartLineTile(
              line: cart.items[i],
              onIncrement: () => context.read<CartProvider>().incrementLine(cart.items[i]),
              onDecrement: () => context.read<CartProvider>().decrementLine(cart.items[i]),
            ),
            if (i != cart.items.length - 1) const Divider(height: 1),
          ],
        ],
      ),
    );
  }

  Widget _instructionsCard(Cart cart) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.edit_note, size: 17, color: AppColors.textSecondary),
              SizedBox(width: 6),
              Text('Cooking / delivery instructions',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _instructionsController,
            maxLines: 2,
            maxLength: 200,
            decoration: const InputDecoration(
              hintText: 'e.g. Make it less spicy, ring the bell twice',
              counterText: '',
            ),
            onSubmitted: (value) => context.read<CartProvider>().setInstructions(value),
            onTapOutside: (_) => context.read<CartProvider>().setInstructions(_instructionsController.text),
          ),
        ],
      ),
    );
  }

  Widget _couponCard(Cart cart) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.local_offer_outlined, size: 16, color: AppColors.primary),
              SizedBox(width: 6),
              Text('Apply a coupon', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 10),
          if (cart.couponCode != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, size: 16, color: AppColors.success),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${cart.couponCode} applied · saved ${Formatters.money(cart.totals.discount)}',
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.success),
                    ),
                  ),
                  InkWell(
                    onTap: () => context.read<CartProvider>().removeCoupon(),
                    child: const Text('REMOVE',
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary)),
                  ),
                ],
              ),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: TextField(
                      controller: _couponController,
                      textCapitalization: TextCapitalization.characters,
                      textAlignVertical: TextAlignVertical.center,
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: 0.5),
                      decoration: InputDecoration(
                        hintText: 'Enter coupon code',
                        hintStyle: const TextStyle(fontSize: 12.5, letterSpacing: 0),
                        isDense: true,
                        filled: true,
                        fillColor: AppColors.canvas,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        prefixIcon: const Icon(Icons.local_offer_outlined,
                            size: 16, color: AppColors.textTertiary),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9),
                          borderSide: const BorderSide(color: AppColors.divider),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9),
                          borderSide: const BorderSide(color: AppColors.divider),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9),
                          borderSide: const BorderSide(color: AppColors.primary),
                        ),
                      ),
                      onSubmitted: _applyCoupon,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 46,
                  child: AppButton(
                    label: 'Apply',
                    expanded: false,
                    loading: _applyingCoupon,
                    onPressed: () => _applyCoupon(_couponController.text),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 10),
          _availableCoupons(cart),
        ],
      ),
    );
  }

  Widget _availableCoupons(Cart cart) {
    return FutureBuilder<List<Coupon>>(
      future: CartRepository().availableCoupons(restaurantId: cart.restaurantId),
      builder: (context, snapshot) {
        final coupons = snapshot.data ?? [];
        if (coupons.isEmpty) return const SizedBox.shrink();
        return SizedBox(
          height: 62,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: coupons.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final coupon = coupons[index];
              return InkWell(
                onTap: () {
                  _couponController.text = coupon.code;
                  _applyCoupon(coupon.code);
                },
                child: Container(
                  width: 168,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.divider),
                    color: AppColors.canvas,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(coupon.headline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                      const Spacer(),
                      Text(coupon.code,
                          style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5)),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _tipCard(Cart cart) {
    final tips = [0.0, 20.0, 30.0, 50.0];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Tip your delivery partner',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          const Text('100% of the tip goes to the rider',
              style: TextStyle(fontSize: 11, color: AppColors.textTertiary)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: tips
                .map(
                  (tip) => ChoiceChip(
                      label: Text(tip == 0 ? 'No tip' : Formatters.money(tip),
                          style: const TextStyle(fontSize: 12)),
                      selected: cart.tip == tip,
                      onSelected: (_) => context.read<CartProvider>().setTip(tip),
                    ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _billCard(Cart cart) {
    final totals = cart.totals;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Bill details', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          BillRow(
            label: 'Item total',
            value: totals.subtotal,
          ),
          BillRow(
            label: 'Delivery fee',
            value: totals.deliveryFee,
            free: totals.deliveryFee == 0,
            strike: totals.deliveryFee == 0,
          ),
          BillRow(label: 'Packaging charge', value: totals.packaging),
          BillRow(label: 'GST & restaurant charges', value: totals.tax),
          BillRow(label: 'Platform fee', value: totals.platformFee),
          if (totals.discount > 0)
            BillRow(
              label: 'Coupon discount',
              value: -totals.discount,
              note: cart.couponCode,
            ),
          if (totals.tip > 0) BillRow(label: 'Rider tip', value: totals.tip),
          const Divider(height: 20),
          BillRow(label: 'To pay', value: totals.total, emphasize: true),
          if (totals.savings > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'You are saving ${Formatters.money(totals.savings)} on this order 🎉',
                style: const TextStyle(
                    fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.success),
              ),
            ),
        ],
      ),
    );
  }

  Widget _checkoutBar(Cart cart) {
    final auth = context.watch<AuthProvider>();
    final walletBalance = auth.wallet?.balance ?? auth.user?.walletBalance ?? 0;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      'Zomato Money Balance: ${Formatters.money(walletBalance)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                    ),
                  ),
                  const Text(' • ', style: TextStyle(color: AppColors.textTertiary)),
                  GestureDetector(
                    onTap: () => context.push('/wallet'),
                    child: const Text('Add money',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            SizedBox(
              height: 66,
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => context.push(
                        '/payment-methods?total=${Uri.encodeComponent(Formatters.money(cart.totals.total))}',
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(left: 14, right: 6),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.credit_card,
                                    size: 12, color: AppColors.textSecondary),
                                const SizedBox(width: 4),
                                Text('PAY USING',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 9.5,
                                        letterSpacing: 0.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textSecondary)),
                                const Icon(Icons.arrow_drop_up,
                                    size: 15, color: AppColors.textSecondary),
                              ],
                            ),
                            const SizedBox(height: 2),
                            const Text('Pay on delivery',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                            Text('Use cash or ask for QR',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style:
                                    const TextStyle(fontSize: 10, color: AppColors.textTertiary)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
                    child: SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          minimumSize: const Size(0, 52),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        onPressed: () {
                          if (cart.subtotal < cart.restaurantMinOrder) {
                            AppSnack.show(
                              context,
                              'Minimum order is ${Formatters.money(cart.restaurantMinOrder)}. '
                              'Add ${Formatters.money(cart.restaurantMinOrder - cart.subtotal)} more.',
                              error: true,
                            );
                            return;
                          }
                          context.push('/checkout');
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(Formatters.money(cart.totals.total),
                                    style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white)),
                                const Text('TOTAL',
                                    style: TextStyle(
                                        fontSize: 8,
                                        letterSpacing: 0.5,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white70)),
                              ],
                            ),
                            const SizedBox(width: 10),
                            const Text('Place Order',
                                style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white)),
                            const Icon(Icons.arrow_right, color: Colors.white, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Zero-size helper so the suggestion fetch can be kicked off from build
  /// (the cart may still be loading when initState runs).
  Widget _maybeLoadSuggestions(Cart cart) {
    final slug = cart.restaurantSlug;
    if (slug != null && slug != _suggestLoadedFor) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadSuggestions(slug);
      });
    }
    return const SizedBox.shrink();
  }

  /// "Complete your meal with" — other dishes from the same restaurant.
  Future<void> _loadSuggestions(String? slug) async {
    if (slug == null || slug == _suggestLoadedFor) return;
    _suggestLoadedFor = slug;
    try {
      final restaurant = await RestaurantRepository().detail(slug);
      final ids = context.read<CartProvider>().cart.items
          .map((e) => e.menuItemId)
          .whereType<int>()
          .toSet();
      final items = <MenuItem>[];
      for (final category in restaurant.menu) {
        for (final item in category.items) {
          if (!ids.contains(item.id) && item.isAvailable) items.add(item);
        }
      }
      if (!mounted) return;
      setState(() => _suggestions = items.take(8).toList());
    } catch (_) {}
  }

  /// Zomato's cart header: restaurant + delivery promise + address.
  Widget _deliveryStrip(Cart cart) {
    final address = context.watch<AuthProvider>().selectedAddress;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${cart.restaurantName ?? 'Your order'}',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Text('25–30 mins to ',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                    Text(address?.title ?? 'Home',
                        style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary)),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '·  ${address?.subtitle ?? 'Set your delivery address'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Icon(Icons.ios_share, size: 18, color: AppColors.textSecondary),
        ],
      ),
    );
  }

  /// The peach "special offer" card at the top of Zomato's cart.
  /// Blue "You saved ₹X on this order" strip at the very top of the cart.
  Widget _savingsStrip(Cart cart) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      color: const Color(0xFFEAF1FE),
      child: Row(
        children: [
          const Text('🥳', style: TextStyle(fontSize: 15)),
          const SizedBox(width: 8),
          Text(
            'You saved ${Formatters.money(cart.totals.savings)} on this order',
            style: const TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1C63D5)),
          ),
        ],
      ),
    );
  }

  /// Zomato's "Special offer for your next order" post-delivery coupon card.
  Widget _nextOrderOfferCard(Cart cart) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4F1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Special offer for your next order',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              ),
              const Text('🎁', style: TextStyle(fontSize: 18)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('🎟️', style: TextStyle(fontSize: 26)),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Get ₹75 OFF above ₹350',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    SizedBox(height: 3),
                    Text('Get the coupon post delivery, valid for 7 days',
                        style: TextStyle(fontSize: 11.5, color: Color(0xFF1C63D5), height: 1.3)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppColors.primary),
                    ),
                    child: const Row(
                      children: [
                        Text('ADDED',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary)),
                        SizedBox(width: 4),
                        Icon(Icons.close, size: 12, color: AppColors.primary),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Row(
                    children: [
                      Text('₹75',
                          style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF9A9A9A),
                              decoration: TextDecoration.lineThrough)),
                      SizedBox(width: 4),
                      Text('FREE',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF1C63D5))),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Green "Extra ₹20 OFF applied — valid for 5 mins" urgency strip.
  Widget _limitedTimeStrip(Cart cart) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFEDF7F0),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle, size: 18, color: Color(0xFF1F8A46)),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Extra ₹20 OFF applied!',
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF1F8A46))),
                SizedBox(height: 2),
                Text('Limited time offer, only for you',
                    style: TextStyle(fontSize: 11.5, color: Color(0xFF4A4A4A))),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF1C63D5)),
            ),
            child: const Column(
              children: [
                Text('VALID FOR',
                    style: TextStyle(fontSize: 8, letterSpacing: 0.5, color: Color(0xFF1C63D5))),
                Text('5 mins',
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF1C63D5))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _specialOfferCard(Cart cart) {
    final code = cart.couponCode;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFF3EC), Color(0xFFFDE9E0)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Special offer from ${cart.restaurantName ?? 'Zomato'}',
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                ),
              ),
              const Text('🎁', style: TextStyle(fontSize: 18)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFFF06B3F),
                  shape: BoxShape.circle,
                ),
                child: const Text('%', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      code == null ? 'Up to 50% OFF with coupons' : 'Coupon $code applied',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      code == null
                          ? 'Claim this offer before you place the order'
                          : 'You save ${Formatters.money(cart.totals.discount)} on this order',
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF1C63D5), height: 1.3),
                    ),
                  ],
                ),
              ),
              if (code == null)
                OutlinedButton(
                  onPressed: () => _openCoupons(),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.primary),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    minimumSize: const Size(0, 34),
                  ),
                  child: const Text('APPLY',
                      style: TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.primary)),
                )
              else
                GestureDetector(
                  onTap: () => context.read<CartProvider>().removeCoupon(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppColors.primary),
                    ),
                    child: Row(
                      children: const [
                        Text('APPLIED',
                            style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                color: AppColors.primary)),
                        SizedBox(width: 4),
                        Icon(Icons.close, size: 12, color: AppColors.primary),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (code == null)
            const Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('FREE',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF1C63D5))),
              ),
            ),
        ],
      ),
    );
  }

  void _openCoupons() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetContext).size.height * 0.7),
          child: FutureBuilder<List<Coupon>>(
            future: CartRepository().availableCoupons(),
            builder: (context, snapshot) {
              final coupons = snapshot.data ?? const <Coupon>[];
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Available coupons',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: coupons.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        final coupon = coupons[index];
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.divider),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(coupon.headline.isEmpty ? coupon.title : coupon.headline,
                                        style: const TextStyle(
                                            fontSize: 12.5, fontWeight: FontWeight.w800)),
                                    const SizedBox(height: 2),
                                    Text('${coupon.code} · ${coupon.title}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 11, color: AppColors.textSecondary)),
                                  ],
                                ),
                              ),
                              OutlinedButton(
                                onPressed: () {
                                  Navigator.pop(sheetContext);
                                  _applyCoupon(coupon.code);
                                },
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(color: AppColors.primary),
                                  minimumSize: const Size(0, 32),
                                ),
                                child: const Text('APPLY',
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primary)),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// "Complete your meal with" rail — Zomato shows add-ons from the same menu.
  Widget _completeMealRail() {
    if (_suggestions.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.only(top: 12, bottom: 6),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(Icons.grid_view_rounded, size: 15, color: AppColors.textSecondary),
                SizedBox(width: 8),
                Text('Complete your meal with',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 156,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: _suggestions.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final item = _suggestions[index];
                return SizedBox(
                  width: 132,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: SizedBox(
                              height: 92,
                              width: 132,
                              child: AppImage(url: item.image, label: item.name),
                            ),
                          ),
                          Positioned(
                            top: 6,
                            left: 6,
                            child: VegBadge(isVeg: item.isVeg, size: 12),
                          ),
                          Positioned(
                            right: 6,
                            bottom: 6,
                            child: GestureDetector(
                              onTap: () async {
                                await context.read<CartProvider>().addItem(menuItemId: item.id);
                                if (!mounted) return;
                                setState(() {
                                  _suggestions = _suggestions.where((e) => e.id != item.id).toList();
                                });
                                AppSnack.show(context, '${item.name} added');
                              },
                              child: Container(
                                width: 26,
                                height: 26,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(color: AppColors.primary),
                                ),
                                child: const Icon(Icons.add, size: 16, color: AppColors.primary),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.25)),
                      Text(Formatters.money(item.price),
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _applyCoupon(String code) async {
    if (code.trim().isEmpty) return;
    setState(() => _applyingCoupon = true);
    final error = await context.read<CartProvider>().applyCoupon(code.trim().toUpperCase());
    if (!mounted) return;
    setState(() => _applyingCoupon = false);
    if (error == null) {
      AppSnack.show(context, 'Coupon applied 🎉');
    } else {
      AppSnack.show(context, error, error: true);
    }
  }

  Future<bool?> _confirmClear() => showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Clear cart?'),
          content: const Text('All items will be removed from your cart.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Clear')),
          ],
        ),
      );
}

/// Small helper used by the checkout screen for the item summary.
class CartItemSummary extends StatelessWidget {
  const CartItemSummary({super.key, required this.line});

  final CartLine line;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        AppImage(url: line.image, width: 34, height: 34, borderRadius: 6, label: line.name),
        const SizedBox(width: 8),
        Expanded(
          child: Text('${line.quantity} × ${line.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5)),
        ),
        Text(Formatters.money(line.lineTotal), style: const TextStyle(fontSize: 12.5)),
      ],
    );
  }
}

/// One cart line: photo, name, price and an inline quantity stepper.
/// Kept as its own widget so a single line can rebuild independently.
class _CartLineTile extends StatelessWidget {
  const _CartLineTile({
    required this.line,
    required this.onIncrement,
    required this.onDecrement,
  });

  final CartLine line;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  @override
  Widget build(BuildContext context) {
    final options = [line.variantName, ...line.addonNames]
        .where((e) => e.isNotEmpty)
        .join(' · ');
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(offset: Offset(0, 8 * (1 - value)), child: child),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppImage(
              url: line.image,
              width: 54,
              height: 54,
              borderRadius: 8,
              label: line.name,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      VegBadge(isVeg: line.isVeg),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          line.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  if (options.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(options,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: AppColors.textTertiary)),
                    ),
                  const SizedBox(height: 4),
                  Text(Formatters.money(line.lineTotal),
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 92,
              child: QuantityStepper(
                quantity: line.quantity,
                compact: true,
                onIncrement: onIncrement,
                onDecrement: onDecrement,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
