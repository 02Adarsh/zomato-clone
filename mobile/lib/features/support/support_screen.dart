import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';
import '../../data/models/growth.dart';
import '../../data/repositories/growth_repository.dart';

/// 24x7 chat support: raise a ticket, chat with the agent, resolve it.
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key, this.orderId});

  final int? orderId;

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final _repo = GrowthRepository();
  final _messageController = TextEditingController();
  bool _loading = true;
  String? _error;
  List<SupportTicket> _tickets = [];
  List<String> _quickActions = [];
  SupportTicket? _active;
  String _category = 'order';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _repo.tickets();
      setState(() {
        _tickets = result.tickets;
        _quickActions = result.quickActions;
        if (_active != null) {
          _active = _tickets.firstWhere(
            (t) => t.id == _active!.id,
            orElse: () => _active!,
          );
        }
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create(String subject) async {
    try {
      final ticket = await _repo.createTicket(subject, category: _category,
          order: widget.orderId);
      setState(() => _active = ticket);
      _load();
    } catch (e) {
      if (mounted) AppSnack.show(context, e.toString(), error: true);
    }
  }

  Future<void> _send() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _active == null) return;
    _messageController.clear();
    try {
      final ticket = await _repo.sendMessage(_active!.id, text);
      setState(() => _active = ticket);
      _load();
    } catch (e) {
      if (mounted) AppSnack.show(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(_active == null ? 'Help & support' : 'Chat with us'),
        actions: [
          if (_active != null)
            IconButton(
              icon: const Icon(Icons.check_circle_outline),
              tooltip: 'Mark resolved',
              onPressed: () async {
                await _repo.resolveTicket(_active!.id);
                setState(() => _active = null);
                _load();
                if (mounted) AppSnack.show(context, 'Ticket marked resolved');
              },
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _active == null
                  ? _ticketList()
                  : _chatView(_active!),
    );
  }

  Widget _ticketList() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.canvas,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Row(
            children: [
              Icon(Icons.support_agent, color: AppColors.primary),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Average first reply in 2 minutes. Available 24x7.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ),
            ],
          ),
        ),
        const SectionHeader(title: 'What can we help with?'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: const [
            ('order', 'Order issue'),
            ('payment', 'Payment / refund'),
            ('delivery', 'Delivery partner'),
            ('quality', 'Food quality'),
            ('account', 'Account & Gold'),
          ].map((entry) {
            final selected = _category == entry.$1;
            return ChoiceChip(
              label: Text(entry.$2, style: const TextStyle(fontSize: 11.5)),
              selected: selected,
              selectedColor: AppColors.primary.withValues(alpha: 0.12),
              onSelected: (_) => setState(() => _category = entry.$1),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        ..._quickActions.map((action) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                onTap: () => _create(action),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.divider),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(action, style: const TextStyle(fontSize: 13)),
                      ),
                      const Icon(Icons.chevron_right, size: 18),
                    ],
                  ),
                ),
              ),
            )),
        if (_tickets.isNotEmpty) ...[
          const SectionHeader(title: 'Your tickets'),
          ..._tickets.map((ticket) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  onTap: () => setState(() => _active = ticket),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.divider),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(ticket.subject,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 13, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text('#${ticket.id} · ${ticket.statusLabel}',
                                  style: const TextStyle(
                                      fontSize: 11, color: AppColors.textSecondary)),
                            ],
                          ),
                        ),
                        const Icon(Icons.chat_bubble_outline, size: 16),
                      ],
                    ),
                  ),
                ),
              )),
        ],
      ],
    );
  }

  Widget _chatView(SupportTicket ticket) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: AppColors.canvas,
          child: Text(
            '#${ticket.id} · ${ticket.subject}',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: ticket.messages.length,
            itemBuilder: (context, index) {
              final message = ticket.messages[index];
              final mine = !message.isAgent;
              return Align(
                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  constraints: const BoxConstraints(maxWidth: 300),
                  decoration: BoxDecoration(
                    color: mine ? AppColors.primary : AppColors.canvas,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment:
                        mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                    children: [
                      if (!mine)
                        Text(
                          message.authorName,
                          style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textSecondary),
                        ),
                      Text(
                        message.body,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: mine ? Colors.white : AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      hintText: 'Type your message…',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _send,
                  icon: const Icon(Icons.send, size: 18),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
