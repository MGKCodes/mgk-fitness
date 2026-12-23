import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/coach_lookup.dart' show isoDate;
import '../domain/screen_words.dart';
import 'coach_service.dart' show CoachService;

/// What became of one call.
sealed class ScreenReply {
  const ScreenReply();
}

/// The server answered. [data] is not checked yet.
class ScreenAnswered extends ScreenReply {
  const ScreenAnswered(this.data);

  final Object? data;
}

/// It left the phone and nothing usable came back: refused, failed, too slow,
/// or nobody can say. **This is the one try**, whatever the reason.
class ScreenNoAnswer extends ScreenReply {
  const ScreenNoAnswer();
}

/// It never left the phone, so it was not a try.
class ScreenNotSent extends ScreenReply {
  const ScreenNotSent();
}

/// The server read the account and found no yes that covers these. One given a
/// moment ago may not have reached it yet, so it was not the try.
class ScreenNotAgreed extends ScreenReply {
  const ScreenNotAgreed();
}

/// Asks the coach for a few words for one screen.
abstract interface class ScreenWordsClient {
  /// One call. Never throws, and never tries again.
  Future<ScreenReply> ask(ScreenRequest request);
}

/// The real [ScreenWordsClient].
///
/// **Not `CoachService`, on purpose.** That one retries, signs in again and
/// turns a refusal into words for the runner, because somebody is waiting for
/// an answer. Nobody asked for this, so nobody is told it failed: a missing
/// subscription (402) and a limit (429) are the same nothing as a timeout, and
/// a missing permission (403) is one the keeper tries again later.
///
/// It gates nothing. `ScreenWordsKeeper` decides whether a call may be made.
class SupabaseScreenWordsClient implements ScreenWordsClient {
  SupabaseScreenWordsClient({
    FunctionsClient Function()? functions,
    DateTime Function()? now,
    this.timeout = const Duration(seconds: 30),
  }) : _functions = functions ?? (() => Supabase.instance.client.functions),
       _now = now ?? DateTime.now;

  final FunctionsClient Function() _functions;
  final DateTime Function() _now;

  /// The server gives the model 20 seconds on these.
  final Duration timeout;

  @override
  Future<ScreenReply> ask(ScreenRequest request) async {
    final now = _now();
    final model = CoachService.debugModelOverride;
    try {
      final response = await _functions()
          .invoke(
            'coach',
            body: <String, dynamic>{
              'surface': request.surface.wire,
              ...request.fields,
              'local_date': isoDate(now),
              'utc_offset_minutes': now.timeZoneOffset.inMinutes,
              if (kDebugMode && model != null && model.isNotEmpty)
                'model': model,
            },
          )
          .timeout(timeout);
      return response.status == 200
          ? ScreenAnswered(response.data)
          : const ScreenNoAnswer();
    } on FunctionException catch (e) {
      final details = e.details;
      return e.status == 403 &&
              details is Map &&
              details['error'] == 'consent_required'
          ? const ScreenNotAgreed()
          : const ScreenNoAnswer();
    } on TimeoutException {
      return const ScreenNoAnswer();
    } catch (e) {
      // Nothing about it is logged. What was being sent is health data.
      return neverLeft(e) ? const ScreenNotSent() : const ScreenNoAnswer();
    }
  }

  /// Whether [error] is one of those a phone gives before it has reached
  /// anything.
  ///
  /// By its words, because `dart:io` is not there on the web and the HTTP client
  /// wraps what it throws. **Only those known to come first are listed**: a
  /// connection dropped part way may already have been answered and paid for,
  /// so anything else counts as the try.
  @visibleForTesting
  static bool neverLeft(Object error) {
    final said = '$error'.toLowerCase();
    return const <String>[
      'failed host lookup',
      'no address associated',
      'network is unreachable',
      'no route to host',
      'connection refused',
      'network is down',
    ].any(said.contains);
  }
}
