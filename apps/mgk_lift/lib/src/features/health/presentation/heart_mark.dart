import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:mgk_health/mgk_health.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';

/// The heart beside a set: `128 BPM`, small and quiet.
///
/// Every state stands in the same height, so a reading arriving or going never
/// moves the sheet under a finger. Off is nothing at all.
class HeartMark extends StatelessWidget {
  const HeartMark({super.key, required this.heart});

  final ValueListenable<LiveHeart> heart;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<LiveHeart>(
    valueListenable: heart,
    builder: (context, heart, _) => switch (heart) {
      HeartOff() => const SizedBox.shrink(),
      HeartWaiting() => const _NoReading(size: 15),
      HeartLost() => const _NoReading(size: 15, lost: true),
      HeartReading(:final int bpm) => Semantics(
        label: heartSaid(bpm),
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            Text(
              '$bpm',
              style: LiftType.text(15, weight: LiftType.heavy, height: 1),
            ),
            const SizedBox(width: 5),
            Text('BPM', style: LiftType.cap().copyWith(height: 1)),
          ],
        ),
      ),
    },
  );
}

/// The heart beside the rest, read from further away. As wide in every state,
/// so the time left does not shift when a reading comes or goes.
class RestHeart extends StatelessWidget {
  const RestHeart({super.key, required this.heart});

  final ValueListenable<LiveHeart> heart;

  static const double _width = 76;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<LiveHeart>(
    valueListenable: heart,
    builder: (context, heart, _) {
      final Widget shown;
      switch (heart) {
        case HeartOff():
          return const SizedBox.shrink();
        case HeartWaiting():
          shown = const _NoReading(size: 26);
        case HeartLost():
          shown = const _NoReading(size: 26, lost: true);
        case HeartReading(:final int bpm):
          shown = Semantics(
            label: heartSaid(bpm),
            excludeSemantics: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text('$bpm', style: LiftType.hero(34)),
                Text('BPM', style: LiftType.cap()),
              ],
            ),
          );
      }
      return SizedBox(
        width: _width,
        child: Align(
          alignment: AlignmentDirectional.bottomEnd,
          heightFactor: 1,
          child: shown,
        ),
      );
    },
  );
}

/// The mark with no number by it: waiting for the first reading, or, dimmed,
/// for one that has stopped coming.
class _NoReading extends StatelessWidget {
  const _NoReading({required this.size, this.lost = false});

  final double size;
  final bool lost;

  @override
  Widget build(BuildContext context) => Semantics(
    label: lost ? 'Heart rate, no reading' : 'Heart rate, no reading yet',
    child: Opacity(
      opacity: lost ? AppOpacity.disabled : 1,
      child: Icon(
        lost ? Icons.favorite : Icons.favorite_border,
        size: size,
        color: AppColors.textLabel,
      ),
    ),
  );
}

String heartSaid(int bpm) => 'Heart rate $bpm beats per minute';
