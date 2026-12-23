import 'package:flutter/foundation.dart';

import '../../coaching/domain/screen_words.dart';

/// What the coach wrote about a run, while its screen is open.
///
/// Not the screen's own state, because the answer comes while it is being read
/// and because correcting the run, or marking it as a race, takes away what was
/// said about the run it was before.
class RunReview extends ChangeNotifier {
  RunReview(this._about, [this._words]);

  String _about;
  ScreenWords? _words;

  /// Null while there is nothing to show but the app's own words.
  ScreenWords? get words => _words;

  /// The run is this one now. Words about any other go.
  void isNowAbout(String about) {
    if (about == _about) return;
    _about = about;
    if (_words == null) return;
    _words = null;
    notifyListeners();
  }

  /// The yes they were written under was taken back.
  void clear() {
    if (_words == null) return;
    _words = null;
    notifyListeners();
  }

  /// Shows [words], if they are still about this run.
  void show(String about, ScreenWords? words) {
    if (words == null || about != _about || words == _words) return;
    _words = words;
    notifyListeners();
  }
}
