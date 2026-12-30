import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../core/config.dart';
import '../../core/widgets/common.dart';
import 'map_picker_screen.dart';
import '../../data/models/user.dart';
import '../../state/auth_provider.dart';
import '../../state/location_provider.dart';

class AddressesScreen extends StatefulWidget {
  const AddressesScreen({super.key});

  @override
  State<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends State<AddressesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<AuthProvider>().loadAddresses());
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('Saved addresses')),
      body: auth.addresses.isEmpty
          ? EmptyState(
              emoji: '📍',
              title: 'No saved addresses',
              message: 'Add an address to start ordering.',
              actionLabel: 'Add address',
              onAction: () => _editAddress(),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: auth.addresses.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final address = auth.addresses[index];
                final selected = auth.selectedAddress?.id == address.id;
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected ? AppColors.primary : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            address.title == 'Home'
                                ? Icons.home_outlined
                                : address.title == 'Work'
                                    ? Icons.work_outline
                                    : Icons.place_outlined,
                            size: 18,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 8),
                          Text(address.title,
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                          const SizedBox(width: 8),
                          if (address.isDefault)
                            const Pill(label: 'DEFAULT', color: AppColors.success),
                          const Spacer(),
                          if (selected)
                            const Icon(Icons.check_circle, size: 18, color: AppColors.primary),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(address.subtitle,
                          style: const TextStyle(
                              fontSize: 12.5, color: AppColors.textSecondary, height: 1.45)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          TextButton(
                            onPressed: () => _editAddress(address: address),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(0, 30),
                              textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                            child: const Text('Edit'),
                          ),
                          const SizedBox(width: 16),
                          TextButton(
                            onPressed: () =>
                                context.read<AuthProvider>().setDefaultAddress(address.id),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(0, 30),
                              textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                              foregroundColor: AppColors.textSecondary,
                            ),
                            child: const Text('Set as default'),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () =>
                                context.read<AuthProvider>().deleteAddress(address.id),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(0, 30),
                              textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () {
                            context.read<AuthProvider>().selectAddress(address);
                            Navigator.pop(context);
                          },
                          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38)),
                          child: const Text('Deliver here',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: AppButton(
            label: 'Add new address',
            icon: Icons.add_location_alt_outlined,
            onPressed: () => _editAddress(),
          ),
        ),
      ),
    );
  }

  Future<void> _editAddress({AddressModel? address}) async {
    final formKey = GlobalKey<FormState>();
    final line1 = TextEditingController(text: address?.line1 ?? '');
    final line2 = TextEditingController(text: address?.line2 ?? '');
    final pincode = TextEditingController(text: address?.pincode ?? '');
    final receiver = TextEditingController(text: address?.receiverName ?? '');
    String label = address?.label ?? 'home';
    final location = context.read<LocationProvider>();
    PickedPlace? picked = (address != null && address.latitude != null)
        ? PickedPlace(
            lat: address.latitude!,
            lng: address.longitude ?? AppConfig.defaultLng,
            address: address.subtitle,
          )
        : null;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 18,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(address == null ? 'Add a new address' : 'Edit address',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () async {
                      final result = await Navigator.of(context).push<PickedPlace>(
                        MaterialPageRoute(
                          builder: (_) => MapPickerScreen(
                            initialLat: picked?.lat,
                            initialLng: picked?.lng,
                            initialAddress: picked?.address ?? '',
                          ),
                        ),
                      );
                      if (result == null) return;
                      setSheetState(() {
                        picked = result;
                        if (result.area.isNotEmpty) line2.text = result.area;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.canvas,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.divider),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.map_outlined, size: 18, color: AppColors.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Pick location on map',
                                    style: TextStyle(
                                        fontSize: 12.5, fontWeight: FontWeight.w800)),
                                Text(
                                  picked == null
                                      ? 'Drag the map to your door, like Zomato'
                                      : (picked!.area.isNotEmpty
                                          ? picked!.area
                                          : picked!.address),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 11, color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right, size: 18, color: AppColors.textTertiary),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: ['home', 'work', 'other']
                        .map(
                          (option) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(option[0].toUpperCase() + option.substring(1)),
                              selected: label == option,
                              onSelected: (_) => setSheetState(() => label = option),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: line1,
                    validator: (v) => Validators.required(v, 'Address line'),
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Flat / House / Building'),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: line2,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Street / Area / Landmark'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: location.city,
                          readOnly: true,
                          decoration: const InputDecoration(labelText: 'City'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: pincode,
                          keyboardType: TextInputType.number,
                          validator: Validators.pincode,
                          decoration: const InputDecoration(labelText: 'Pincode'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: receiver,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                        labelText: 'Receiver name (optional)'),
                  ),
                  const SizedBox(height: 16),
                  AppButton(
                    label: 'Save address',
                    onPressed: () {
                      if (!formKey.currentState!.validate()) return;
                      Navigator.pop(context, true);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (saved != true || !mounted) return;
    final auth = context.read<AuthProvider>();
    final ok = await auth.saveAddress(AddressModel(
      id: address?.id ?? 0,
      label: label,
      line1: line1.text.trim(),
      line2: line2.text.trim(),
      city: location.city,
      state: 'Bihar',
      pincode: pincode.text.trim(),
      receiverName: receiver.text.trim(),
      receiverPhone: auth.user?.phone ?? '',
      latitude: picked?.lat ?? location.latitude,
      longitude: picked?.lng ?? location.longitude,
      isDefault: address?.isDefault ?? auth.addresses.isEmpty,
    ));
    if (!mounted) return;
    AppSnack.show(context, ok ? 'Address saved' : (auth.error ?? 'Could not save'),
        error: !ok);
  }
}
