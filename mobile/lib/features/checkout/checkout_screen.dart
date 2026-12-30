import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/cart.dart';
import '../../data/models/user.dart';
import '../../state/auth_provider.dart';
import '../../state/cart_provider.dart';
import '../../state/order_provider.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  static const _methods = [
    {'key': 'cod', 'label': 'Cash on Delivery', 'icon': Icons.payments_outlined, 'note': 'Pay when it arrives'},
    {'key': 'upi', 'label': 'UPI', 'icon': Icons.qr_code_2, 'note': 'GPay, PhonePe, Paytm'},
    {'key': 'card', 'label': 'Credit / Debit card', 'icon': Icons.credit_card, 'note': 'Visa, Mastercard, Rupay'},
    {'key': 'netbanking', 'label': 'Net banking', 'icon': Icons.account_balance_outlined, 'note': 'All major banks'},
    {'key': 'wallet', 'label': 'Zomato Wallet', 'icon': Icons.account_balance_wallet_outlined, 'note': 'Use your balance'},
  ];

  String _method = 'cod';
  bool _placing = false;
  bool _useWalletBalance = false;

  String _methodLabel(String key) => switch (key) {
        'cod' => 'Pay on delivery',
        'upi' => 'UPI',
        'card' => 'Credit / Debit card',
        'netbanking' => 'Netbanking',
        'wallet' => 'Zomato Money',
        _ => key,
      };

  @override
  void initState() {
    super.initState();
    // Deep links (and app restarts) can land here before the cart is restored.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final cart = context.read<CartProvider>();
      if (cart.cart.items.isEmpty) cart.load(silent: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final cart = context.watch<CartProvider>();
    final address = auth.selectedAddress;
    final totals = cart.cart.totals;
    final walletBalance = auth.wallet?.balance ?? auth.user?.walletBalance ?? 0;

    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F2),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/cart'),
        ),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(cart.cart.restaurantName ?? 'Checkout',
                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
            Row(
              children: [
                const Text('25–30 mins to ',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                Text(address?.title ?? 'Home',
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.primary)),
                const Icon(Icons.keyboard_arrow_down, size: 16),
              ],
            ),
          ],
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 12),
            child: Icon(Icons.ios_share, size: 18, color: AppColors.textSecondary),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
        children: [
          // ---------------------------------------------------- coupon row
          Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.percent, size: 16, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        cart.cart.couponCode != null
                            ? '${cart.cart.couponCode} applied'
                            : 'Save ${Formatters.money(totals.discount > 0 ? totals.discount : 80)} with coupons',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () => context.go('/cart'),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.primary),
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      child: Text(cart.cart.couponCode != null ? 'APPLIED' : 'APPLY',
                          style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary)),
                    ),
                  ],
                ),
                TextButton.icon(
                  onPressed: () => context.go('/cart'),
                  icon: const Icon(Icons.chevron_right, size: 15, color: AppColors.primary),
                  iconAlignment: IconAlignment.end,
                  label: const Text('View all coupons',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // ---------------------------------------------------- delivery details
          Container(
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: Column(
              children: [
                _detailRow(
                  icon: Icons.delivery_dining_outlined,
                  title: 'Delivery in 25–30 mins',
                  subtitle: 'Want this later? Schedule it',
                  subtitleUnderlined: true,
                  onTap: () => AppSnack.show(context, 'Scheduling arrives in the next build.'),
                ),
                const Divider(height: 1, indent: 44),
                _detailRow(
                  icon: Icons.location_on_outlined,
                  title: 'Delivery at ${address?.title ?? 'Home'}',
                  subtitle: address?.subtitle ?? 'Add a delivery address',
                  trailingChevron: true,
                  onTap: () => context.push('/addresses'),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(44, 0, 12, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: () => _instructionsDialog(cart),
                      child: const Text(
                        'Add instructions for delivery partner',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                          decoration: TextDecoration.underline,
                          decorationStyle: TextDecorationStyle.dashed,
                        ),
                      ),
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 44),
                _detailRow(
                  icon: Icons.call_outlined,
                  title: '${auth.user?.name ?? 'You'}, ${auth.user?.phone ?? ''}',
                  trailingChevron: true,
                  onTap: () => _editProfileHint(),
                ),
                const Divider(height: 1, indent: 44),
                _detailRow(
                  icon: Icons.receipt_long_outlined,
                  title: 'Total Bill ${Formatters.money(totals.total)}',
                  subtitle: 'Incl. taxes, charges & donation',
                  trailingChevron: true,
                  onTap: () => _billSheet(cart, totals),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // ---------------------------------------------------- Gold strip
          GestureDetector(
            onTap: () => context.push('/gold'),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7E2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF0D9A2)),
              ),
              child: Row(
                children: [
                  const Text('👑', style: TextStyle(fontSize: 16)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Save ₹12 with free delivery',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF7A5B12))),
                        SizedBox(height: 2),
                        Text('Add Gold at ₹1 for 3 months',
                            style: TextStyle(fontSize: 12, color: Color(0xFF8A6D1F))),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => context.push('/gold'),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFBF9A3B)),
                      minimumSize: const Size(0, 34),
                    ),
                    child: const Text('Add Gold',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF7A5B12))),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          // ---------------------------------------------------- eco prefs
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: Column(
              children: [
                SwitchListTile(
                  value: cart.cart.noCutlery,
                  onChanged: (value) => cart.setEcoPreferences(noCutlery: value),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeColor: AppColors.primary,
                  title: const Text('Opt out of cutlery',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: const Text('A plastic-free delivery, on us',
                      style: TextStyle(fontSize: 11, color: AppColors.textTertiary)),
                ),
                SwitchListTile(
                  value: cart.cart.contactless,
                  onChanged: (value) => cart.setEcoPreferences(contactless: value),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeColor: AppColors.primary,
                  title: const Text('Contactless delivery',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: const Text('Partner leaves the order at your door',
                      style: TextStyle(fontSize: 11, color: AppColors.textTertiary)),
                ),
                if ((auth.user?.walletBalance ?? 0) > 0 && _method != 'wallet')
                  SwitchListTile(
                    value: _useWalletBalance,
                    onChanged: (value) => setState(() => _useWalletBalance = value),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    activeColor: AppColors.primary,
                    title: Text(
                      'Use Zomato Money (${Formatters.money(auth.user!.walletBalance)})',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _tipSection(),
          const SizedBox(height: 18),
          // ---------------------------------------------------- cancellation policy
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('CANCELLATION POLICY',
                    style: TextStyle(
                        fontSize: 10.5,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textTertiary)),
                SizedBox(height: 6),
                Text(
                  'A 100% cancellation charge will apply. This helps us compensate the '
                  'restaurant partner for food preparation.',
                  style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        color: Colors.white,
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
                        onTap: _pickPayment,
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
                              Text(_methodLabel(_method),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 13, fontWeight: FontWeight.w700)),
                              Text(
                                _method == 'cod'
                                    ? 'Use cash or ask for QR'
                                    : 'Instant confirmation',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 10, color: AppColors.textTertiary),
                              ),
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
                          onPressed: address == null || _placing ? null : () => _placeOrder(address),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(Formatters.money(totals.total),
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
                              _placing
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Text('Place Order',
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
      ),
    );
  }

  /// Zomato's festive blue "Tip your delivery partner" card + quick amounts.
  Widget _tipSection() {
    const amounts = [15.0, 20.0, 30.0];
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFFDCEBFA), Color(0xFFEDF5FC)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Tip your delivery partner',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(
                        'Share festive joy with a tip. 100% of the amount will go directly to them',
                        style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700, height: 1.3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Text('🙏', style: TextStyle(fontSize: 34)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Row(
              children: [
                for (final amount in amounts) ...[
                  Expanded(
                    child: GestureDetector(
                      onTap: () => context
                          .read<CartProvider>()
                          .setTip(context.read<CartProvider>().cart.tip == amount ? 0 : amount),
                      child: Container(
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: context.read<CartProvider>().cart.tip == amount
                                ? AppColors.primary
                                : const Color(0xFFE4E4E4),
                            width: context.read<CartProvider>().cart.tip == amount ? 1.6 : 1,
                          ),
                        ),
                        child: Text(Formatters.money(amount),
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: GestureDetector(
                    onTap: () => _customTip(),
                    child: Container(
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE4E4E4)),
                      ),
                      child: const Text('Other',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _customTip() async {
    final controller = TextEditingController();
    final value = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add a tip'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: 'Amount in ₹'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              final parsed = double.tryParse(controller.text.trim());
              Navigator.pop(dialogContext, parsed ?? 0);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (value != null && mounted) {
      await context.read<CartProvider>().setTip(value);
    }
  }

  Widget _detailRow({
    required IconData icon,
    required String title,
    String? subtitle,
    bool trailingChevron = false,
    bool subtitleUnderlined = false,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 19, color: AppColors.textSecondary),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        height: 1.3,
                        decoration: subtitleUnderlined ? TextDecoration.underline : null,
                        decorationStyle:
                            subtitleUnderlined ? TextDecorationStyle.dashed : null,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailingChevron)
              const Icon(Icons.chevron_right, size: 20, color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }

  Future<void> _pickPayment() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Choose payment method',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            ..._methods.map(
              (method) => ListTile(
                leading: Icon(method['icon'] as IconData, size: 20),
                title: Text(method['label'] as String,
                    style: const TextStyle(fontSize: 13.5)),
                subtitle: Text(method['note'] as String,
                    style: const TextStyle(fontSize: 11)),
                trailing: Icon(
                  _method == method['key'] ? Icons.check_circle : Icons.circle_outlined,
                  size: 18,
                  color: _method == method['key'] ? AppColors.primary : AppColors.textTertiary,
                ),
                onTap: () => Navigator.pop(sheetContext, method['key'] as String),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.account_balance_wallet_outlined, size: 20),
              title: const Text('All payment options',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: () {
                Navigator.pop(sheetContext);
                context.push(
                    '/payment-methods?total=${Uri.encodeComponent(Formatters.money(context.read<CartProvider>().cart.totals.total))}');
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (chosen != null && mounted) setState(() => _method = chosen);
  }

  void _instructionsDialog(CartProvider cart) {
    final controller = TextEditingController(text: cart.cart.instructions);
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delivery instructions'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'For example: Ring the bell twice'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              cart.setInstructions(controller.text.trim());
              Navigator.pop(dialogContext);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _editProfileHint() =>
      AppSnack.show(context, 'Contact number is managed from Account → Edit profile.');

  void _billSheet(CartProvider cart, CartTotals totals) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Bill details',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              BillRow(label: 'Item total', value: totals.subtotal),
              BillRow(
                label: 'Delivery fee',
                value: totals.deliveryFee,
                free: totals.deliveryFee == 0,
                note: totals.isGold ? 'Gold' : null,
              ),
              BillRow(label: 'Packaging + taxes', value: totals.packaging + totals.tax),
              BillRow(label: 'Platform fee', value: totals.platformFee),
              if (totals.rainFee > 0) BillRow(label: 'Rain surge fee', value: totals.rainFee),
              if (totals.discount > 0)
                BillRow(
                    label: 'Coupon discount', value: -totals.discount, note: cart.cart.couponCode),
              if (totals.tip > 0) BillRow(label: 'Rider tip', value: totals.tip),
              const Divider(height: 20),
              BillRow(label: 'To pay', value: totals.total, emphasize: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card({required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }

  Widget _addressCard(BuildContext context, AddressModel? address) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.location_on, size: 20, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: address == null
                ? const Text('Add a delivery address',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Deliver to ${address.title}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(
                        address.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
          ),
          TextButton(
            onPressed: () => context.push('/addresses'),
            child: Text(address == null ? 'ADD' : 'CHANGE',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  Future<void> _placeOrder(AddressModel address) async {
    setState(() => _placing = true);
    final cartProvider = context.read<CartProvider>();
    final orders = context.read<OrderProvider>();
    final auth = context.read<AuthProvider>();
    final totals = cartProvider.cart.totals;

    final result = await orders.placeOrder(
      addressId: address.id,
      paymentMethod: _method,
      couponCode: cartProvider.cart.couponCode,
      walletUsed: (_useWalletBalance && _method != 'wallet')
          ? (auth.user?.walletBalance ?? 0).clamp(0, totals.total).toDouble()
          : 0,
      tip: totals.tip,
      instructions: cartProvider.cart.instructions,
    );

    if (!mounted) return;
    setState(() => _placing = false);

    if (result == null) {
      AppSnack.show(context, orders.error ?? 'Could not place the order', error: true);
      return;
    }

    // Mock/online payment: confirm immediately through the payment endpoint.
    final payment = result.payment;
    if (payment != null && payment['gateway'] != 'cod' && payment['payment_id'] != null) {
      try {
        await orders.confirmPaymentFor(payment['payment_id'] as int);
      } catch (_) {}
    }

    await cartProvider.load(silent: true);
    await auth.refreshProfile(silent: true);
    if (!mounted) return;
    context.go('/track/${result.order.id}');
  }
}
