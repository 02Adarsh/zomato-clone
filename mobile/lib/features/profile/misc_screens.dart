import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/restaurant_card.dart';
import '../../data/models/catalog.dart';
import '../../data/models/promo.dart';
import '../../data/models/social.dart';
import '../../data/repositories/cart_repository.dart';
import '../../data/repositories/restaurant_repository.dart';
import '../../state/auth_provider.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  List<Restaurant> _favorites = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final favorites = await RestaurantRepository().favorites();
    if (!mounted) return;
    setState(() {
      _favorites = favorites;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('Favourites')),
      body: _loading
          ? const LoadingList(itemCount: 3)
          : _favorites.isEmpty
              ? EmptyState(
                  emoji: '💛',
                  title: 'No favourites yet',
                  message: 'Tap the heart on a restaurant to save it here.',
                  actionLabel: 'Explore restaurants',
                  onAction: () => context.go('/home'),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: _favorites.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) => RestaurantCard(
                    restaurant: _favorites[index],
                    onTap: () => context.push('/restaurant/${_favorites[index].slug}'),
                  ),
                ),
    );
  }
}

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<AuthProvider>().loadWallet());
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final wallet = auth.wallet;
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('Wallet & refunds')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: AppColors.darkGradient,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Available balance',
                    style: TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 4),
                Text(
                  Formatters.money(wallet?.balance ?? auth.user?.walletBalance ?? 0),
                  style: const TextStyle(
                      color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _stat('${wallet?.loyaltyPoints ?? 0}', 'Loyalty points'),
                    const SizedBox(width: 24),
                    _stat('${wallet?.totalOrders ?? 0}', 'Orders'),
                    const SizedBox(width: 24),
                    _stat(Formatters.money(wallet?.totalSpent ?? 0), 'Lifetime spend'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Add money to wallet',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [100, 250, 500, 1000]
                      .map(
                        (amount) => ActionChip(
                          label: Text(Formatters.money(amount.toDouble())),
                          onPressed: () async {
                            final ok = await context.read<AuthProvider>().topUpWallet(amount.toDouble());
                            if (!context.mounted) return;
                            AppSnack.show(context, ok ? '₹$amount added to wallet' : 'Top-up failed',
                                error: !ok);
                          },
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.card_giftcard, size: 16, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Referral code: ${wallet?.referralCode ?? auth.user?.referralCode ?? '—'} · '
                        'You and your friend both get ₹100.',
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _refundInfoCard(),
          const SizedBox(height: 12),
          _transactionsCard(wallet),
        ],
      ),
    );
  }

  /// Zomato's "how refunds work" strip.
  Widget _refundInfoCard() {
    const points = [
      ('⚡', 'Instant refunds', 'Cancelled or rejected orders are refunded to Zomato Credits within minutes.'),
      ('🏦', 'Back to source', 'Prepaid orders paid by UPI/card go back to the same account in 3-5 days.'),
      ('📞', 'Need help?', 'Any mismatch in a refund? Raise it from Help & support and we chase it for you.'),
    ];
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Refunds & credits',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          for (final point in points)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(point.$1, style: const TextStyle(fontSize: 14)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: RichText(
                      text: TextSpan(
                        style: const TextStyle(
                            fontSize: 11, height: 1.35, color: AppColors.textSecondary),
                        children: [
                          TextSpan(
                            text: '${point.$2} ',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                          ),
                          TextSpan(text: point.$3),
                        ],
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

  Widget _transactionsCard(WalletSummary? wallet) {
    final txns = wallet?.transactions ?? const <WalletTxn>[];
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Recent activity',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
              const Spacer(),
              if (txns.isNotEmpty)
                Text('${txns.length} entries',
                    style: const TextStyle(fontSize: 10.5, color: AppColors.textTertiary)),
            ],
          ),
          const SizedBox(height: 6),
          if (txns.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'No transactions yet — your first order will show up here.',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
            )
          else
            for (final txn in txns) _txnRow(txn),
        ],
      ),
    );
  }

  Widget _txnRow(WalletTxn txn) {
    final when = txn.when;
    final dateLabel = when == null
        ? ''
        : '${when.day}/${when.month}/${when.year} · '
            '${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}';
    final amountText = txn.amount.isEmpty
        ? Formatters.money(txn.value.abs())
        : txn.amount.startsWith('-') || txn.amount.startsWith('+')
            ? '₹${txn.amount.substring(1)}'
            : '₹${txn.amount}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: (txn.isCredit ? const Color(0xFF1F8A70) : AppColors.primary)
                  .withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(txn.emoji, style: const TextStyle(fontSize: 15)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(txn.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 1),
                Text(
                  [
                    if (txn.subtitle.isNotEmpty) txn.subtitle,
                    if (dateLabel.isNotEmpty) dateLabel,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, color: AppColors.textTertiary),
                ),
              ],
            ),
          ),
          Text(
            '${txn.isCredit ? '+' : '-'}$amountText',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
              color: txn.isCredit ? const Color(0xFF1F8A70) : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(String value, String label) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value,
              style: const TextStyle(
                  color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
          Text(label, style: const TextStyle(color: Colors.white60, fontSize: 10)),
        ],
      );
}

class OffersScreen extends StatefulWidget {
  const OffersScreen({super.key});

  @override
  State<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends State<OffersScreen> {
  List<Coupon> _coupons = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final coupons = await CartRepository().availableCoupons();
    if (!mounted) return;
    setState(() {
      _coupons = coupons;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('Offers & coupons')),
      body: _loading
          ? const LoadingList(itemCount: 4)
          : _coupons.isEmpty
              ? const EmptyState(
                  emoji: '🎁',
                  title: 'No active offers',
                  message: 'Check back soon for fresh coupons.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: _coupons.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final coupon = _coupons[index];
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Center(
                              child: Icon(Icons.local_offer, color: AppColors.primary, size: 20),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(coupon.headline,
                                    style: const TextStyle(
                                        fontSize: 13.5, fontWeight: FontWeight.w800)),
                                const SizedBox(height: 2),
                                Text(coupon.title,
                                    style: const TextStyle(
                                        fontSize: 11.5, color: AppColors.textSecondary)),
                                const SizedBox(height: 4),
                                Text(
                                  'Code ${coupon.code} · min order ${Formatters.money(coupon.minOrder)}',
                                  style: const TextStyle(
                                      fontSize: 10.5, color: AppColors.textTertiary),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton(
                            onPressed: () => context.push('/cart'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 34),
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              textStyle:
                                  const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                            ),
                            child: const Text('Use'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
