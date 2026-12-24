import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/tracking/domain/bar_load.dart';
import 'package:mgk_units/mgk_units.dart';

void main() {
  BarLoad? kg(double weight) =>
      BarLoad.of(Mass.kilograms(weight), MassUnit.kilograms);
  BarLoad? lb(double weight) =>
      BarLoad.of(Mass.pounds(weight), MassUnit.pounds);

  test('a weight is made of the bar and the heaviest plates that fit', () {
    final load = kg(62.5)!;
    expect(load.bar, 20);
    expect(load.side, <double>[20, 1.25]);
    expect(load.isExact, isTrue);
    expect(load.sideLabel, '20 + 1.25');
  });

  test('plates go on heaviest first', () {
    expect(kg(100)!.side, <double>[25, 15]);
    expect(kg(180)!.side, <double>[25, 25, 25, 5]);
    expect(kg(27.5)!.side, <double>[2.5, 1.25]);
  });

  test('the bar alone has nothing on it and says so', () {
    final load = kg(20)!;
    expect(load.side, isEmpty);
    expect(load.isExact, isTrue);
    expect(load.sideLabel, 'Bar only');
  });

  test('less than the bar weighs is not a bar to draw', () {
    expect(kg(15), isNull);
    expect(lb(40), isNull);
  });

  test('what no plate makes up is left over, and said', () {
    final load = kg(61)!;
    expect(load.side, <double>[20]);
    expect(load.left, closeTo(0.5, 0.0001));
    expect(load.isExact, isFalse);
  });

  test('pounds are loaded from a 45 with pound plates', () {
    expect(lb(135)!.bar, 45);
    expect(lb(135)!.side, <double>[45]);
    expect(lb(225)!.side, <double>[45, 45]);
    expect(lb(185)!.side, <double>[45, 25]);
    expect(lb(50)!.side, <double>[2.5]);
  });

  test('the plates add up to the figure shown, not to a conversion of it', () {
    // 100 kg is 220.46 lb, shown as 220: the plates are for 220.
    final load = BarLoad.of(const Mass.kilograms(100), MassUnit.pounds)!;
    expect(load.side, <double>[45, 35, 5, 2.5]);
    expect(load.isExact, isTrue);
  });

  test('a plate is labelled as it is stamped', () {
    expect(BarLoad.plateLabel(20), '20');
    expect(BarLoad.plateLabel(2.5), '2.5');
    expect(BarLoad.plateLabel(1.25), '1.25');
  });
}
