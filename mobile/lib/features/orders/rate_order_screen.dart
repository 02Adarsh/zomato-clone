import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';
import '../../data/models/json_utils.dart';

/// Post-delivery rating, exactly like Zomato: food stars, delivery stars,
/// quick tags, optional comment → POST /reviews/.
class RateOrderScreen extends StatefulWidget {
  const RateOrderScreen({
    super.key,
    required this.orderId,
    required this.restaurantName,
    this.riderName = '',
  });

  final int orderId;
  final String restaurantName;
  final String riderName;

  @override
  State<RateOrderScreen> createState() => _RateOrderScreenState();
}

class _RateOrderScreenState extends State<RateOrderScreen> {
  static const _foodTags = [
    'Tasty',
    'Fresh',
    'Well packed',
    'Value for money',
    'Portion size',
    'Presentation',
  ];
  static const _deliveryTags = [
    'On time',
    'Polite rider',
    'Handled with care',
    'Followed instructions',
  ];

  final _comment = TextEditingController();
  late String _restaurantName = widget.restaurantName;
  late String _riderName = widget.riderName;
  bool _loadingOrder = false;
  final Set<String> _pickedFood = {};
  final Set<String> _pickedDelivery = {};
  int _food = 0;
  int _delivery = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // Deep link / direct URL: fill the names from the order itself.
    if (_restaurantName.isEmpty || _restaurantName == 'Restaurant') _loadOrder();
  }

  Future<void> _loadOrder() async {
    setState(() => _loadingOrder = true);
    try {
      final data = asMap(await ApiClient.instance.get('/orders/${widget.orderId}/'));
      if (!mounted) return;
      setState(() {
        _restaurantName = '${data['restaurant_name'] ?? 'Restaurant'}';
        final rider = data['rider'];
        if (rider is Map) _riderName = '${rider['name'] ?? ''}';
        _loadingOrder = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingOrder = false);
    }
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_food == 0) {
      AppSnack.show(context, 'Give the food at least 1 star', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final tags = [..._pickedFood, ..._pickedDelivery];
      final comment = [
        if (tags.isNotEmpty) tags.join(' · '),
        if (_comment.text.trim().isNotEmpty) _comment.text.trim(),
      ].join('\n');
      await ApiClient.instance.post('/reviews/', data: {
        'order': widget.orderId,
        'rating': _food,
        if (_delivery > 0) 'delivery_rating': _delivery,
        'comment': comment,
      });
      if (!mounted) return;
      AppSnack.show(context, 'Thanks! Your rating has been submitted 🙌');
      context.pop(true);
    } catch (e) {
      if (mounted) AppSnack.show(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('Rate your order')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.divider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_restaurantName,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                const SizedBox(height: 3),
                const Text('How was the food?',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                const SizedBox(height: 12),
                _Stars(
                  value: _food,
                  labels: const [
                    'Not at all',
                    'It was okay',
                    'Good',
                    'Very good',
                    'Zabardast!',
                  ],
                  onChanged: (v) => setState(() => _food = v),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _foodTags
                      .map((tag) => _Tag(
                            label: tag,
                            selected: _pickedFood.contains(tag),
                            onTap: () => setState(() {
                              _pickedFood.contains(tag)
                                  ? _pickedFood.remove(tag)
                                  : _pickedFood.add(tag);
                            }),
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.divider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    _riderName.isEmpty ? 'Delivery partner' : '$_riderName (delivery)',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                const Text('How was the delivery?',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                const SizedBox(height: 12),
                _Stars(
                  value: _delivery,
                  labels: const ['Not at all', 'Okay', 'Good', 'Very good', 'Perfect!'],
                  onChanged: (v) => setState(() => _delivery = v),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _deliveryTags
                      .map((tag) => _Tag(
                            label: tag,
                            selected: _pickedDelivery.contains(tag),
                            onTap: () => setState(() {
                              _pickedDelivery.contains(tag)
                                  ? _pickedDelivery.remove(tag)
                                  : _pickedDelivery.add(tag);
                            }),
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.divider),
            ),
            child: TextField(
              controller: _comment,
              maxLines: 4,
              maxLength: 400,
              decoration: const InputDecoration(
                hintText: 'Kuch aur likhna chaho? (optional)',
                counterText: '',
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(height: 18),
          AppButton(label: 'Submit rating', loading: _saving, onPressed: _submit),
        ],
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.value, required this.onChanged, required this.labels});

  final int value;
  final ValueChanged<int> onChanged;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: List.generate(5, (index) {
            final filled = index < value;
            return IconButton(
              onPressed: () => onChanged(index + 1),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              constraints: const BoxConstraints(),
              icon: Icon(
                filled ? Icons.star_rounded : Icons.star_outline_rounded,
                size: 34,
                color: filled ? const Color(0xFFF4B400) : AppColors.textTertiary,
              ),
            );
          }),
        ),
        if (value > 0)
          Text(labels[(value - 1).clamp(0, labels.length - 1)],
              style: const TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary.withValues(alpha: 0.1) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selected ? AppColors.primary : AppColors.divider),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected ? AppColors.primary : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
