import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/screen_words.dart';

import '../plates/longest_words.dart';

/// The plates of the longest answers are only worth reading if those are the
/// longest there can be.
void main() {
  test('each is as long as it may be', () {
    expect(longestHeadline, hasLength(ScreenRoom.headline));
    expect(longestDetail, hasLength(ScreenRoom.detail));
    expect(longestLine, hasLength(ScreenRoom.line));
    expect(longestCheckIn, hasLength(ScreenRoom.checkIn));
  });
}
