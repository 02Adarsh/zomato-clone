import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';
import '../../data/models/growth.dart';
import '../../data/repositories/growth_repository.dart';

/// Zomato Gift: buy a gift card, share the code, redeem one you received.
class GiftCardsScreen extends StatefulWidget {
  const GiftCardsScreen({super.key});

  @override
  State<GiftCardsScreen> createState() => _GiftCardsScreenState();
}

class _GiftCardsScreenState extends State<GiftCardsScreen> {
  final _repo = GrowthRepository();
  final _amountController = TextEditingController(text: '500');
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _messageController = TextEditingController();
  final _redeemController = TextEditingController();

  bool _loading = true;
  String? _error;
  List<GiftCard> _bought = [];
  List<GiftCard> _redeemed = [];
  List<int> _presets = [100, 250, 500, 1000];
  double _wallet = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _messageController.dispose();
    _redeemController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _repo.giftCards();
      setState(() {
        _bought = result.bought;
        _redeemed = result.redeemed;
        _presets = result.presets;
        _wallet = result.wallet;
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _buy() async {
    final amount = double.tryParse(_amountController.text.trim()) ?? 0;
    if (amount < 100) {
      AppSnack.show(context, 'Minimum gift card value is ₹100', error: true);
      return;
    }
    try {
      final code = await _repo.buyGiftCard(
        amount: amount,
        recipientName: _nameController.text.trim(),
        recipientPhone: _phoneController.text.trim(),
        message: _messageController.text.trim(),
      );
      if (!mounted) return;
      AppSnack.show(context, 'Gift card $code created');
      _nameController.clear();
      _phoneController.clear();
      _messageController.clear();
      _load();
    } catch (e) {
      if (mounted) AppSnack.show(context, e.toString(), error: true);
    }
  }

  Future<void> _redeem() async {
    final code = _redeemController.text.trim().toUpperCase();
    if (code.isEmpty) {
      AppSnack.show(context, 'Enter a gift code', error: true);
      return;
    }
    try {
      final message = await _repo.redeemGiftCard(code);
      if (!mounted) return;
      AppSnack.show(context, message);
      _redeemController.clear();
      _load();
    } catch (e) {
      if (mounted) AppSnack.show(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Zomato Gift')),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFE23744), Color(0xFF8A1B24)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Give the gift of good food',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900)),
                          const SizedBox(height: 4),
                          Text('Wallet balance ₹${_wallet.toStringAsFixed(0)}',
                              style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                    ),
                    const SectionHeader(title: 'Buy a gift card'),
                    Wrap(
                      spacing: 8,
                      children: _presets
                          .map((preset) => ChoiceChip(
                                label: Text('₹$preset', style: const TextStyle(fontSize: 12)),
                                selected: _amountController.text == '$preset',
                                selectedColor: AppColors.primary.withValues(alpha: 0.12),
                                onSelected: (_) =>
                                    setState(() => _amountController.text = '$preset'),
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _amountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Value (₹)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Recipient name (optional)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Recipient phone (optional)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _messageController,
                      maxLength: 120,
                      decoration: const InputDecoration(
                        labelText: 'Message',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    AppButton(label: 'Pay from wallet', onPressed: _buy),
                    const SectionHeader(title: 'Redeem a code'),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _redeemController,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'GIFTXXXXXXXX',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 46,
                          child: AppButton(
                            label: 'Redeem',
                            onPressed: _redeem,
                            expanded: false,
                            height: 46,
                          ),
                        ),
                      ],
                    ),
                    if (_bought.isNotEmpty) ...[
                      const SectionHeader(title: 'Gift cards you bought'),
                      ..._bought.map((card) => _cardTile(card, canCopy: true)),
                    ],
                    if (_redeemed.isNotEmpty) ...[
                      const SectionHeader(title: 'Redeemed by you'),
                      ..._redeemed.map((card) => _cardTile(card)),
                    ],
                  ],
                ),
    );
  }

  Widget _cardTile(GiftCard card, {bool canCopy = false}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          const Icon(Icons.card_giftcard, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(card.code,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
                Text(
                  '₹${card.balance.toStringAsFixed(0)} of ₹${card.amount.toStringAsFixed(0)} · '
                  '${card.status}'
                  '${card.recipientName.isEmpty ? '' : ' · for ${card.recipientName}'}',
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          if (canCopy)
            IconButton(
              icon: const Icon(Icons.copy, size: 16),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: card.code));
                AppSnack.show(context, 'Code copied');
              },
            ),
        ],
      ),
    );
  }
}
