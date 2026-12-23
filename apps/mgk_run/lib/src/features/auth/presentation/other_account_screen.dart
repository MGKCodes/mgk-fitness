import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../home/presentation/tab_photo_ground.dart';
import 'form_pieces.dart';
import 'photo_page.dart';

/// Shown instead of the app when an account signs in on a phone whose training
/// belongs to a different one.
///
/// **`mgk_ui`'s `AnotherAccountScreen` in direction F**, word for word. It is
/// here because Lift draws from the shared one and has not moved to the new
/// look.
///
/// **Two ways out and no third.** Carrying on with the training as it is would
/// be the bug this exists to stop: a backup pushing one person's training into
/// another's account, the coach briefed from somebody else's notes, the log and
/// the photo on show to whoever signed in. So the account that just arrived
/// either erases what is here and starts clean, or signs out and leaves it
/// exactly as it was.
///
/// Nothing restores, backs up or talks to the coach while this is on screen;
/// see `LocalDataGuard` in mgk_auth. It cannot be dismissed, because every way
/// of dismissing it is one of the two answers.
class OtherAccountScreen extends StatefulWidget {
  const OtherAccountScreen({
    super.key,
    required this.email,
    required this.onErase,
    required this.onSignOut,
  });

  /// Who just signed in. Null only for an account with no address, which this
  /// app does not create; the sentence then names nobody rather than guessing.
  final String? email;

  /// Erases this phone's training and continues as the account signed in.
  /// Throws when the training could not be erased.
  final Future<void> Function() onErase;

  final Future<void> Function() onSignOut;

  @override
  State<OtherAccountScreen> createState() => _OtherAccountScreenState();
}

class _OtherAccountScreenState extends State<OtherAccountScreen> {
  bool _erasing = false;
  bool _signingOut = false;
  String? _error;

  bool get _busy => _erasing || _signingOut;

  Future<void> _erase() async {
    setState(() {
      _erasing = true;
      _error = null;
    });
    try {
      await widget.onErase();
    } on Object {
      if (!mounted) return;
      setState(() {
        _erasing = false;
        _error =
            "This phone's training could not be erased. Try again, or sign "
            'out.';
      });
    }
  }

  Future<void> _signOut() async {
    setState(() {
      _signingOut = true;
      _error = null;
    });
    await widget.onSignOut();
    if (mounted) setState(() => _signingOut = false);
  }

  @override
  Widget build(BuildContext context) {
    final String account = widget.email ?? 'this account';
    return PopScope<void>(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.ground,
        // The Coach tab's ground, and its statement: a title, what it means
        // and what can be done, at the foot of the page.
        body: TabPhotoGround(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const PageBar(),
              Expanded(
                child: FadeUnderBar(
                  child: LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      child: PageColumn(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: box.maxHeight),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              AppSpacing.screen,
                              FadeUnderBar.extent,
                              AppSpacing.screen,
                              screenFoot(context),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: _question(account),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _question(String account) => <Widget>[
    Semantics(
      header: true,
      child: Text(
        "This phone has another account's training on it",
        style: statementTitle,
      ),
    ),
    const SizedBox(height: AppSpacing.md),
    Text(
      'The runs, plan and coach conversations on this phone were recorded '
      'under a different account. To continue as $account, erase them from '
      'this phone first.',
      style: AppType.text(16, color: AppColors.textBody, line: 24),
    ),
    const SizedBox(height: AppSpacing.md),
    Text(
      // Both halves, because the person choosing is not the person whose
      // training it is, and one of the two is permanent.
      'Erasing only touches this phone. Anything that account backed up stays '
      'backed up; anything it did not is gone for good. Signing out leaves '
      'this phone as it is.',
      style: AppType.body,
    ),
    if (_error case final String error) ...<Widget>[
      const SizedBox(height: AppSpacing.lg),
      ProblemLine(error),
    ],
    const SizedBox(height: AppSpacing.screen),
    MarkPill.destructive(
      label: "Erase this phone's training and continue as $account",
      busy: _erasing,
      onPressed: _busy ? null : _erase,
    ),
    const SizedBox(height: AppSpacing.xs),
    Center(
      child: QuietButton(
        label: 'Sign out',
        busy: _signingOut,
        onPressed: _busy ? null : _signOut,
      ),
    ),
  ];
}
