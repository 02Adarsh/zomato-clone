import 'package:flutter_test/flutter_test.dart';
import 'package:zomato_clone/core/utils/formatters.dart';

void main() {
  group('Formatters.money', () {
    test('drops paise when the amount is whole', () {
      expect(Formatters.money(499), '₹499');
      expect(Formatters.money(499.00), '₹499');
      expect(Formatters.money(0), '₹0');
    });

    test('keeps two decimals for fractional bills', () {
      expect(Formatters.money(888.35), '₹888.35');
      expect(Formatters.money(41.35), '₹41.35');
    });
  });

  group('Formatters.compact', () {
    test('abbreviates large rating counts', () {
      expect(Formatters.compact(950), '950');
      expect(Formatters.compact(1500), '1.5k');
      expect(Formatters.compact(120000), '1.2L');
    });
  });

  group('Formatters.eta', () {
    test('renders minutes and hours', () {
      expect(Formatters.eta(0), 'Arriving now');
      expect(Formatters.eta(35), '35 mins');
      expect(Formatters.eta(60), '1 hr');
      expect(Formatters.eta(95), '1 hr 35 mins');
    });
  });
}
