import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';

/// Gives the account a name, changes it, or takes it away, from the account
/// screen's *Name* row. True once [save] has gone through; null when the
/// sheet was dismissed.
///
/// **The one place a name is given without being asked for.** Sign-in asks
/// once, after a new account, and never after Sign in with Apple (Run's
/// ADR-0047, amended 19 October 2026); an Apple account, or anybody who
/// skipped, gives it here. Nothing on the way here prompts for it: the row
/// says *Not set* and waits.
///
/// Not `mgk_ui`'s `AccountNameStep`, which is the question after a new
/// account: its *Skip* and a blank field both mean "nothing to write", so it
/// cannot clear a name. Here a blank field and *Save* clears it, and the sheet
/// is dismissed to change nothing.
///
/// Lifted over the keyboard, which is up the whole time it is open.
Future<bool?> showAccountNameSheet(
  BuildContext context, {
  required String? current,
  required Future<void> Function(String? name) save,
}) => showLiftSheet<bool>(
  context: context,
  builder: (_) => AccountNameSheet(current: current, save: save),
);

/// What [showAccountNameSheet] holds. Public so a board can draw it open.
class AccountNameSheet extends StatefulWidget {
  const AccountNameSheet({
    super.key,
    required this.current,
    required this.save,
  });

  /// The name the account has now, which the field starts with.
  final String? current;

  /// Writes the name: trimmed, or null to clear it. Throws when it did not
  /// reach the server, which the sheet says, keeping what was typed.
  final Future<void> Function(String? name) save;

  /// What a test finds the field by.
  static const Key fieldKey = ValueKey<String>('account-name-sheet');

  @override
  State<AccountNameSheet> createState() => _AccountNameSheetState();
}

class _AccountNameSheetState extends State<AccountNameSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.current ?? '',
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final typed = _name.text.trim();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save(typed.isEmpty ? null : typed);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on Object {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Your name did not save. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetPage(
      title: 'Your name',
      children: <Widget>[
        // The same promise the step after a new account makes: one name, on
        // the account, so Run shows it too.
        Text(
          'Your first name, the same in both apps. Leave it blank to '
          'remove it.',
          style: LiftType.text(16, color: AppColors.textBody, height: 1.4),
        ),
        const SizedBox(height: AppSpacing.lg),
        const ExcludeSemantics(child: CapLabel('First name')),
        const SizedBox(height: AppSpacing.sm),
        Semantics(
          label: 'First name',
          child: TextField(
            key: AccountNameSheet.fieldKey,
            controller: _name,
            enabled: !_saving,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            autofillHints: const <String>[AutofillHints.givenName],
            cursorColor: AppColors.textPrimary,
            style: liftFieldText(weight: LiftType.semi),
            decoration: liftField(),
            onSubmitted: (_) => _save(),
          ),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Text(
            _error!,
            style: LiftType.text(15, color: AppColors.danger, height: 1.4),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        SlabButton(label: 'Save', busy: _saving, onPressed: _save),
      ],
    );
  }
}
