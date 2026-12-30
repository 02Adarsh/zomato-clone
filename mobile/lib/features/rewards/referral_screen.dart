import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';
import '../../data/models/growth.dart';
import '../../data/repositories/growth_repository.dart';

/// Referral programme: your code, invite earnings and applying a friend's code.
class ReferralScreen extends StatefulWidget {
  const ReferralScreen({super.key});

  @override
  State<ReferralScreen> createState() => _ReferralScreenState();
}

class _ReferralScreenState extends State<ReferralScreen> {
  final _repo = GrowthRepository();
  final _codeController = TextEditingController();
  bool _loading = true;
  String? _error;
  ReferralInfo? _info;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final info = await _repo.referral();
      setState(() => _info = info);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _apply() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.isEmpty) {
      AppSnack.show(context, 'Enter a referral code', error: true);
      return;
    }
    try {
      final message = await _repo.applyReferral(code);
      if (!mounted) return;
      AppSnack.show(context, message);
      _codeController.clear();
      _load();
    } catch (e) {
      if (mounted) AppSnack.show(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Refer & earn')),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: AppColors.primaryGradient,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Earn ₹${_info!.referralReward.toStringAsFixed(0)} per friend',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Your friend gets ₹${_info!.refereeReward.toStringAsFixed(0)} off '
                            'their first order. You get wallet credit when they order.',
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Container(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  _info!.code,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 2,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              IconButton(
                                icon: const Icon(Icons.copy, color: Colors.white, size: 20),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: _info!.code));
                                  AppSnack.show(context, 'Referral code copied');
                                },
                              ),
                              const Spacer(),
                              const Icon(Icons.share, color: Colors.white70, size: 20),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        _stat('Invited', '${_info!.invitedCount}'),
                        const SizedBox(width: 10),
                        _stat('Earned', '₹${_info!.earned.toStringAsFixed(0)}'),
                      ],
                    ),
                    const SectionHeader(title: 'Have a code?'),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _codeController,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'Friend\'s referral code',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 46,
                          child: AppButton(
                            label: 'Apply',
                            onPressed: _apply,
                            expanded: false,
                            height: 46,
                          ),
                        ),
                      ],
                    ),
                    if (_info!.friends.isNotEmpty) ...[
                      const SectionHeader(title: 'Friends who joined'),
                      ..._info!.friends.map((friend) => Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.canvas,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.person_outline, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${friend['name']} · joined ${friend['joined']}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                Text('+₹${friend['reward']}',
                                    style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.success)),
                              ],
                            ),
                          )),
                    ],
                  ],
                ),
    );
  }

  Widget _stat(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.canvas,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
            const SizedBox(height: 4),
            Text(value,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          ],
        ),
      ),
    );
  }
}
