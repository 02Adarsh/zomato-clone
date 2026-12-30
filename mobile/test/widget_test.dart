import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zomato_clone/core/theme/app_theme.dart';
import 'package:zomato_clone/core/widgets/common.dart';
import 'package:zomato_clone/core/widgets/rating_badge.dart';
import 'package:zomato_clone/core/widgets/veg_badge.dart';

Widget wrap(Widget child) => MaterialApp(theme: AppTheme.light, home: Scaffold(body: child));

void main() {
  testWidgets('EmptyState shows title, message and CTA', (tester) async {
    var tapped = false;
    await tester.pumpWidget(wrap(EmptyState(
      title: 'Your cart is empty',
      message: 'Add items from a restaurant to get started.',
      actionLabel: 'Browse restaurants',
      onAction: () => tapped = true,
    )));

    expect(find.text('Your cart is empty'), findsOneWidget);
    expect(find.text('Add items from a restaurant to get started.'), findsOneWidget);

    await tester.tap(find.text('Browse restaurants'));
    await tester.pump();
    expect(tapped, isTrue);
  });

  testWidgets('RatingBadge renders rating and count', (tester) async {
    await tester.pumpWidget(wrap(const RatingBadge(rating: 4.5, count: 1200)));
    expect(find.text('4.5'), findsOneWidget);
    expect(find.text('1.2k'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
  });

  testWidgets('QuantityStepper reports increments and decrements', (tester) async {
    var value = 1;
    await tester.pumpWidget(wrap(StatefulBuilder(
      builder: (context, setState) => QuantityStepper(
        quantity: value,
        onIncrement: () => setState(() => value++),
        onDecrement: () => setState(() => value--),
      ),
    )));

    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pump();
    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.remove_rounded));
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('VegBadge renders without overflowing at small sizes', (tester) async {
    await tester.pumpWidget(wrap(const Row(children: [
      VegBadge(isVeg: true),
      VegBadge(isVeg: false, size: 10),
    ])));
    expect(tester.takeException(), isNull);
    expect(find.byType(VegBadge), findsNWidgets(2));
  });

  testWidgets('BillRow renders FREE instead of a zero fee', (tester) async {
    await tester.pumpWidget(wrap(const BillRow(label: 'Delivery fee', value: 0, free: true)));
    expect(find.text('Delivery fee'), findsOneWidget);
    expect(find.text('FREE'), findsOneWidget);
  });
}
