import 'package:flutter/material.dart';

/// Text in a narrow column: a day, a column's name, a seventh of a week.
///
/// It grows with the reader's text up to [most], where its column is full.
/// Past that each line would shrink or wrap by a different amount, and a
/// column whose rows are all different sizes is harder to read than one that
/// stopped growing. What the column names is beside it at the full size.
class ColumnText extends StatelessWidget {
  const ColumnText(this.child, {super.key, this.most = 1.2});

  final Widget child;
  final double most;

  @override
  Widget build(BuildContext context) =>
      MediaQuery.withClampedTextScaling(maxScaleFactor: most, child: child);
}
