import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// The pieces a run's screen and a race's are both made of. Each takes plain
/// values and draws them.

/// One figure: what it is called, how it is shown, and how it is said.
typedef Figure = ({String name, String shown, String said});

/// [text] with each pace in it kept on one line: `5:16 /km` could end a line on
/// its slash. A space that does not break, and nothing after the slash that
/// does.
String keepPacesWhole(String text) => text.replaceAllMapped(
  RegExp(r'(\d) /(km|mi)\b'),
  (m) => '${m[1]}\u00A0/\u2060${m[2]}',
);

/// The name of a section of the page.
class FinishedHeading extends StatelessWidget {
  const FinishedHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Semantics(
      header: true,
      child: Text(text, style: AppType.text(17, weight: FontWeight.w600)),
    ),
  );
}

/// The figure the screen is about, with the line over it that says which run
/// this is.
///
/// It counts up when the run has just finished. It is simply there when the
/// run is being looked up.
class FinishedNumeral extends StatelessWidget {
  const FinishedNumeral({
    super.key,
    required this.over,
    required this.value,
    required this.format,
    required this.said,
    required this.countUp,
    this.unit,
  });

  final String over;
  final double value;
  final String Function(double value) format;
  final String said;
  final bool countUp;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    ThinNumeral numeral(String text) => ThinNumeral(
      text,
      scale: NumeralScale.result,
      unit: unit,
      semanticsLabel: said,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          over,
          style: AppType.text(
            15,
            weight: FontWeight.w500,
            color: AppColors.textBody,
          ),
        ),
        const SizedBox(height: 2),
        if (countUp)
          CountUp(
            value: value,
            format: format,
            builder: (text, _) => numeral(text),
          )
        else
          numeral(format(value)),
      ],
    );
  }
}

/// The few figures under the numeral that need no name: a time, a pace and a
/// heart rate are known by how they are written. Anything else is a row in
/// [FiguresTable].
class FigureLine extends StatelessWidget {
  const FigureLine(this.figures, {super.key});

  final List<Figure> figures;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 18,
    runSpacing: AppSpacing.xs,
    children: <Widget>[
      for (final Figure figure in figures)
        Text(
          figure.shown,
          semanticsLabel: figure.said,
          style: AppType.text(
            16,
            weight: FontWeight.w500,
            color: AppColors.textBody,
            tabular: true,
          ),
        ),
    ],
  );
}

/// Figures by name, one to a row.
class FiguresTable extends StatelessWidget {
  const FiguresTable(this.figures, {super.key});

  final List<Figure> figures;

  @override
  Widget build(BuildContext context) => RuledTable(
    rows: <RuledRow>[
      for (final Figure figure in figures)
        RuledRow(
          height: 44,
          semanticsLabel: figure.said,
          cells: <RuledCell>[
            RuledCell(rowName(figure.name)),
            RuledCell.fit(rowFigure(figure.shown)),
          ],
        ),
    ],
  );
}

/// What a row of a table is called.
Widget rowName(String text) =>
    Text(text, style: AppType.text(16, color: AppColors.textBody));

/// The figure at the end of a row.
Widget rowFigure(String text) =>
    Text(text, style: AppType.text(17, weight: FontWeight.w300, tabular: true));

/// A bar in the middle of a row, longer for slower.
class RowBar extends StatelessWidget {
  const RowBar({super.key, required this.fraction, this.faint = false});

  /// Of the room there is.
  final double fraction;

  /// For a stretch that is not a whole one and must not be read beside them.
  final bool faint;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: AppSpacing.md),
    child: FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: fraction,
      child: Container(
        height: 6,
        decoration: BoxDecoration(
          color: faint ? AppColors.choiceEdge : AppColors.textPrimary,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    ),
  );
}

/// What the coach makes of the run, and the way to ask it more.
///
/// The one line is the coach's bar, as it is on Today and Plan: pressing it
/// opens the Coach tab with a question written and **not sent**. With nothing
/// true to say about the run, the bar asks instead ([askLabel]). In a build
/// with no coach to open, what there is to say is said without the bar.
class FinishedCoach extends StatelessWidget {
  const FinishedCoach({
    super.key,
    required this.headline,
    required this.detail,
    required this.askLabel,
    required this.onAsk,
    this.isNews = false,
  });

  /// Whether this took the place of other words while the page was open. A
  /// screen reader says so when it next has nothing to say.
  final bool isNews;

  final String? headline;
  final String? detail;
  final String askLabel;
  final VoidCallback? onAsk;

  @override
  Widget build(BuildContext context) {
    final String? found = headline == null ? null : keepPacesWhole(headline!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (onAsk != null)
          CoachBar(line: found ?? askLabel, onTap: onAsk)
        else if (found != null)
          Row(
            children: <Widget>[
              const CoachBadge(),
              const SizedBox(width: 11),
              Expanded(child: Text(found, style: AppType.finding)),
            ],
          ),
        if (detail case final String detail) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Semantics(
            liveRegion: isNews,
            child: Text(
              keepPacesWhole(detail),
              semanticsLabel: detail,
              style: AppType.body,
            ),
          ),
        ],
      ],
    );
  }
}

/// Something true about the run in one line, and what it means under it.
class FinishedFinding extends StatelessWidget {
  const FinishedFinding({
    super.key,
    required this.headline,
    required this.detail,
  });

  final String headline;
  final String detail;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Text(
        keepPacesWhole(headline),
        semanticsLabel: headline,
        style: AppType.finding,
      ),
      const SizedBox(height: AppSpacing.xs),
      Text(keepPacesWhole(detail), semanticsLabel: detail, style: AppType.body),
    ],
  );
}

/// Words with an icon that do something, starting on the page's margin.
class FinishedAction extends StatelessWidget {
  const FinishedAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: AppTextButton(
      label: label,
      icon: icon,
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        textStyle: AppType.text(15, weight: FontWeight.w600),
        padding: const EdgeInsets.only(right: AppSpacing.md),
        minimumSize: const Size(44, 48),
      ),
    ),
  );
}
