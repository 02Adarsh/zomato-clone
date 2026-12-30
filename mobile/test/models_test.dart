import 'package:flutter_test/flutter_test.dart';
import 'package:zomato_clone/data/models/cart.dart';
import 'package:zomato_clone/data/models/catalog.dart';
import 'package:zomato_clone/data/models/order.dart';

void main() {
  group('Cart', () {
    final cart = Cart.fromJson({
      'id': 3,
      'restaurant': 18,
      'restaurant_name': 'Biryani Bhavan',
      'restaurant_min_order': '149.00',
      'restaurant_is_open': true,
      'coupon_code': 'FLAT100',
      'items': [
        {
          'id': 11,
          'menu_item': 65,
          'menu_item_name': 'Chicken Dum Biryani',
          'quantity': 2,
          'unit_price': '259.00',
          'line_total': '518.00',
          'is_veg': false,
          'variant_name': 'Full',
          'addon_details': [
            {'id': 9, 'name': 'Extra Raita', 'price': '40.00'}
          ],
        },
      ],
      'totals': {
        'item_count': 2,
        'subtotal': '518.00',
        'delivery_fee': '0.00',
        'packaging_charge': '25.00',
        'tax_amount': '25.90',
        'platform_fee': '5.00',
        'discount': '100.00',
        'tip': '20.00',
        'total': '493.90',
        'amount_to_free_delivery': '0.00',
        'free_delivery_threshold': 499,
      },
    });

    test('parses money strings from the Django API', () {
      expect(cart.restaurantName, 'Biryani Bhavan');
      expect(cart.totals.subtotal, 518.0);
      expect(cart.totals.total, 493.9);
      expect(cart.count, 2);
      expect(cart.hasItems, isTrue);
      expect(cart.isEmpty, isFalse);
    });

    test('exposes item quantity and line lookups', () {
      expect(cart.quantityFor(65), 2);
      expect(cart.quantityFor(999), 0);
      expect(cart.lineFor(65)?.variantName, 'Full');
      expect(cart.lineFor(65)?.addonNames, ['Extra Raita']);
    });

    test('knows when delivery became free', () {
      expect(cart.totals.qualifiesForFreeDelivery, isTrue);
      expect(cart.totals.hasDiscount, isTrue);
    });
  });

  group('Restaurant', () {
    test('parses list payload and defaults', () {
      final restaurant = Restaurant.fromJson({
        'id': 20,
        'name': 'Napoli Pizzeria',
        'slug': 'napoli-pizzeria',
        'cuisines': ['Pizza', 'Continental'],
        'rating': '4.7',
        'rating_count': 3,
        'price_for_two': '600.00',
        'is_currently_open': true,
        'distance_km': '1.8',
        'offer_text': '50% OFF up to ₹150',
      });
      expect(restaurant.cuisineLabel, 'Pizza, Continental');
      expect(restaurant.rating, 4.7);
      expect(restaurant.isOpen, isTrue);
      expect(restaurant.distanceKm, 1.8);
      expect(restaurant.isVegOnly, isFalse);
    });

    test('detects pure veg restaurants', () {
      final veg = Restaurant.fromJson({
        'id': 1,
        'name': 'Udupi Express',
        'slug': 'udupi-express',
        'veg_type': 'veg',
      });
      expect(veg.isVegOnly, isTrue);
      expect(veg.deliveryTimeLabel, '');
    });
  });

  group('OrderTracking', () {
    final tracking = OrderTracking.fromJson({
      'order_number': 'ZC123',
      'status': 'out_for_delivery',
      'status_label': 'Out for delivery',
      'progress': 88,
      'eta_minutes': 12,
      'is_active': true,
      'timeline': [
        {'status': 'placed', 'label': 'Placed', 'at': '2026-12-26T19:00:00Z'},
        {'status': 'accepted', 'label': 'Accepted', 'at': '2026-12-26T19:02:00Z'},
        {'status': 'preparing', 'label': 'Preparing', 'at': '2026-12-26T19:05:00Z'},
      ],
      'rider': {'name': 'Imran Ali', 'phone': '9000000003', 'vehicle': 'bike · BR01', 'rating': '4.5'},
      'delivery': {'address': 'Flat 402, Patna', 'otp': '1234'},
      'restaurant': {'name': 'Spicy Bites'},
    });

    test('walks the delivery timeline', () {
      expect(tracking.isStepDone('placed'), isTrue);
      expect(tracking.isStepDone('preparing'), isTrue);
      // reached the current status only through progress, not a log entry
      expect(tracking.isStepCurrent('out_for_delivery'), isTrue);
      expect(tracking.isStepDone('delivered'), isFalse);
      expect(tracking.rider?.name, 'Imran Ali');
      expect(tracking.otp, '1234');
    });
  });
}
