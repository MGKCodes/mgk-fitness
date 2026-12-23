import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../auth/presentation/form_pieces.dart' show ProblemLine;
import '../../auth/presentation/photo_page.dart';
import '../domain/run_point.dart';
import 'route_sketch.dart';

/// The page a finished run stands on: the photograph across the top with the
/// route drawn on it, the title and the way out over that, and everything else
/// scrolling from under them.
class FinishedPage extends StatefulWidget {
  const FinishedPage({
    super.key,
    required this.title,
    required this.points,
    required this.justFinished,
    required this.onEdit,
    required this.onDone,
    required this.children,
    this.wayOut = true,
    this.problem,
  });

  final String title;

  /// The trace. With fewer than two points the photograph stands alone.
  final List<RunPoint> points;

  /// Draws the route on, and makes the way out a close and not a back: there
  /// is no page behind a run that has just ended.
  final bool justFinished;

  /// Whether the title has a way back beside it. False when what is behind the
  /// page has already gone, and Done is the way on.
  final bool wayOut;

  /// Something that did not work, kept at the foot of the page above Done until
  /// the page is told otherwise. It has its own room, so it covers nothing.
  final String? problem;

  final VoidCallback? onEdit;
  final VoidCallback? onDone;
  final List<Widget> children;

  @override
  State<FinishedPage> createState() => _FinishedPageState();
}

class _FinishedPageState extends State<FinishedPage> {
  static const ImageProvider _photo = AssetImage(
    'assets/images/backgrounds/finished.jpg',
  );

  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    // Where [PageBar] ends.
    final double bar =
        math.max(MediaQuery.paddingOf(context).top - 10, 10) + 48;
    final double route = (screen.height * 0.19).clamp(96, 172);
    // How far down the words start, and how far down the photograph goes. It
    // is all but gone behind the first line.
    final double words = bar + route + 18;
    final double photo = words + 26;

    // A phone on its side has no room for a button that stays.
    final bool pinned = widget.onDone != null && screen.height >= 500;
    final String? problem = widget.problem;
    final bool foot = pinned || problem != null;
    final Widget? done = widget.onDone == null
        ? null
        : PillButton(label: 'Done', onPressed: widget.onDone);

    final Widget page = FadeUnderBar(
      child: SingleChildScrollView(
        controller: _scroll,
        child: PageColumn(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screen,
              words - bar,
              AppSpacing.screen,
              foot ? AppSpacing.xxl : screenFoot(context) + AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ...widget.children,
                if (done != null && !pinned) ...<Widget>[
                  const SizedBox(height: AppSpacing.xxl),
                  done,
                ],
              ],
            ),
          ),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.ground,
      // The scaffold's own foot, so that a notice stands above the button and
      // not on it.
      bottomNavigationBar: !foot
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                PageColumn(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.screen,
                      AppSpacing.sm,
                      AppSpacing.screen,
                      screenFoot(context),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (problem != null) ProblemLine(problem),
                        if (problem != null && pinned)
                          const SizedBox(height: AppSpacing.md),
                        if (pinned) ?done,
                      ],
                    ),
                  ),
                ),
              ],
            ),
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          // It goes up with the page, so words never scroll over it, and stays
          // put when the page is pulled down past its top.
          AnimatedBuilder(
            animation: _scroll,
            builder: (context, _) {
              final double up = _scroll.hasClients
                  ? math.max(0, _scroll.offset)
                  : 0;
              return Transform.translate(
                offset: Offset(0, -up),
                child: PhotoGround(
                  image: _photo,
                  height: photo,
                  alignment: Alignment.center,
                  scrim: const <ScrimStop>[(0, 0.25), (0.55, 0), (1, 1)],
                  child: widget.points.length < 2
                      ? null
                      : Stack(
                          children: <Widget>[
                            Positioned(
                              top: bar,
                              height: route,
                              left: 0,
                              right: 0,
                              child: Center(
                                child: SizedBox(
                                  width: math.min(screen.width * 0.585, 260),
                                  height: route,
                                  // Gone before it can pass under the title.
                                  child: Opacity(
                                    opacity: (1 - up / 60).clamp(0, 1),
                                    child: RouteSketch(
                                      points: widget.points,
                                      animate: widget.justFinished,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              );
            },
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PageBar(child: _bar(context)),
              Expanded(
                child: foot
                    ? ScrollEdgeFade(color: AppColors.ground, child: page)
                    : page,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bar(BuildContext context) {
    final bool pushed = widget.wayOut && Navigator.of(context).canPop();
    return Padding(
      // A button's own margin is its touch target, so the row ends nearer the
      // edge than the text does.
      padding: EdgeInsets.only(left: pushed ? 4 : AppSpacing.screen, right: 12),
      child: Row(
        children: <Widget>[
          if (pushed)
            widget.justFinished
                ? const CloseButton(color: AppColors.textPrimary)
                : const BackButton(color: AppColors.textPrimary),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                widget.title,
                style: AppType.text(18, weight: FontWeight.w600),
              ),
            ),
          ),
          if (widget.onEdit != null)
            AppIconButton(
              icon: Icons.edit_outlined,
              tooltip: 'Edit run',
              color: AppColors.textSoft,
              onPressed: widget.onEdit,
            ),
        ],
      ),
    );
  }
}
