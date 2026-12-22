part of '../home_shell.dart';

/// The tour that plays over the shell (ADR-0050).
mixin _ShellTour on _ShellBase {
  /// The controls the tour can light, by name, registered by the tabs below
  /// the shell's [WalkthroughScope].
  final WalkthroughTargets _tourTargets = WalkthroughTargets();

  /// The tour, while it is running over the shell.
  RunTour? _tour;

  /// Set from [HomeShell.walkthroughOnOpen] until the tour has started, which
  /// is a frame later: the coach's mark is drawn at rest for the tour from
  /// the first frame, rather than starting its line and being cut off.
  late bool _tourPending = widget.walkthroughOnOpen;

  bool get _touring => _tour != null || _tourPending;

  /// Plays the tour over the shell, from [from] (ADR-0050).
  void _startTour({TourStep from = TourStep.today}) {
    if (!mounted || _tour != null) return;
    final tour = RunTour(
      overlay: Overlay.of(context, rootOverlay: true),
      targets: _tourTargets,
      goTo: (place) {
        if (!mounted) return;
        setState(
          () => _index = switch (place) {
            TourPlace.home => 0,
            TourPlace.plan => _planTab,
            TourPlace.profile => _profileTab,
          },
        );
      },
      isSignedIn: () => widget.auth.isSignedIn,
      onEnded: _tourEnded,
      from: from,
    );
    setState(() {
      _tour = tour;
      _tourPending = false;
    });
    tour.start();
  }

  void _tourEnded() {
    if (mounted) {
      setState(() {
        _tour = null;
        _tourPending = false;
      });
    }
    widget.onWalkthroughEnded?.call();
  }

  /// Settings' *Show me around*: Settings closes, and the tour plays from the
  /// top over the shell. Back to the shell's own route rather than the first,
  /// since a test or the preview may push the shell over something.
  void _showAround() {
    final shell = ModalRoute.of(context);
    Navigator.of(context).popUntil((route) => route == shell || route.isFirst);
    _startTour();
  }
}
