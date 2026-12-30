import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';

/// Zomato's "Bill total → choose payment method" screen, same-to-same layout:
/// RECOMMENDED / CARDS / WALLETS / PAY LATER / NETBANKING / PAY ON DELIVERY.
class PaymentMethodsScreen extends StatefulWidget {
  const PaymentMethodsScreen({super.key, this.total});

  /// Bill amount passed from the checkout screen (kept in the header).
  final String? total;

  @override
  State<PaymentMethodsScreen> createState() => _PaymentMethodsScreenState();
}

class _PaymentMethodsScreenState extends State<PaymentMethodsScreen> {
  String _selected = 'cod';

  @override
  Widget build(BuildContext context) {
    final total = widget.total;
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F2),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF2F2F2),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/cart'),
        ),
        titleSpacing: 0,
        title: Text(
          total == null ? 'Payment methods' : 'Bill total: $total',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
        children: [
          _label('RECOMMENDED'),
          _group([
            _tile('BHIM', 'BHIM UPI', const Color(0xFFEAF4FF), badge: 'BHI', onTap: () => _pick('upi')),
            _tile('🟣', 'PhonePe UPI', const Color(0xFFEDE7FF), onTap: () => _pick('upi')),
            _tile('🧡', 'Flipkart UPI', const Color(0xFFFFF4E5), onTap: () => _pick('upi')),
            _note('Facing high payment failures due to technical issues.'),
          ]),
          _label('CARDS'),
          _group([
            _tile('💳', 'Add credit or debit cards', const Color(0xFFF4F4F4), plus: true),
            _tile('PLX', 'Add Pluxee', const Color(0xFFF4F4F4), plus: true, badge: 'PLX'),
          ]),
          _label('WALLETS'),
          _group([
            _tile('🅰️', 'Amazon Pay Balance', const Color(0xFFF4F4F4), plus: true),
            _tile('🔵', 'Mobikwik', const Color(0xFFF4F4F4), plus: true),
            _tile('🎫', 'Zomato Money', const Color(0xFFF4F4F4),
                plus: true, muted: true, onTap: () => _pick('wallet')),
          ]),
          _label('PAY LATER'),
          _group([
            _tile('🅰️', 'Amazon Pay Later', const Color(0xFFF4F4F4), plus: true),
            _tile('🛴', 'LazyPay', const Color(0xFFF4F4F4), plus: true),
          ]),
          _label('NETBANKING'),
          _group([
            _tile('🏦', 'Netbanking', const Color(0xFFF4F4F4), plus: true, onTap: () => _pick('netbanking')),
          ]),
          _label('PAY ON DELIVERY'),
          _group([
            _tile('💵', 'Pay on delivery', const Color(0xFFF4F4F4),
                subtitle: 'Use cash or ask for QR',
                selected: _selected == 'cod',
                onTap: () => _pick('cod')),
          ]),
        ],
      ),
    );
  }

  void _pick(String method) {
    setState(() => _selected = method);
    AppSnack.show(context, 'Payment method set to ${_pretty(method)}');
  }

  String _pretty(String key) => switch (key) {
        'cod' => 'Pay on delivery',
        'upi' => 'UPI',
        'wallet' => 'Zomato Money',
        'netbanking' => 'Netbanking',
        _ => key,
      };

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
            color: AppColors.textTertiary,
          ),
        ),
      );

  Widget _group(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  Widget _note(String text) {
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFCEFC8),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text,
          style: const TextStyle(fontSize: 12, height: 1.35, color: Color(0xFF5A4A16))),
    );
  }

  Widget _tile(
    String icon,
    String title,
    Color iconBg, {
    String? subtitle,
    String? badge,
    bool plus = false,
    bool muted = false,
    bool selected = false,
    VoidCallback? onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      leading: Container(
        width: 42,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: iconBg,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFEDEDED)),
        ),
        child: Text(
          icon,
          maxLines: 1,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: badge != null ? 8.5 : 15,
            letterSpacing: badge != null ? -0.2 : 0,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          color: muted ? AppColors.textTertiary : AppColors.textPrimary,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(subtitle, style: const TextStyle(fontSize: 11.5)),
      trailing: plus
          ? const Text('+',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w400, color: AppColors.primary))
          : Icon(
              selected ? Icons.check_circle : Icons.chevron_right,
              size: selected ? 18 : 20,
              color: selected ? AppColors.primary : AppColors.textSecondary,
            ),
      onTap: onTap,
    );
  }
}
