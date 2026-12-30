import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../state/cart_provider.dart';

/// Bottom-navigation shell shared by Home / Explore / Orders / Account.
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.child, required this.location});

  final Widget child;
  final String location;

  static const _tabs = [
    {'path': '/home', 'label': 'Home', 'icon': Icons.home_outlined, 'active': Icons.home},
    {
      'path': '/explore',
      'label': 'Explore',
      'icon': Icons.search_outlined,
      'active': Icons.search
    },
    {
      'path': '/orders',
      'label': 'Orders',
      'icon': Icons.receipt_long_outlined,
      'active': Icons.receipt_long
    },
    {
      'path': '/profile',
      'label': 'Account',
      'icon': Icons.person_outline,
      'active': Icons.person
    },
  ];

  int get _index {
    final matched = _tabs.indexWhere((tab) => location.startsWith(tab['path'] as String));
    return matched < 0 ? 0 : matched;
  }

  @override
  Widget build(BuildContext context) {
    // Each Zomato-style page now renders its own floating bottom bar
    // (explore bubble + Delivery | History + district), so the shell is a
    // simple passthrough.
    return child;
  }
}
