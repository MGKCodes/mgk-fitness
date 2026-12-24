import 'package:flutter/foundation.dart';

/// A question asked somewhere else in the app, on its way to a conversation
/// that is already open.
///
/// The coach is a tab that stays built (decision 0013), so the question under
/// a note cannot arrive as something a new screen opens with. It is left here
/// and the conversation takes it when it can send: at once, or once the stored
/// conversation has been read, or once the coach has finished answering.
///
/// **Taken once.** Whatever takes it, it is gone from here, so a conversation
/// built again never sends the last question a second time.
class CoachQuestions extends ChangeNotifier {
  String? _next;

  /// Leaves [question] for the conversation. One waits at a time: a second
  /// asked before the first is taken replaces it.
  void ask(String question) {
    _next = question;
    notifyListeners();
  }

  /// The question waiting, which is then no longer waiting.
  String? take() {
    final next = _next;
    _next = null;
    return next;
  }
}
