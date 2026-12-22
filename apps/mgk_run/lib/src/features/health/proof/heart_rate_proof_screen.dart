import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'channel_workout_proof.dart';
import 'workout_proof.dart';

enum _Phase { idle, starting, running, ending }

/// Answers one question on a real phone: does heart rate from headphones reach
/// a workout this app started, live? The script is docs/heart-rate-proof.md.
///
/// Everything here is on screen only. Nothing is stored, sent or logged, and
/// the event list deliberately names no heart rate or energy figure.
class HeartRateProofScreen extends StatefulWidget {
  const HeartRateProofScreen({
    super.key,
    this.proof = const ChannelWorkoutProof(),
  });

  final WorkoutProof proof;

  @override
  State<HeartRateProofScreen> createState() => _HeartRateProofScreenState();
}

class _HeartRateProofScreenState extends State<HeartRateProofScreen>
    with WidgetsBindingObserver {
  static const int _kept = 30;

  /// A silence this long between two readings goes in the event list.
  static const Duration _longGap = Duration(seconds: 20);

  StreamSubscription<ProofEvent>? _events;
  Timer? _tick;

  bool? _available;
  String _authorization = 'not asked yet';
  _Phase _phase = _Phase.idle;
  String _sessionState = 'none';
  bool _away = false;

  DateTime? _startedAt;
  Duration? _finalElapsed;
  double? _bpm;
  double? _energy;
  int _readings = 0;
  int _readingsAway = 0;
  DateTime? _firstReadingAt;
  DateTime? _lastReadingAt;
  Duration _longestGap = Duration.zero;
  Duration _longestDelay = Duration.zero;
  String? _source;
  ProofSummary? _summary;

  /// Newest first.
  final List<String> _log = <String>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_checkAvailable());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    unawaited(_events?.cancel());
    super.dispose();
  }

  /// Locking the phone and leaving the app look the same from here. Both are
  /// logged so readings can be placed against them.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && !_away) {
      _away = true;
      _note('Phone locked, or app in the background');
    } else if (state == AppLifecycleState.resumed && _away) {
      _away = false;
      _note('App back in front');
    }
  }

  Future<void> _checkAvailable() async {
    try {
      final available = await widget.proof.isAvailable();
      if (!mounted) return;
      if (available) {
        // Only now: with no iPhone half there is nothing to listen to.
        _events = widget.proof.events.listen(
          _onEvent,
          onError: (Object error) =>
              _note('Event channel: ${_describe(error)}'),
        );
      }
      setState(() => _available = available);
      _note('Live workout available: ${available ? 'yes' : 'no'}');
    } catch (error) {
      if (!mounted) return;
      setState(() => _available = false);
      _note('isAvailable failed: ${_describe(error)}');
    }
  }

  Future<void> _ask() async {
    try {
      final answer = await widget.proof.requestAuthorization();
      if (!mounted) return;
      setState(
        () => _authorization =
            'request ${answer.asked ? 'handled' : 'not handled'}, '
            'may save workouts: ${answer.canSaveWorkouts}. '
            'iOS never says whether reading was allowed.',
      );
      _note('May save workouts: ${answer.canSaveWorkouts}');
    } catch (error) {
      if (!mounted) return;
      setState(() => _authorization = 'failed');
      _note('Permission request failed: ${_describe(error)}');
    }
  }

  Future<void> _start() async {
    setState(() {
      _phase = _Phase.starting;
      _startedAt = null;
      _finalElapsed = null;
      _bpm = null;
      _energy = null;
      _readings = 0;
      _readingsAway = 0;
      _firstReadingAt = null;
      _lastReadingAt = null;
      _longestGap = Duration.zero;
      _longestDelay = Duration.zero;
      _source = null;
      _summary = null;
    });
    try {
      final startedAt = await widget.proof.start();
      // Lost between starting and this answer: the event already said so.
      if (!mounted || _phase != _Phase.starting) return;
      setState(() {
        _startedAt = startedAt;
        _phase = _Phase.running;
      });
      _tick?.cancel();
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
      _note('Session started');
    } catch (error) {
      if (!mounted) return;
      _stopped();
      _note('Start failed: ${_describe(error)}');
    }
  }

  Future<void> _end() async {
    setState(() => _phase = _Phase.ending);
    _note('Ending and saving');
    try {
      final summary = await widget.proof.end();
      if (!mounted) return;
      setState(() => _summary = summary);
      _note('Workout saved: ${summary.saved}');
    } catch (error) {
      if (!mounted) return;
      _note('End failed: ${_describe(error)}');
    }
    _stopped();
  }

  Future<void> _discard() async {
    try {
      final discarded = await widget.proof.discard();
      if (!mounted) return;
      _note(discarded ? 'Discarded, nothing saved' : 'No session to discard');
    } catch (error) {
      if (!mounted) return;
      _note('Discard failed: ${_describe(error)}');
    }
    _stopped();
  }

  void _stopped() {
    _tick?.cancel();
    _tick = null;
    setState(() {
      final startedAt = _startedAt;
      if (startedAt != null) {
        _finalElapsed ??= DateTime.now().difference(startedAt);
      }
      _phase = _Phase.idle;
    });
  }

  void _onEvent(ProofEvent event) {
    if (!mounted) return;
    switch (event) {
      case ProofState(:final from, :final to):
        setState(() => _sessionState = to);
        _note('Session: $from to $to');
      case ProofHeartRate():
        _onReading(event);
      case ProofEnergy(:final activeKilocalories):
        if (_energy == null) _note('First active energy figure arrived');
        setState(() => _energy = activeKilocalories);
      case ProofSource(:final described):
        if (described != _source) {
          setState(() => _source = described);
          _note('Heart rate from: $described');
        }
      case ProofError(:final step, :final domain, :final code, :final message):
        _note('Error at $step: $domain $code, $message');
      case ProofLost(:final message):
        _note('Session lost, nothing saved: $message');
        _stopped();
      case ProofNote(:final message):
        _note(message);
    }
  }

  void _onReading(ProofHeartRate reading) {
    final previous = _lastReadingAt;
    final gap = previous == null
        ? Duration.zero
        : reading.measuredAt.difference(previous);
    final delay = reading.receivedAt.difference(reading.measuredAt);
    if (previous == null) _note('First heart rate reading arrived');
    if (gap >= _longGap) {
      _note('No heart rate for ${gap.inSeconds} s, then it came back');
    }
    setState(() {
      _bpm = reading.bpm;
      _readings++;
      if (_away) _readingsAway++;
      _firstReadingAt ??= reading.receivedAt;
      _lastReadingAt = reading.measuredAt;
      if (gap > _longestGap) _longestGap = gap;
      if (delay > _longestDelay) _longestDelay = delay;
    });
  }

  void _note(String line) {
    if (!mounted) return;
    setState(() {
      _log.insert(0, '${_clock(DateTime.now())}  $line');
      if (_log.length > _kept) _log.removeLast();
    });
  }

  static String _describe(Object error) => switch (error) {
    PlatformException(:final code, :final message) => '$code, $message',
    MissingPluginException() => 'this build has no iPhone half',
    _ => '$error',
  };

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _clock(DateTime t) =>
      '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';

  static String _length(Duration d) =>
      '${_two(d.inMinutes)}:${_two(d.inSeconds % 60)}';

  static String _figure(double? value, String unit) =>
      value == null ? 'none' : '${value.round()} $unit';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final startedAt = _startedAt;
    final first = _firstReadingAt;
    final last = _lastReadingAt;
    final summary = _summary;
    final elapsed =
        _finalElapsed ??
        (startedAt == null ? null : DateTime.now().difference(startedAt));
    final toFirst = first == null || startedAt == null
        ? 'none yet'
        : '${first.difference(startedAt).inSeconds} s';
    final sinceLast = last == null
        ? 'none yet'
        : '${DateTime.now().difference(last).inSeconds} s';
    final idle = _phase == _Phase.idle;
    final running = _phase == _Phase.running;

    return Scaffold(
      appBar: AppBar(title: const Text('Heart rate proof')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: <Widget>[
            _Fact('Live workout available', switch (_available) {
              null => 'checking',
              true => 'yes',
              false => 'no',
            }),
            _Fact('Permission', _authorization),
            const SizedBox(height: AppSpacing.sm),
            AppOutlinedButton(
              label: 'Ask for Health permission',
              onPressed: _available == true && idle ? _ask : null,
              expand: true,
            ),
            const SizedBox(height: AppSpacing.sm),
            if (idle || _phase == _Phase.starting)
              AppFilledButton(
                label: 'Start',
                onPressed: _available == true && idle ? _start : null,
              )
            else
              AppFilledButton(
                label: 'End and save',
                onPressed: running ? _end : null,
              ),
            const SizedBox(height: AppSpacing.sm),
            // Open when idle too: it also ends a session left by a crash.
            AppOutlinedButton(
              label: 'Discard',
              onPressed: _available == true && (idle || running)
                  ? _discard
                  : null,
              expand: true,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              _bpm == null ? '--' : '${_bpm!.round()}',
              key: const Key('proof-bpm'),
              textAlign: TextAlign.center,
              style: theme.textTheme.displayLarge?.copyWith(
                fontSize: 96,
                color: AppColors.textPrimary,
              ),
            ),
            Text(
              'beats per minute',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            _Fact('Session', _sessionState),
            _Fact('Elapsed', elapsed == null ? 'none' : _length(elapsed)),
            _Fact('Heart rate readings', '$_readings'),
            _Fact('Readings while locked or away', '$_readingsAway'),
            _Fact('Time to first reading', toFirst),
            _Fact('Since the last reading', sinceLast),
            _Fact('Longest gap', '${_longestGap.inSeconds} s'),
            _Fact('Longest delay in arriving', '${_longestDelay.inSeconds} s'),
            _Fact('Heart rate from', _source ?? 'none yet'),
            _Fact('Active energy so far', _figure(_energy, 'kcal')),
            if (summary != null) ...<Widget>[
              const SizedBox(height: AppSpacing.lg),
              Text('Summary', style: theme.textTheme.titleMedium),
              _Fact('Workout saved', summary.saved),
              _Fact('Average', _figure(summary.averageBpm, 'bpm')),
              _Fact('Maximum', _figure(summary.maximumBpm, 'bpm')),
              _Fact(
                'Active energy',
                _figure(summary.activeKilocalories, 'kcal'),
              ),
              _Fact(
                'Duration',
                summary.duration == null ? 'none' : _length(summary.duration!),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Last $_kept events and errors',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final line in _log)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(line, style: theme.textTheme.bodySmall),
              ),
          ],
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
