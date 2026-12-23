import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../auth/presentation/photo_page.dart' show PageBar;
import '../domain/run_point.dart';
import '../domain/split_marker.dart';
import 'route_map.dart';

/// A finished run's map in its page: the streets, the route and a pin for each
/// kilometre or mile. Pressing it opens the same map over the whole screen.
///
/// **It is not dragged or zoomed here.** It stands in the middle of a page that
/// scrolls, and a map that takes the finger stops the page under it.
class RunMapPreview extends StatelessWidget {
  const RunMapPreview({
    super.key,
    required this.points,
    required this.markers,
    this.unit = UnitSystem.metric,
  });

  final List<RunPoint> points;
  final List<SplitMarker> markers;

  /// What a pin counts.
  final UnitSystem unit;

  static const double _height = 200;

  @override
  Widget build(BuildContext context) {
    final RouteMap map = RouteMap(
      points: points,
      splitMarkers: markers,
      splitUnit: unit,
      interactive: false,
      // Drawn below, outside the button, so that it can still be pressed.
      showCredit: false,
    );
    return SizedBox(
      height: _height,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Semantics(
            button: true,
            label: 'Open the map of your route',
            onTap: () => _open(context),
            excludeSemantics: true,
            child: PressScale(
              haptic: false,
              scale: 0.99,
              onTap: () => _open(context),
              focusRadius: AppRadius.cardAll,
              child: ClipRRect(
                borderRadius: AppRadius.cardAll,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    map,
                    // Over the map, so the press is the button's and not the
                    // map's.
                    const ColoredBox(color: Colors.transparent),
                    const Positioned(
                      top: AppSpacing.sm,
                      right: AppSpacing.sm,
                      child: _Enlarge(),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (map.tileUrlTemplate.isNotEmpty && map.attribution.isNotEmpty)
            Positioned(
              right: 6,
              bottom: 4,
              child: MapCredit(text: map.attribution),
            ),
        ],
      ),
    );
  }

  void _open(BuildContext context) => Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) =>
          RunMapScreen(points: points, markers: markers, unit: unit),
    ),
  );
}

class _Enlarge extends StatelessWidget {
  const _Enlarge();

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    decoration: BoxDecoration(
      color: AppColors.ground.withValues(alpha: 0.7),
      shape: BoxShape.circle,
      border: Border.all(color: AppColors.veilEdge),
    ),
    child: const Icon(
      Icons.open_in_full,
      size: 15,
      color: AppColors.textPrimary,
    ),
  );
}

/// The map of a finished run over the whole screen, to drag and to zoom.
class RunMapScreen extends StatelessWidget {
  const RunMapScreen({
    super.key,
    required this.points,
    required this.markers,
    this.unit = UnitSystem.metric,
  });

  final List<RunPoint> points;
  final List<SplitMarker> markers;

  /// What a pin counts.
  final UnitSystem unit;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: AppColors.ground,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          RouteMap(
            points: points,
            splitMarkers: markers,
            splitUnit: unit,
            creditInsets: EdgeInsets.only(
              right: safe.right + 6,
              bottom: safe.bottom + 4,
            ),
          ),
          Align(
            alignment: Alignment.topCenter,
            child: DecoratedBox(
              // Under the title and the way back, whatever the streets are.
              decoration: BoxDecoration(
                gradient: PhotoGround.gradient(
                  AppColors.ground,
                  const <ScrimStop>[(0, 0.9), (0.6, 0.7), (1, 0)],
                ),
              ),
              child: PageBar(
                child: Padding(
                  padding: const EdgeInsets.only(left: 4, right: 12),
                  child: Row(
                    children: <Widget>[
                      const BackButton(color: AppColors.textPrimary),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Route',
                            style: AppType.text(18, weight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
