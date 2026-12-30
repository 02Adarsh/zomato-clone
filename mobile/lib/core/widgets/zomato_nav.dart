import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../state/cart_provider.dart';
import '../theme/app_colors.dart';
import 'motion.dart';
import '../utils/formatters.dart';
import 'common.dart';

/// Zomato's floating bottom bar: round "explore" bubble, Delivery | History
/// segmented pill, and the purple District pill on the right.
class ZomatoNavBar extends StatelessWidget {
  const ZomatoNavBar({super.key, this.active = 'delivery'});

  /// 'delivery' | 'history'
  final String active;

  @override
  Widget build(BuildContext context) {
    // Keep clear of the phone's system navigation bar (edge-to-edge devices).
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(10, 0, 10, 10 + bottomInset),
      child: Row(
        children: [
          // round explore bubble
          GestureDetector(
            onTap: () => context.go('/explore'),
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [Color(0xFF9B5DE5), Color(0xFF6C2BD9)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: const [
                  BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2)),
                ],
              ),
              child: const Icon(Icons.auto_awesome, color: Colors.white, size: 20),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 52,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(26),
                boxShadow: const [
                  BoxShadow(color: Color(0x1F000000), blurRadius: 12, offset: Offset(0, 3)),
                ],
              ),
              child: Row(
                children: [
                  Expanded(child: _segment(context, 'Delivery', Icons.home_rounded, 'delivery', '/home')),
                  Expanded(child: _segment(context, 'History', Icons.calendar_today_outlined, 'history', '/orders')),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => context.push('/gold'),
            child: Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6C2BD9), Color(0xFF8B3DD8)],
                ),
                borderRadius: BorderRadius.circular(23),
                boxShadow: const [
                  BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2)),
                ],
              ),
              child: const Row(
                children: [
                  Text('district',
                      style: TextStyle(
                          color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
                  SizedBox(width: 3),
                  Icon(Icons.north_east, color: Colors.white, size: 12),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _segment(BuildContext context, String label, IconData icon, String key, String route) {
    final selected = active == key;
    return GestureDetector(
      onTap: () {
        if (selected) return;
        context.go(route);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF1C1C1C) : Colors.transparent,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 16,
                color: selected ? const Color(0xFFE23744) : const Color(0xFF6B6B6B)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF1C1C1C),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Floating "restaurant + View Cart" chip Zomato keeps above the nav bar.
/// The ✕ on the floating cart chip empties the cart (Zomato behaviour).
Future<void> _clearCart(BuildContext context) async {
  final provider = context.read<CartProvider>();
  final count = provider.count;
  if (count == 0) return;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Remove items from cart?',
          style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
      content: Text(
        count == 1
            ? 'This will remove the item from your cart.'
            : 'This will remove all $count items from your cart.',
        style: const TextStyle(fontSize: 14, height: 1.35),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('No, keep it'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Yes, remove',
              style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  await provider.clear();
  if (context.mounted) {
    AppSnack.show(context, 'Cart cleared');
  }
}

class ZomatoCartChip extends StatelessWidget {
  const ZomatoCartChip({super.key, this.onClose});

  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    if (cart.isEmpty) return const SizedBox.shrink();
    final name = cart.cart.restaurantName ?? 'Your cart';
    return SlideUpIn(
      child: Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(30),
          boxShadow: const [
            BoxShadow(color: Color(0x26000000), blurRadius: 14, offset: Offset(0, 4)),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFF4F4F4)),
              clipBehavior: Clip.antiAlias,
              child: const Center(child: Text('🍲', style: TextStyle(fontSize: 17))),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: GestureDetector(
                onTap: () => context.push('/cart'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                    const Row(
                      children: [
                        Text('View Menu',
                            style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF6B6B6B))),
                        Icon(Icons.chevron_right, size: 13, color: Color(0xFFE23744)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            GestureDetector(
              onTap: () => context.push('/cart'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('View Cart',
                        style: TextStyle(
                            color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                    Text('${cart.count} item${cart.count == 1 ? '' : 's'}',
                        style: const TextStyle(color: Colors.white70, fontSize: 10)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 4),
            GestureDetector(
              onTap: () => onClose != null ? onClose!() : _clearCart(context),
              child: Container(
                width: 30,
                height: 30,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFF2F2F2)),
                child: const Icon(Icons.close, size: 15, color: Color(0xFF8A8A8A)),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

/// Small helper for full-width "already in cart" money row used on cart pages.
class ZomatoMoneyRow extends StatelessWidget {
  const ZomatoMoneyRow({super.key, required this.balance, required this.onAdd});

  final double balance;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Flexible(
          child: Text('Zomato Money Balance: ${Formatters.money(balance)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
        ),
        const Text(' • ', style: TextStyle(color: AppColors.textTertiary)),
        GestureDetector(
          onTap: onAdd,
          child: const Text('Add money',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
