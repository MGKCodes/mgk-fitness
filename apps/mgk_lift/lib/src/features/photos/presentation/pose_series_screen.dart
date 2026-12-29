import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../domain/progress_photo.dart';
import 'photo_sheets.dart';
import 'photo_words.dart';
import 'photos_surface.dart';
import 'series_playback_screen.dart';

/// One pose, every week of it.
///
/// A grid rather than a list: the comparison is the content, and thumbnails side
/// by side are the only layout where twelve weeks fit on one screen. Missed
/// weeks are drawn as empty slots rather than closed up, because a gap is
/// information — it is the week you did not take one.
class PoseSeriesScreen extends StatefulWidget {
  const PoseSeriesScreen({
    super.key,
    required this.series,
    required this.thisWeek,
    required this.library,
    this.onAdd,
    this.source,
    this.inAccount = false,
  });

  final PoseSeries series;
  final DateTime thisWeek;
  final PhotoLibrary library;
  final VoidCallback? onAdd;

  /// Needed to fill a week other than this one. Null leaves past gaps
  /// read-only.
  final PhotoSource? source;

  /// Whether these photos are backed up, so deleting one deletes it there as
  /// well. See [confirmPhotoDelete].
  final bool inAccount;

  @override
  State<PoseSeriesScreen> createState() => _PoseSeriesScreenState();
}

class _PoseSeriesScreenState extends State<PoseSeriesScreen> {
  late PoseSeries _series = widget.series;

  Future<void> _reload() async {
    final all = await widget.library.all();
    if (!mounted) return;
    setState(() {
      _series = PoseSeries(
        pose: _series.pose,
        photos: all.where((p) => p.pose == _series.pose).toList(),
      );
    });
  }

  /// Every week from the first photo to this one, newest first — including the
  /// ones with nothing in them.
  List<DateTime> get _weeks {
    if (_series.photos.isEmpty) return <DateTime>[widget.thisWeek];
    final oldest = _series.photos.last.weekStart;
    final weeks = <DateTime>[];
    for (
      var w = widget.thisWeek;
      !w.isBefore(oldest);
      // By the calendar, not by 168 hours: over a change of the clocks those
      // land an hour off midnight, and every photo beyond read as missed.
      w = DateTime(w.year, w.month, w.day - 7)
    ) {
      weeks.add(w);
    }
    return weeks;
  }

  ProgressPhoto? _photoFor(DateTime week) {
    for (final p in _series.photos) {
      if (p.weekStart == week) return p;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final weeks = _weeks;
    final canPlay = _series.sequence.length >= 2;
    final columns = isLargeText(context) ? 2 : 3;
    final width = MediaQuery.sizeOf(context).width - 2 * _edge;
    final cell = (width - (columns - 1) * _gap) / columns;

    return Scaffold(
      backgroundColor: AppColors.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            PageHead(_series.pose.label),
            Expanded(
              child: CustomScrollView(
                slivers: <Widget>[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screen,
                      AppSpacing.sm,
                      AppSpacing.screen,
                      AppSpacing.lg,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _Play(
                        series: _series,
                        onPlay: canPlay
                            ? () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      SeriesPlaybackScreen(series: _series),
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      _edge,
                      0,
                      _edge,
                      MediaQuery.paddingOf(context).bottom + AppSpacing.lg,
                    ),
                    sliver: SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: AppSpacing.md,
                        crossAxisSpacing: _gap,
                        // Portrait, as a body photo is taken: a square cell
                        // crops the head or the feet out of every one. The
                        // date has its own line under it.
                        mainAxisExtent:
                            cell * 4 / 3 + _Cell.dateHeight(context),
                      ),
                      itemCount: weeks.length,
                      itemBuilder: (context, i) {
                        final week = weeks[i];
                        final photo = _photoFor(week);
                        final isThisWeek = week == widget.thisWeek;
                        return _Cell(
                          week: week,
                          photo: photo,
                          isThisWeek: isThisWeek,
                          // Any empty week can be filled, not only the current
                          // one. Someone who took a photo in July and forgot to
                          // import it had no route to put it in the slot: the
                          // gap was permanent.
                          onTap: photo != null
                              ? () => _actions(photo)
                              : isThisWeek
                              ? widget.onAdd
                              : widget.source == null
                              ? null
                              : () => _backfill(week),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The grid stands nearer the edges than the words do: the photographs are
  /// what the page is for.
  static const double _edge = 12;
  static const double _gap = 6;

  /// Fills a week that has already passed, from the gallery.
  ///
  /// Gallery only, deliberately: a photo taken today cannot be a record of
  /// three weeks ago, so offering the camera here would invite exactly the
  /// wrong thing.
  Future<void> _backfill(DateTime week) async {
    final source = widget.source;
    if (source == null) return;
    final path = await source.pickFromGallery();
    if (path == null) return;
    await widget.library.put(
      pose: _series.pose,
      weekStart: week,
      sourcePath: path,
      takenAt: week,
    );
    await _reload();
  }

  Future<void> _actions(ProgressPhoto photo) async {
    final action = await showPhotoActionsSheet(context, photo);

    if (action == 'exclude') {
      await widget.library.setExcluded(photo.id, excluded: !photo.isExcluded);
      await _reload();
    } else if (action == 'delete' && mounted) {
      await _confirmDelete(photo);
    }
  }

  Future<void> _confirmDelete(ProgressPhoto photo) async {
    final confirmed = await confirmPhotoDelete(
      context,
      inAccount: widget.inAccount,
    );
    if (confirmed != true) return;
    await widget.library.delete(photo.id);
    await _reload();
  }
}

/// How much there is of the pose, and the way to see it run.
class _Play extends StatelessWidget {
  const _Play({required this.series, required this.onPlay});

  final PoseSeries series;

  /// Null under two photos. One played back is a photo, and offering it would
  /// be the app pretending.
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Text(
        extentOf(series),
        style: LiftType.text(20, weight: LiftType.heavy, height: 1.2),
      ),
      const SizedBox(height: AppSpacing.md),
      SlabButton(label: 'Play the sequence', onPressed: onPlay),
      if (onPlay == null) ...<Widget>[
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Two photos are needed to compare',
          style: LiftType.text(14, color: AppColors.textLabel, height: 1.4),
        ),
      ],
    ],
  );
}

/// One week: its photo with nothing over it, and its date underneath.
class _Cell extends StatelessWidget {
  const _Cell({
    required this.week,
    required this.photo,
    required this.isThisWeek,
    required this.onTap,
  });

  final DateTime week;
  final ProgressPhoto? photo;
  final bool isThisWeek;
  final VoidCallback? onTap;

  static const double _dateGap = 4;

  /// The room the date takes under a photo.
  static double dateHeight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(LiftType.floor) * 1.4 + _dateGap;

  @override
  Widget build(BuildContext context) {
    final photo = this.photo;
    final skipped = photo?.isExcluded ?? false;
    return Semantics(
      container: true,
      button: onTap != null,
      label: <String>[
        isThisWeek ? 'This week' : 'Week of ${longDay(week)}',
        if (photo != null)
          skipped ? 'photo, skipped in the sequence' : 'photo'
        else if (isThisWeek)
          onTap == null ? 'no photo' : 'no photo yet, add one'
        else
          onTap == null ? 'missed' : 'missed, add a photo',
      ].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: PressScale(
        haptic: false,
        enabled: onTap != null,
        onTap: onTap,
        focusRadius: SlabTag.radius,
        child: ColoredBox(
          // Clear, not absent: the date takes the press too.
          color: Colors.transparent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: photo == null
                    ? _Gap(isThisWeek: isThisWeek)
                    : ClipRRect(
                        borderRadius: SlabTag.radius,
                        child: PhotoThumb(path: photo.path),
                      ),
              ),
              const SizedBox(height: _dateGap),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: <Widget>[
                    if (skipped) ...const <Widget>[
                      Icon(
                        Icons.visibility_off_outlined,
                        size: 14,
                        color: AppColors.textLabel,
                      ),
                      SizedBox(width: 4),
                    ],
                    Text(
                      shortDay(week),
                      style: LiftType.text(
                        LiftType.floor,
                        height: 1.4,
                        color: photo == null
                            ? AppColors.textLabel
                            : AppColors.textBody,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A week with no photo in it.
///
/// A gap is information: it is the week you did not take one. A faint dash
/// read as a rendering failure instead, so a missed week says so in words.
class _Gap extends StatelessWidget {
  const _Gap({required this.isThisWeek});

  final bool isThisWeek;

  @override
  Widget build(BuildContext context) => Container(
    alignment: Alignment.center,
    padding: const EdgeInsets.all(AppSpacing.xs),
    decoration: BoxDecoration(
      border: Border.all(
        color: isThisWeek ? AppColors.textPrimary : AppColors.hairline,
      ),
      borderRadius: SlabTag.radius,
    ),
    child: isThisWeek
        ? const Icon(Icons.add, size: 22, color: AppColors.textPrimary)
        : FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'Missed',
              style: LiftType.text(LiftType.floor, color: AppColors.textLabel),
            ),
          ),
  );
}
