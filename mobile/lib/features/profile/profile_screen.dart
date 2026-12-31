import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/cart_bar.dart';
import '../../core/widgets/common.dart';
import '../../state/auth_provider.dart';
import '../../state/home_provider.dart';
import '../../state/order_provider.dart';
import '../../state/update_provider.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AuthProvider>().loadWallet();
      context.read<AuthProvider>().refreshProfile(silent: true);
      context.read<OrderProvider>().loadAll();
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;
    final orders = context.watch<OrderProvider>();

    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F2),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF2F2F2),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: const SizedBox.shrink(),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_none_rounded),
            onPressed: () => context.push('/notifications'),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          await context.read<AuthProvider>().refreshProfile();
          if (!mounted) return;
          await context.read<AuthProvider>().loadWallet();
        },
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            if (user == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: EmptyState(
                    title: 'You are logged out',
                    message: 'Log in to see your account.'),
              )
            else ...[
              _identityCard(auth),
              const SizedBox(height: 12),
              _moneyCards(auth),
              const SizedBox(height: 12),
              _plainGroup([
                _row(Icons.support_agent, 'Online ordering help',
                    () => context.push('/support')),
                _row(Icons.visibility_off_outlined, 'Hidden Restaurants',
                    () => context.push('/favorites')),
                _row(Icons.storefront_outlined, 'Hear from restaurants',
                    () => context.push('/notifications')),
              ]),
              const SizedBox(height: 12),
              _section(
                title: 'Feeding India',
                items: [
                  _row(Icons.volunteer_activism_outlined, 'Your impact',
                      _impact),
                  _impactNote(),
                  _row(Icons.receipt_outlined, 'Get donation receipt',
                      _receipts),
                ],
              ),
              const SizedBox(height: 12),
              _section(
                title: 'Gift cards & credits',
                items: [
                  _row(Icons.card_giftcard, 'Buy Gift Card',
                      () => context.push('/gift-cards')),
                  _row(Icons.confirmation_number_outlined, 'Claim Gift Card',
                      () => context.push('/gift-cards')),
                  _row(Icons.savings_outlined, 'Zomato Credits',
                      () => context.push('/wallet')),
                ],
              ),
              const SizedBox(height: 12),
              _section(
                title: 'Lookback & more',
                items: [
                  _row(
                      Icons.sentiment_satisfied_alt_outlined,
                      'Lookback ${DateTime.now().year}',
                      () => context.go('/orders')),
                  _row(Icons.credit_card_outlined, 'Eternal SBI Credit Card',
                      () => context.push('/wallet')),
                ],
              ),
              const SizedBox(height: 12),
              _section(
                title: 'Your preferences',
                items: [
                  _row(Icons.check_box_outlined, 'Veg Mode',
                      () => context.go('/home'),
                      trailingText:
                          context.watch<HomeProvider>().vegOnly ? 'On' : 'Off'),
                  _row(Icons.design_services_outlined, 'Host Mode',
                      _toggleHostMode,
                      trailingText: context.watch<HomeProvider>().hostMode
                          ? 'On'
                          : 'Off'),
                  SwitchListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                    value: true,
                    onChanged: (_) {},
                    secondary: const Icon(Icons.star_border,
                        size: 19, color: AppColors.textSecondary),
                    title: const Text('Show personalised ratings',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w500)),
                  ),
                  _row(Icons.palette_outlined, 'Appearance',
                      () => _showSettings(context, auth),
                      trailingText: 'Light'),
                  _row(Icons.account_balance_wallet_outlined, 'Payment methods',
                      () => context.push('/payment-methods')),
                ],
              ),
              const SizedBox(height: 12),
              _section(
                title: 'Food delivery',
                items: [
                  _row(Icons.receipt_long_outlined, 'Your orders',
                      () => context.go('/orders'),
                      trailingText:
                          '${orders.history.length + orders.active.length}'),
                  _row(Icons.location_on_outlined, 'Addresses',
                      () => context.push('/addresses'),
                      trailingText: '${auth.addresses.length}'),
                  _row(Icons.account_balance_wallet_outlined, 'Money & refunds',
                      () => context.push('/wallet'),
                      trailingText: Formatters.money(
                          auth.wallet?.balance ?? user.walletBalance)),
                  _row(Icons.local_offer_outlined, 'Offers & coupons',
                      () => context.push('/offers')),
                  _row(Icons.card_giftcard, 'Gift cards',
                      () => context.push('/gift-cards')),
                  _row(Icons.group_add_outlined, 'Refer & earn ₹100',
                      () => context.push('/referral')),
                  _row(Icons.restaurant_outlined, 'Dine out bookings',
                      () => context.push('/dineout')),
                  _row(Icons.eco_outlined, 'Healthy & meal plans',
                      () => context.push('/healthy')),
                  _row(Icons.currency_rupee, 'Meals under ₹250',
                      () => context.push('/budget')),
                  _row(Icons.favorite_border, 'Favourites',
                      () => context.push('/favorites')),
                ],
              ),
              const SizedBox(height: 12),
              _section(
                title: 'More',
                items: [
                  _row(Icons.thumb_up_alt_outlined, 'Your feedback',
                      () => context.push('/support')),
                  _row(Icons.info_outline, 'About', () => _about()),
                  _row(Icons.rate_review_outlined, 'Send feedback',
                      () => context.push('/support')),
                  _row(
                      Icons.warning_amber_outlined,
                      'Report a safety emergency',
                      () => context.push('/support')),
                  _row(Icons.accessibility_new, 'Accessibility',
                      () => _showSettings(context, auth)),
                  _row(Icons.settings_outlined, 'Settings',
                      () => _showSettings(context, auth)),
                  _row(Icons.power_settings_new, 'Log out', () async {
                    await auth.logout();
                    if (!context.mounted) return;
                    context.go('/login');
                  }),
                ],
              ),
              const SizedBox(height: 20),
              Center(
                child: Text(
                  '${AppConfig.appName} clone · v1.0.0\nFlutter + Django REST Framework',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.textTertiary,
                      height: 1.5),
                ),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: CartBar(onTap: () => context.push('/cart')),
    );
  }

  // ---------------------------------------------------------------- Zomato UI
  Widget _identityCard(AuthProvider auth) {
    final user = auth.user!;
    final points = auth.wallet?.loyaltyPoints ?? user.loyaltyPoints;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: const Color(0xFFDCE6FA),
                  child: Text(
                    user.initials,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1C63D5),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      GestureDetector(
                        onTap: () => _editProfile(auth),
                        child: const Row(
                          children: [
                            Text('Edit profile',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primary)),
                            Icon(Icons.chevron_right,
                                size: 16, color: AppColors.primary),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Text('$points pts',
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.textTertiary)),
              ],
            ),
          ),
          // black Gold band — exactly like Zomato
          InkWell(
            onTap: () => context.push('/gold'),
            child: Container(
              color: const Color(0xFF14100C),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFFF5C462), Color(0xFFB8860B)],
                      ),
                      border: Border.all(color: const Color(0x33FFFFFF)),
                    ),
                    child: const Text('👑', style: TextStyle(fontSize: 14)),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text('Join Zomato Gold',
                        style: TextStyle(
                            color: Color(0xFFF5C462),
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800)),
                  ),
                  const Icon(Icons.chevron_right,
                      color: Color(0xFFF5C462), size: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _moneyCards(AuthProvider auth) {
    final balance = auth.wallet?.balance ?? auth.user?.walletBalance ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Expanded(
            child: _miniCard(
              emoji: '💳',
              title: 'Zomato Money',
              subtitle: Formatters.money(balance),
              subtitleColor: const Color(0xFF1F8A70),
              onTap: () => context.push('/wallet'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _miniCard(
              emoji: '🎁',
              title: 'Zomato Rewards',
              subtitle: 'Claim now',
              badge: 'NEW',
              onTap: () => context.push('/offers'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniCard({
    required String emoji,
    required String title,
    required String subtitle,
    Color? subtitleColor,
    String? badge,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(12)),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFF4F4F4),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(emoji, style: const TextStyle(fontSize: 14)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.w700)),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(badge,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 7,
                                  fontWeight: FontWeight.w900)),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: subtitleColor ?? AppColors.textSecondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _plainGroup(List<Widget> children) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Column(children: children),
    );
  }

  /// White card with the red left tick + section title, like Zomato's profile.
  /// Grey "1 meal served!" note from the Feeding India card.
  Widget _impactNote() => Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF2F2F5),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Row(
            children: [
              Text('❤️', style: TextStyle(fontSize: 15)),
              SizedBox(width: 10),
              Expanded(
                child: Text('1 meal served! You have already won a smile.',
                    style:
                        TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      );

  Widget _section({required String title, required List<Widget> items}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: 16,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Text(title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
          ...items,
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label, VoidCallback onTap,
      {String? trailingText}) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      visualDensity: const VisualDensity(vertical: -1),
      leading: Icon(icon, size: 19, color: AppColors.textSecondary),
      title: Text(label,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailingText != null) ...[
            Text(trailingText,
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textTertiary)),
            const SizedBox(width: 2),
          ],
          const Icon(Icons.chevron_right,
              size: 18, color: AppColors.textSecondary),
        ],
      ),
      onTap: onTap,
    );
  }

  /// Feeding India impact — real numbers from your delivered orders.
  void _impact() {
    final orderProvider = context.read<OrderProvider>();
    final delivered =
        orderProvider.history.where((o) => o.status == 'delivered').length;
    final meals = delivered + 1;
    _info(
      'Your impact',
      'You have helped serve $meals meals through Feeding India. Every delivered '
          'order adds one meal to a community kitchen near you.',
    );
  }

  /// Donation receipts for the orders that generated a meal.
  void _receipts() {
    final orders = context.read<OrderProvider>().history.take(3).toList();
    if (orders.isEmpty) {
      _info('Get donation receipt',
          'Place your first order to receive a donation receipt.');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text('Donation receipts',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            for (final order in orders)
              ListTile(
                dense: true,
                leading: const Icon(Icons.receipt_long_outlined,
                    size: 20, color: AppColors.textSecondary),
                title: Text('Receipt #${order.orderNumber}',
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w600)),
                subtitle: Text('Feeding India · 1 meal donated',
                    style: const TextStyle(fontSize: 12)),
                trailing: const Icon(Icons.download_rounded, size: 18),
                onTap: () {
                  Navigator.pop(sheetContext);
                  AppSnack.show(context,
                      'Receipt #${order.orderNumber} saved to your device.');
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _toggleHostMode() {
    context.read<HomeProvider>().toggleHostMode();
  }

  void _info(String title, String message) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        content:
            Text(message, style: const TextStyle(fontSize: 14, height: 1.4)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  void _about() {
    showAboutDialog(
      context: context,
      applicationName: '${AppConfig.appName} clone',
      applicationVersion:
          'v${AppConfig.appVersion} (${AppConfig.appBuildNumber})',
      children: const [
        Text(
            'A full Zomato-style food delivery app built with Flutter and Django REST '
            'Framework — restaurants, live order tracking, Gold, partner and rider apps.'),
      ],
    );
  }

  Future<void> _editProfile(AuthProvider auth) async {
    final nameController = TextEditingController(text: auth.user?.name);
    final emailController = TextEditingController(text: auth.user?.email);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Edit profile',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            TextField(
              controller: nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Full name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 16),
            AppButton(
                label: 'Save', onPressed: () => Navigator.pop(context, true)),
          ],
        ),
      ),
    );
    if (saved == true && mounted) {
      final ok = await auth.updateProfile(
        name: nameController.text.trim(),
        email: emailController.text.trim(),
      );
      if (!mounted) return;
      AppSnack.show(
          context, ok ? 'Profile updated' : (auth.error ?? 'Update failed'),
          error: !ok);
    }
  }

  void _showSettings(BuildContext context, AuthProvider auth) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Settings',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            const SwitchListTile(
              value: true,
              onChanged: null,
              title:
                  Text('Push notifications', style: TextStyle(fontSize: 13.5)),
              subtitle: Text('Order updates, offers and reminders'),
            ),
            const SwitchListTile(
              value: false,
              onChanged: null,
              title: Text('Veg mode', style: TextStyle(fontSize: 13.5)),
              subtitle: Text('Show only vegetarian restaurants'),
            ),
            ListTile(
              leading: const Icon(Icons.system_update_alt_rounded, size: 20),
              title: const Text('Check for updates',
                  style: TextStyle(fontSize: 13.5)),
              subtitle: const Text('Check for a newer Android release',
                  style: TextStyle(fontSize: 12)),
              onTap: () async {
                final updates = context.read<UpdateProvider>();
                await updates.checkForUpdates(force: true);
                if (!context.mounted) return;
                if (updates.availableUpdate != null) {
                  AppSnack.show(context,
                      'Update available: version ${updates.availableUpdate!.version}');
                } else if (updates.error != null) {
                  AppSnack.show(context, updates.error!, error: true);
                } else {
                  AppSnack.show(context, 'You are using the latest version');
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline,
                  size: 20, color: AppColors.primary),
              title: const Text('Delete account',
                  style: TextStyle(fontSize: 13.5, color: AppColors.primary)),
              onTap: () {
                Navigator.pop(context);
                AppSnack.show(
                    context, 'Write to support to delete your account.',
                    error: true);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
