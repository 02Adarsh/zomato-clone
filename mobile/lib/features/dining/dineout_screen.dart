import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_image.dart';
import '../../core/widgets/common.dart';
import '../../data/models/catalog.dart';
import '../../data/models/growth.dart';
import '../../data/repositories/growth_repository.dart';

/// Dine-out: browse bookable venues, pick a 30-minute slot and reserve a table.
class DineoutScreen extends StatefulWidget {
  const DineoutScreen({super.key});

  @override
  State<DineoutScreen> createState() => _DineoutScreenState();
}

class _DineoutScreenState extends State<DineoutScreen> {
  final _repo = GrowthRepository();
  bool _loading = true;
  String? _error;
  List<Restaurant> _venues = [];
  List<TableBooking> _upcoming = [];
  List<TableBooking> _past = [];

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
      final venues = await _repo.diningVenues();
      final bookings = await _repo.myBookings();
      setState(() {
        _venues = venues.venues;
        _upcoming = bookings.upcoming;
        _past = bookings.past;
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openBooking(Restaurant venue) async {
    final booked = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) => _BookingSheet(venue: venue, repo: _repo),
    );
    if (booked == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Dine out')),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      Container(
                        margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: AppColors.darkGradient,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Book a table',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900)),
                            SizedBox(height: 4),
                            Text(
                              'Skip the queue at your favourite restaurants. '
                              'Instant confirmation, free cancellation.',
                              style: TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      if (_upcoming.isNotEmpty) ...[
                        const SectionHeader(title: 'Your reservations'),
                        ..._upcoming.map(_bookingTile),
                      ],
                      const SectionHeader(
                        title: 'Restaurants taking bookings',
                        subtitle: 'Slots every 30 minutes, 12:00 PM – 10:30 PM',
                      ),
                      ..._venues.map(_venueTile),
                      if (_past.isNotEmpty) ...[
                        const SectionHeader(title: 'Past bookings'),
                        ..._past.take(5).map(_bookingTile),
                      ],
                    ],
                  ),
                ),
    );
  }

  Widget _venueTile(Restaurant venue) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: InkWell(
        onTap: () => _openBooking(venue),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.divider),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppImage(
                url: venue.image,
                width: double.infinity,
                height: 132,
                borderRadius: 12,
                label: venue.name,
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(venue.name,
                              style: const TextStyle(
                                  fontSize: 14.5, fontWeight: FontWeight.w800)),
                        ),
                        Text('${venue.rating}★',
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${venue.cuisines.join(', ')} · ${venue.locality}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text('Flat 20% off bill',
                              style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary)),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => _openBooking(venue),
                          child: const Text('Book a table',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                        ),
                      ],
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

  Widget _bookingTile(TableBooking booking) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.canvas,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const Icon(Icons.event_available, color: AppColors.primary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(booking.restaurantName,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  Text(
                    '${booking.bookingDate} · ${booking.slot} · ${booking.guests} guests',
                    style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(booking.confirmationCode,
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
                Text(booking.status,
                    style: const TextStyle(fontSize: 10, color: AppColors.textTertiary)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BookingSheet extends StatefulWidget {
  const _BookingSheet({required this.venue, required this.repo});

  final Restaurant venue;
  final GrowthRepository repo;

  @override
  State<_BookingSheet> createState() => _BookingSheetState();
}

class _BookingSheetState extends State<_BookingSheet> {
  late DateTime _date;
  String? _slot;
  int _guests = 2;
  String _occasion = 'casual';
  bool _loading = false;
  List<Map<String, dynamic>> _slots = [];

  @override
  void initState() {
    super.initState();
    _date = DateTime.now();
    _loadSlots();
  }

  Future<void> _loadSlots() async {
    try {
      final slots = await widget.repo.diningSlots(
        widget.venue.slug,
        DateFormat('yyyy-MM-dd').format(_date),
      );
      final firstOpen = slots
          .where((s) => s['available'] == true)
          .map((s) => s['slot'] as String? ?? '')
          .firstWhere((s) => s.isNotEmpty, orElse: () => '');
      setState(() {
        _slots = slots;
        _slot = firstOpen.isEmpty ? null : firstOpen;
      });
    } catch (_) {
      setState(() => _slots = []);
    }
  }

  Future<void> _submit() async {
    if (_slot == null) {
      AppSnack.show(context, 'Pick a time slot', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final booking = await widget.repo.bookTable(
        restaurantId: widget.venue.id,
        date: DateFormat('yyyy-MM-dd').format(_date),
        slot: _slot!,
        guests: _guests,
        occasion: _occasion,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
      AppSnack.show(
        context,
        'Table for ${booking.guests} confirmed · ${booking.confirmationCode}',
      );
    } catch (e) {
      if (mounted) AppSnack.show(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final days = List.generate(7, (i) => DateTime.now().add(Duration(days: i)));
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.86,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
          Text(widget.venue.name,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          Text('${widget.venue.locality} · ${widget.venue.cuisines.join(', ')}',
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
          const SizedBox(height: 14),
          const Text('Date', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          SizedBox(
            height: 58,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: days.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final day = days[index];
                final selected = DateFormat('yyyy-MM-dd').format(day) ==
                    DateFormat('yyyy-MM-dd').format(_date);
                return InkWell(
                  onTap: () {
                    setState(() {
                      _date = day;
                      _slot = null;
                    });
                    _loadSlots();
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 58,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: selected ? AppColors.primary : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: selected ? AppColors.primary : AppColors.divider),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(DateFormat('EEE').format(day),
                            style: TextStyle(
                                fontSize: 10.5,
                                color: selected ? Colors.white : AppColors.textSecondary)),
                        Text('${day.day}',
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: selected ? Colors.white : AppColors.textPrimary)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          const Text('Guests', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [1, 2, 3, 4, 6, 8].map((count) {
              final selected = _guests == count;
              return ChoiceChip(
                label: Text('$count', style: const TextStyle(fontSize: 12)),
                selected: selected,
                selectedColor: AppColors.primary.withValues(alpha: 0.12),
                onSelected: (_) => setState(() => _guests = count),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          const Text('Occasion', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: const [
              ('casual', 'Casual'),
              ('birthday', 'Birthday'),
              ('anniversary', 'Anniversary'),
              ('business', 'Business'),
              ('date', 'Date night'),
            ].map((entry) {
              final selected = _occasion == entry.$1;
              return ChoiceChip(
                label: Text(entry.$2, style: const TextStyle(fontSize: 11.5)),
                selected: selected,
                selectedColor: AppColors.primary.withValues(alpha: 0.12),
                onSelected: (_) => setState(() => _occasion = entry.$1),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          const Text('Time', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          if (_slots.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('No slots left for this date — try another day.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _slots.map((slot) {
                final value = slot['slot'] as String? ?? '';
                final available = slot['available'] == true;
                final selected = _slot == value;
                return ChoiceChip(
                  label: Text(
                    value,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? Colors.white
                          : available
                              ? AppColors.textPrimary
                              : AppColors.textTertiary,
                      decoration: available ? null : TextDecoration.lineThrough,
                    ),
                  ),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: AppColors.primary,
                  backgroundColor: available ? Colors.white : AppColors.canvas,
                  side: BorderSide(
                    color: selected ? AppColors.primary : AppColors.divider,
                  ),
                  onSelected: available ? (_) => setState(() => _slot = value) : null,
                );
              }).toList(),
            ),
              ],
            ),
          ),
        ),
        Container(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 10,
            bottom: MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.divider)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _slot == null
                          ? 'Pick a time slot to continue'
                          : '$_guests guests · ${DateFormat('d MMM').format(_date)} · $_slot',
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ),
                  const Icon(Icons.free_cancellation_outlined,
                      size: 14, color: AppColors.textTertiary),
                  const SizedBox(width: 4),
                  const Text('Free cancellation',
                      style: TextStyle(fontSize: 11, color: AppColors.textTertiary)),
                ],
              ),
              const SizedBox(height: 8),
              AppButton(
                label: _loading ? 'Booking…' : 'Confirm reservation',
                onPressed: _loading ? null : _submit,
              ),
            ],
          ),
        ),
        ],
      ),
    );
  }
}
