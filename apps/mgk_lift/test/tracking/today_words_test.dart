import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/profile/presentation/you_words.dart';
import 'package:mgk_lift/src/features/tracking/presentation/today_words.dart';
import 'package:mgk_units/mgk_units.dart';

void main() {
  test(
    'a total has a comma at the thousands, and its decimal if it has one',
    () {
      expect(totalOf(0), '0');
      expect(totalOf(999), '999');
      expect(totalOf(1000), '1,000');
      expect(totalOf(8220), '8,220');
      expect(totalOf(1102.5), '1,102.5');
      expect(totalOf(47500), '47,500');
      expect(totalOf(1234567.5), '1,234,567.5');
      expect(totalLabel(8220, MassUnit.kilograms), '8,220 kg');
      expect(totalLabel(500, MassUnit.pounds), '1,102 lb');
    },
  );

  test('the large figures on You are written the same way', () {
    expect(compactVolume(1102, MassUnit.pounds), '1,102 lb');
    expect(compactVolume(25300, MassUnit.pounds), '25,300 lb');
    // Tonnes past four figures, where there is no comma to need.
    expect(compactVolume(47500, MassUnit.kilograms), '47.5 t');
  });
}
