import 'package:drift/drift.dart';

/// One figure Health measured, as the database holds it.
///
/// A type of its own and not a number, because drift writes every column of a
/// row into that row's `toString`, and a row ends up in an error or a failed
/// test sooner or later. This one says what it is and not what it reads
/// (decision 0015).
class HealthFigure {
  const HealthFigure(this.value);

  final num value;

  @override
  bool operator ==(Object other) =>
      other is HealthFigure && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'HealthFigure';
}

/// Whole beats a minute.
class WholeHealthFigure extends TypeConverter<HealthFigure, int> {
  const WholeHealthFigure();

  @override
  HealthFigure fromSql(int fromDb) => HealthFigure(fromDb);

  @override
  int toSql(HealthFigure value) => value.value.round();
}

/// Kilocalories.
class RealHealthFigure extends TypeConverter<HealthFigure, double> {
  const RealHealthFigure();

  @override
  HealthFigure fromSql(double fromDb) => HealthFigure(fromDb);

  @override
  double toSql(HealthFigure value) => value.value.toDouble();
}
