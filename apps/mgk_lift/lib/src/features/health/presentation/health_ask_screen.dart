import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../domain/health_access.dart';

/// Said here and on the Settings sheet, so the two cannot come to differ. Both
/// have to match what the code does and the two purpose strings in
/// `Info.plist`.
const String kHealthNeeds =
    'Heart rate needs something you wear that measures it, such as '
    'AirPods Pro 3.';
const String kHealthStays =
    'These figures stay on this phone. They are not backed up, and your '
    'coach never sees them.';

/// Asked once, on the way into the first session: what Lift reads from Health,
/// what it saves there, and where the figures go. iOS asks its own question
/// over this one.
///
/// **One button, and no other way off it.** Saying no is done on iOS's own
/// sheet, where every line can be left off. App Review has turned an app down
/// for a way out on a page shown before a permission question (guideline
/// 5.1.1), so there is none here: no second button and no back gesture.
class HealthAskScreen extends StatefulWidget {
  const HealthAskScreen({super.key, required this.access});

  final HealthAccess access;

  /// Puts the question up, and answers once it is gone.
  static Future<void> show(BuildContext context, HealthAccess access) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => HealthAskScreen(access: access),
        ),
      );

  @override
  State<HealthAskScreen> createState() => _HealthAskScreenState();
}

class _HealthAskScreenState extends State<HealthAskScreen> {
  bool _busy = false;

  Future<void> _continue() async {
    if (_busy) return;
    setState(() => _busy = true);
    await widget.access.connect();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final margin = MediaQuery.sizeOf(context).width < 360
        ? AppSpacing.lg
        : AppSpacing.screen;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.ground,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(margin, 32, margin, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const _Heading('Heart rate and calories'),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Lift can show your heart rate while you train, and '
                        'the calories each session burned. $kHealthNeeds',
                        style: _body,
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      const LiftRows(
                        label: 'With Apple Health',
                        rows: <Widget>[
                          LiftRow(
                            name: 'Heart rate',
                            under: 'Read during a session.',
                          ),
                          LiftRow(
                            name: 'Active energy',
                            under: 'Read during a session.',
                          ),
                          LiftRow(
                            name: 'Workouts',
                            under:
                                'Each session is saved to Health as a '
                                'workout. Lift does not import your other '
                                'workouts.',
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(kHealthStays, style: _body),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(margin, 8, margin, 16),
                child: SlabButton(
                  label: 'Continue',
                  busy: _busy,
                  onPressed: _continue,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static final TextStyle _body = LiftType.text(
    16,
    color: AppColors.textBody,
    height: 1.4,
  );
}

/// The page's name in the black cut, in capitals, as the days are headed.
class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    // Already the size of a heading: at twice that, a word of it would not
    // fit a small phone.
    child: MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Text(
        text.toUpperCase(),
        semanticsLabel: text,
        style: LiftType.hero(MediaQuery.sizeOf(context).width < 360 ? 36 : 44),
      ),
    ),
  );
}
