import 'package:flutter/material.dart';


/// Bottom-navigation shell shared by Home / Explore / Orders / Account.
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.child, required this.location});

  final Widget child;
  final String location;

  @override
  Widget build(BuildContext context) {
    // Each Zomato-style page now renders its own floating bottom bar
    // (explore bubble + Delivery | History + district), so the shell is a
    // simple passthrough.
    return child;
  }
}
