import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'form_pieces.dart';

/// The email path's steps (ADR-0047): the address first, then the one step it
/// leads to.
///
/// **`mgk_ui`'s `EmailSignInSteps` in direction F**, and nothing else: the
/// same steps, words, fields and callbacks, and the same keys on the fields.
/// It is here because Lift draws from the shared one and has not moved to the
/// new look. When it does, the shared one takes this drawing and this goes.
///
/// **Draws; does not decide.** The step, the address, what is said and whether
/// anything is running all come in from `EmailSignInFlow` (in `mgk_auth`), and
/// every press goes back out through a callback. What this holds is only what
/// is being typed, which survives a failure: a wrong password leaves the
/// address where it was, and no connection leaves both.
///
/// **The address stays on every later step, with Change** (the ADR's edge
/// cases): a typo is fixed where it is seen, not by starting again.
class EmailSteps extends StatefulWidget {
  const EmailSteps({
    super.key,
    required this.stage,
    required this.email,
    required this.provider,
    required this.busy,
    required this.providerBusy,
    required this.error,
    required this.notice,
    required this.resendAt,
    required this.clock,
    required this.suggest,
    required this.requirements,
    required this.onAddress,
    required this.onPassword,
    required this.onForgotPassword,
    required this.onProvider,
    required this.onSetPassword,
    required this.onCreate,
    required this.onCode,
    required this.onResend,
    required this.onChangeAddress,
    required this.onOtherWays,
  });

  final EmailStage stage;

  /// The address the later steps are about. On [EmailStage.address] it is what
  /// the field starts with, so Change comes back to it filled in.
  final String email;

  /// Which provider [EmailStage.provider] names and offers.
  final SignInProvider provider;

  /// A request is running: every control waits, and the one that started it
  /// shows so.
  final bool busy;

  /// The provider's sheet is up, on [EmailStage.provider].
  final bool providerBusy;

  /// What went wrong, or null.
  final String? error;

  /// The next thing to do, or null.
  final String? notice;

  /// When another code may be asked for. Until then *Send a new code* waits,
  /// counting down.
  final DateTime? resendAt;

  /// Now, for the countdown. A board draws a fixed moment with it.
  final DateTime Function() clock;

  /// The address a typo was probably meant to be, for "Did you mean …?", or
  /// null. Offered under the field; never applied without a tap.
  final String? Function(String typed) suggest;

  /// The password rule, part by part, for what is typed on
  /// [EmailStage.create].
  final List<PasswordRequirement> Function(String password) requirements;

  final ValueChanged<String> onAddress;
  final ValueChanged<String> onPassword;
  final VoidCallback onForgotPassword;
  final VoidCallback onProvider;
  final VoidCallback onSetPassword;
  final ValueChanged<String> onCreate;
  final ValueChanged<String> onCode;
  final VoidCallback onResend;
  final VoidCallback onChangeAddress;

  /// Back to Apple, Google and email, from [EmailStage.address].
  final VoidCallback onOtherWays;

  @override
  State<EmailSteps> createState() => _EmailStepsState();
}

class _EmailStepsState extends State<EmailSteps> {
  late final TextEditingController _email = TextEditingController(
    text: widget.email,
  )..addListener(_typed);
  final TextEditingController _password = TextEditingController();
  final TextEditingController _code = TextEditingController();
  bool _obscure = true;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _password.addListener(_typed);
    _startTicking();
  }

  @override
  void didUpdateWidget(EmailSteps old) {
    super.didUpdateWidget(old);
    if (old.stage != widget.stage) {
      // A new step starts empty, except the address, which is the point of
      // the later steps and the thing Change comes back to.
      _password.clear();
      _code.clear();
      _obscure = true;
      if (widget.stage == EmailStage.address && widget.email.isNotEmpty) {
        _email.text = widget.email;
      }
    }
    if (old.resendAt != widget.resendAt) _startTicking();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  /// Rebuilds as the address and the password are typed, for the suggestion
  /// and the checklist.
  void _typed() => setState(() {});

  /// Ticks once a second while the resend countdown runs, and stops.
  void _startTicking() {
    _tick?.cancel();
    if (_resendIn() == Duration.zero) return;
    _tick = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() {});
      if (_resendIn() == Duration.zero) timer.cancel();
    });
  }

  Duration _resendIn() {
    final DateTime? at = widget.resendAt;
    if (at == null) return Duration.zero;
    final Duration left = at.difference(widget.clock());
    return left.isNegative ? Duration.zero : left;
  }

  @override
  Widget build(BuildContext context) => Column(
    key: ValueKey<EmailStage>(widget.stage),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: switch (widget.stage) {
      EmailStage.address => _address(),
      EmailStage.password => _passwordStep(),
      EmailStage.provider => _provider(),
      EmailStage.create => _create(),
      EmailStage.code => _codeStep(),
    },
  );

  static const SizedBox _beforeButton = SizedBox(height: AppSpacing.lg);

  List<Widget> _address() {
    final String? suggestion = widget.suggest(_email.text);
    return <Widget>[
      PillField(
        fieldKey: EmailSignInSteps.emailFieldKey,
        controller: _email,
        label: 'Email',
        enabled: !widget.busy,
        keyboardType: TextInputType.emailAddress,
        autofill: AutofillHints.email,
        onSubmitted: _submitAddress,
      ),
      if (suggestion != null)
        Align(
          alignment: Alignment.centerLeft,
          child: QuietButton(
            label: 'Did you mean $suggestion?',
            // Starts on the margin, under the field it corrects.
            padding: const EdgeInsets.only(right: AppSpacing.md),
            onPressed: widget.busy
                ? null
                : () => _email.value = TextEditingValue(
                    text: suggestion,
                    selection: TextSelection.collapsed(
                      offset: suggestion.length,
                    ),
                  ),
          ),
        ),
      _beforeButton,
      PillButton(
        label: 'Continue',
        busy: widget.busy,
        onPressed: _submitAddress,
      ),
      ..._messages(),
      const SizedBox(height: AppSpacing.xs),
      _quiet(
        'Other ways to sign in',
        onPressed: widget.busy ? null : widget.onOtherWays,
      ),
    ];
  }

  void _submitAddress() {
    if (widget.busy) return;
    widget.onAddress(_email.text);
  }

  List<Widget> _passwordStep() => <Widget>[
    _AddressRow(
      email: widget.email,
      onChange: widget.busy ? null : widget.onChangeAddress,
    ),
    const SizedBox(height: AppSpacing.md),
    _passwordField(newPassword: false, onSubmitted: _submitPassword),
    _beforeButton,
    PillButton(label: 'Sign in', busy: widget.busy, onPressed: _submitPassword),
    ..._messages(),
    const SizedBox(height: AppSpacing.xs),
    _quiet(
      'Forgot your password?',
      onPressed: widget.busy ? null : widget.onForgotPassword,
    ),
  ];

  void _submitPassword() {
    if (widget.busy) return;
    widget.onPassword(_password.text);
  }

  List<Widget> _provider() {
    final String name = widget.provider == SignInProvider.apple
        ? 'Apple'
        : 'Google';
    return <Widget>[
      _AddressRow(
        email: widget.email,
        onChange: widget.busy || widget.providerBusy
            ? null
            : widget.onChangeAddress,
      ),
      _beforeButton,
      Text(
        'This address signs in with $name.',
        style: AppType.text(17, weight: FontWeight.w500, line: 24),
      ),
      _beforeButton,
      MarkPill.provider(
        widget.provider,
        busy: widget.providerBusy,
        onPressed: widget.busy ? null : widget.onProvider,
      ),
      ..._messages(),
      const SizedBox(height: AppSpacing.xs),
      _quiet(
        'Set a password instead',
        busy: widget.busy,
        onPressed: widget.providerBusy ? null : widget.onSetPassword,
      ),
    ];
  }

  List<Widget> _create() => <Widget>[
    _AddressRow(
      email: widget.email,
      onChange: widget.busy ? null : widget.onChangeAddress,
    ),
    const SizedBox(height: AppSpacing.md),
    _passwordField(newPassword: true, onSubmitted: _submitCreate),
    const SizedBox(height: AppSpacing.md),
    _Requirements(widget.requirements(_password.text)),
    _beforeButton,
    PillButton(
      label: 'Create account',
      busy: widget.busy,
      onPressed: _submitCreate,
    ),
    const SizedBox(height: AppSpacing.md),
    Text(
      'We will email a 6-digit code to check the address is yours.',
      textAlign: TextAlign.center,
      style: smallPrint,
    ),
    ..._messages(),
  ];

  void _submitCreate() {
    if (widget.busy) return;
    widget.onCreate(_password.text);
  }

  List<Widget> _codeStep() {
    final Duration left = _resendIn();
    final int seconds =
        left.inSeconds + (left.inMilliseconds % 1000 > 0 ? 1 : 0);
    final String wait =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return <Widget>[
      Text(
        'Enter the 6-digit code we sent to',
        style: AppType.text(16, weight: FontWeight.w500, line: 22),
      ),
      const SizedBox(height: AppSpacing.md),
      _AddressRow(
        email: widget.email,
        onChange: widget.busy ? null : widget.onChangeAddress,
      ),
      const SizedBox(height: AppSpacing.md),
      PillField(
        fieldKey: EmailSignInSteps.codeFieldKey,
        controller: _code,
        semanticsLabel: '6-digit code',
        enabled: !widget.busy,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        maxLength: 6,
        // Mail offers the code above the keyboard on iOS.
        autofill: AutofillHints.oneTimeCode,
        formatters: <TextInputFormatter>[
          FilteringTextInputFormatter.digitsOnly,
        ],
        style: AppType.text(
          26,
          weight: FontWeight.w300,
          tracking: 8,
          line: 30,
          tabular: true,
          color: widget.busy ? AppColors.textLabel : AppColors.textPrimary,
        ),
        onChanged: (value) {
          // The sixth digit is the press: a code pasted or filled from Mail
          // goes without a second tap.
          if (value.length == 6) _submitCode();
        },
        onSubmitted: _submitCode,
      ),
      _beforeButton,
      PillButton(label: 'Confirm', busy: widget.busy, onPressed: _submitCode),
      ..._messages(),
      const SizedBox(height: AppSpacing.xs),
      _quiet(
        left == Duration.zero ? 'Send a new code' : 'Send a new code in $wait',
        onPressed: widget.busy || left != Duration.zero
            ? null
            : widget.onResend,
      ),
    ];
  }

  void _submitCode() {
    if (widget.busy) return;
    widget.onCode(_code.text);
  }

  Widget _passwordField({
    required bool newPassword,
    required VoidCallback onSubmitted,
  }) => PillField(
    fieldKey: EmailSignInSteps.passwordFieldKey,
    controller: _password,
    label: newPassword ? 'Choose a password' : 'Password',
    enabled: !widget.busy,
    obscure: _obscure,
    // A new password lets the phone suggest a strong one; an existing one lets
    // it fill the saved one.
    autofill: newPassword ? AutofillHints.newPassword : AutofillHints.password,
    trailing: AppIconButton(
      onPressed: () => setState(() => _obscure = !_obscure),
      icon: _obscure
          ? Icons.visibility_outlined
          : Icons.visibility_off_outlined,
      color: AppColors.textSoft,
      tooltip: _obscure ? 'Show password' : 'Hide password',
    ),
    onSubmitted: onSubmitted,
  );

  Widget _quiet(
    String label, {
    required VoidCallback? onPressed,
    bool busy = false,
  }) => Center(
    child: QuietButton(label: label, busy: busy, onPressed: onPressed),
  );

  List<Widget> _messages() => <Widget>[
    if (widget.error case final String error) ...<Widget>[
      const SizedBox(height: AppSpacing.md),
      ProblemLine(error),
    ],
    if (widget.notice case final String notice) ...<Widget>[
      const SizedBox(height: AppSpacing.md),
      NoticeLine(notice),
    ],
  ];
}

/// The address a later step is about, with Change beside it: one ruled row.
class _AddressRow extends StatelessWidget {
  const _AddressRow({required this.email, required this.onChange});

  final String email;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) => RuledTable(
    rows: <RuledRow>[
      RuledRow(
        cells: <RuledCell>[
          RuledCell.drawing(
            Text(
              email,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppType.text(16, color: AppColors.textBody, line: 22),
            ),
          ),
          RuledCell.fit(
            QuietButton(
              label: 'Change',
              onPressed: onChange,
              // Ends on the margin, where the rule under it ends.
              padding: const EdgeInsets.only(left: AppSpacing.md),
            ),
          ),
        ],
      ),
    ],
  );
}

/// The password rule as a checklist, each part ticked as it is met.
///
/// Greyscale on purpose: a part met is drawn in full, a part not met a step
/// back, and nothing turns green or red while somebody is still typing.
class _Requirements extends StatelessWidget {
  const _Requirements(this.requirements);

  final List<PasswordRequirement> requirements;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.lg,
    runSpacing: AppSpacing.xs,
    children: <Widget>[
      for (final PasswordRequirement r in requirements)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              r.met ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 16,
              color: r.met ? AppColors.textPrimary : AppColors.textLabel,
            ),
            const SizedBox(width: 6),
            Text(
              r.label,
              style: AppType.text(
                14,
                line: 20,
                color: r.met ? AppColors.textPrimary : AppColors.textLabel,
              ),
            ),
          ],
        ),
    ],
  );
}
