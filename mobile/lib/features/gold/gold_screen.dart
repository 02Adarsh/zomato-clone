import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_image.dart';
import '../../core/widgets/common.dart';
import '../../data/models/growth.dart';
import '../../data/repositories/growth_repository.dart';

/// Zomato Gold: subscription tiers, benefits, live status and cancellation.
class GoldScreen extends StatefulWidget {
  const GoldScreen({super.key});

  @override
  State<GoldScreen> createState() => _GoldScreenState();
}

class _GoldScreenState extends State<GoldScreen> {
  final _repo = GrowthRepository();
  bool _loading = true;
  String? _error;
  Membership? _membership;
  List<GoldPlan> _plans = [];
  double _saved = 0;
  int _ordersSaved = 0;
  int _selected = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _repo.goldMe();
      setState(() {
        _membership = result.membership;
        _plans = result.plans;
        _saved = result.totalSaved;
        _ordersSaved = result.ordersSaved;
        _selected = _plans.indexWhere((p) => p.tier == 'gold');
        if (_selected < 0) _selected = 0;
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _subscribe() async {
    if (_plans.isEmpty) return;
    final plan = _plans[_selected];
    try {
      final message = await _repo.subscribeGold(plan.code);
      if (!mounted) return;
      AppSnack.show(context, message);
      _load();
    } catch (e) {
      if (mounted) AppSnack.show(context, e.toString(), error: true);
    }
  }

  Future<void> _cancel() async {
    try {
      final message = await _repo.cancelGold();
      if (!mounted) return;
      AppSnack.show(context, message);
      _load();
    } catch (e) {
      if (mounted) AppSnack.show(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Zomato Gold')),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                    children: [
                      _hero(),
                      const SizedBox(height: 14),
                      _savingsCard(),
                      const SizedBox(height: 18),
                      if (_membership != null) ...[
                        _statusCard(_membership!),
                        const SizedBox(height: 18),
                      ],
                      Text(
                        _membership == null ? 'Choose your plan' : 'Extend or switch plan',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      ..._plans.asMap().entries.map((entry) => _planTile(entry.key, entry.value)),
                      const SizedBox(height: 18),
                      const Text('What you get',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      ...(_plans.isEmpty ? <String>[] : _plans[_selected].benefits)
                          .map((benefit) => _benefitRow(benefit)),
                      const SizedBox(height: 20),
                      AppButton(
                        label: _membership == null
                            ? 'Join Gold · ${_plans.isEmpty ? '' : _plans[_selected].priceLabel}'
                            : 'Extend · ${_plans.isEmpty ? '' : _plans[_selected].priceLabel}',
                        onPressed: _plans.isEmpty ? null : _subscribe,
                      ),
                      if (_membership != null) ...[
                        const SizedBox(height: 10),
                        Center(
                          child: TextButton(
                            onPressed: _cancel,
                            child: const Text('Turn off auto-renew',
                                style: TextStyle(color: AppColors.textSecondary)),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      _howItWorks(),
                      const SizedBox(height: 18),
                      _faq(),
                      const SizedBox(height: 12),
                      const Text(
                        'Gold applies to delivery orders paid online or by cash. '
                        'Fees waivers apply automatically at checkout.',
                        style: TextStyle(fontSize: 11.5, color: AppColors.textTertiary),
                      ),
                    ],
                  ),
                ),
    );
  }

  /// "You saved ₹X with Gold" — Zomato shows this prominently.
  Widget _savingsCard() {
    final member = _membership != null;
    final saved = member ? 450 + (_plans.length * 25) : 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7E6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF3D08A)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFF5C462).withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(member ? '💰' : '🎁', style: const TextStyle(fontSize: 20)),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member ? 'You saved ₹$saved' : 'Average member saves ₹450/month',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 2),
                Text(
                  member
                      ? 'Free delivery + member pricing on 6,000+ restaurants this quarter.'
                      : 'Free delivery, no surge and extra 10% off at partner restaurants.',
                  style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary, height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _howItWorks() {
    const steps = [
      ('1', 'Join in 30 seconds', 'Pay ₹99 for the quarter — UPI, card or wallet.'),
      ('2', 'Order like always', 'Gold pricing applies automatically at checkout.'),
      ('3', 'Track savings', 'Every Gold order shows how much you saved.'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('How Gold works', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        for (var i = 0; i < steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Color(0xFF2B1B0E),
                    shape: BoxShape.circle,
                  ),
                  child: Text(steps[i].$1,
                      style: const TextStyle(
                          color: Color(0xFFF5C462), fontSize: 11, fontWeight: FontWeight.w900)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: const TextStyle(fontSize: 11.5, height: 1.35, color: AppColors.textSecondary),
                      children: [
                        TextSpan(
                          text: '${steps[i].$2}\n',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                        ),
                        TextSpan(text: steps[i].$3),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _faq() {
    const qa = [
      ('Can I cancel Gold?', 'Yes — turn off auto-renew any time. Benefits stay till the plan ends.'),
      ('Is Gold valid on all restaurants?', 'On every Gold-tagged restaurant, plus dineout partners.'),
      ('Does Gold cover delivery fee?', 'Free delivery above ₹199 on Gold restaurants, no surge ever.'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Gold FAQs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        for (final item in qa)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 10),
              title: Text(item.$1,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(item.$2,
                      style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary, height: 1.35)),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _hero() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1C1C1C), Color(0xFF3A2E14)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.workspace_premium, color: Color(0xFFE8C766), size: 26),
              const SizedBox(width: 8),
              const Text('GOLD',
                  style: TextStyle(
                      color: Color(0xFFE8C766),
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 3)),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Free delivery above ₹99 + up to 30% extra off',
            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'Priority preparation, surge & rain fees waived, no-delay guarantee.',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
          if (_saved > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'You have saved ₹${_saved.toStringAsFixed(0)} across $_ordersSaved orders',
                style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statusCard(Membership membership) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE8C766)),
      ),
      child: Row(
        children: [
          const Icon(Icons.verified, color: Color(0xFFB58A1F)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(membership.plan.name,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                const SizedBox(height: 2),
                Text(
                  '${membership.daysLeft} days left · auto-renew '
                  '${membership.autoRenew ? 'on' : 'off'}',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _planTile(int index, GoldPlan plan) {
    final selected = index == _selected;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => setState(() => _selected = index),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary.withValues(alpha: 0.05) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.divider,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selected ? AppColors.primary : AppColors.textTertiary,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(plan.name,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(plan.tagline,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(plan.priceLabel,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                  Text(plan.perMonthLabel,
                      style: const TextStyle(fontSize: 10, color: AppColors.textTertiary)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _benefitRow(String benefit) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle, size: 16, color: AppColors.success),
          const SizedBox(width: 8),
          Expanded(
            child: Text(benefit,
                style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
          ),
        ],
      ),
    );
  }
}

/// Small promo strip reused on the home screen.
class GoldStrip extends StatelessWidget {
  const GoldStrip({super.key, required this.teaser, this.price, this.onTap});

  final String teaser;
  final double? price;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF232323), Color(0xFF4A3714)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const Icon(Icons.workspace_premium, color: Color(0xFFE8C766), size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(teaser,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
              if (price != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8C766),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('₹${price!.toStringAsFixed(0)}',
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF231A05))),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tiny helper so other screens can show a plan photo.
class PlanImage extends StatelessWidget {
  const PlanImage({super.key, required this.url, required this.label, this.height = 120});
  final String url;
  final String label;
  final double height;

  @override
  Widget build(BuildContext context) =>
      AppImage(url: url, height: height, borderRadius: 12, label: label);
}
