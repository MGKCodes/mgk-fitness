import 'package:flutter/painting.dart';

/// The suite's greyscale colour tokens.
///
/// Shared across every app so they read as one product (ADR-0009). Originated
/// in Liftio's `constants/Colors.ts`, carried into Runio, and now the single
/// definition both draw from.
abstract final class AppColors {
  /// App background — charcoal, not pure black.
  static const bg = Color(0xFF1A1A1A);

  /// Cards.
  static const surface = Color(0xFF2D2D2D);

  /// Inputs, elevated surfaces, borders.
  static const elevated = Color(0xFF404040);

  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFF9CA3AF);
  static const textTertiary = Color(0xFF6B7280);

  /// Primary control — silver.
  static const primary = Color(0xFFC0C0C0);
  static const onPrimary = Color(0xFF1A1A1A);

  /// Status only — never decorative.
  static const success = Color(0xFF16A34A);
  static const danger = Color(0xFFDC2626);

  // --- Design direction F (Run 2.0.0) ---------------------------------------
  //
  // Added beside the tokens above, which keep their values. Direction F has no
  // cards, sits on darker grounds, and sets small text straight on a
  // photograph, so it needs lighter text greys than the two above.

  /// Supporting text on the open part of a photograph: `45 days to go`.
  static const textSoft = Color(0xFFE3E5E8);

  /// Figures and small print beside a main one, and a table's column heads.
  static const textBody = Color(0xFFD5D8DD);

  /// A sentence under a headline, and the quiet cells of a table.
  static const textQuiet = Color(0xFFC9CDD3);

  /// Row labels, tabs that are not chosen, the hint in a field. The darkest
  /// grey direction F sets text in: 8 to 1 or better on its three grounds.
  static const textLabel = Color(0xFFA9AFB9);

  /// The hairline of every ruled table.
  static const hairline = Color.fromRGBO(255, 255, 255, 0.2);

  /// The fill of the one row a table lifts out.
  static const rowHighlight = Color.fromRGBO(255, 255, 255, 0.14);

  /// The edge of a choice that is not the chosen one.
  static const choiceEdge = Color(0xFF5A5F68);

  /// The coach bar: a dark veil with a faint edge, so it holds over a
  /// photograph and on a flat ground.
  static const veil = Color.fromRGBO(0, 0, 0, 0.34);
  static const veilEdge = Color.fromRGBO(255, 255, 255, 0.22);

  /// The field you write to the coach in. A little darker than [veil], since
  /// it holds text somebody is typing.
  static const fieldVeil = Color.fromRGBO(0, 0, 0, 0.4);

  /// The grounds direction F stands on, all darker than [bg]: under a full
  /// photograph, under everything else, and on the screen used mid-run.
  static const groundPhoto = Color(0xFF0A0A0A);
  static const ground = Color(0xFF0E0E0E);
  static const groundLive = Color(0xFF121212);
}

/// How far a whole control is faded, as opposed to a colour with some alpha.
abstract final class AppOpacity {
  /// A control that is there and cannot be used yet.
  static const double disabled = 0.45;
}
