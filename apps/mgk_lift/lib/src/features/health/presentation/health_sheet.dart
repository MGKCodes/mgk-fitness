import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../domain/health_access.dart';
import 'health_ask_screen.dart';

/// Apple Health, from Settings: what is read and saved, where it stays, and
/// the way to iOS's question for somebody who has not reached it.
class HealthSheet extends StatefulWidget {
  const HealthSheet({super.key, required this.access, required this.asked});

  final HealthAccess access;

  /// Whether iOS's question has been reached. Whether it was answered yes is
  /// not known here.
  final bool asked;

  static Future<void> show(
    BuildContext context, {
    required HealthAccess access,
    required bool asked,
  }) => showLiftSheet<void>(
    context: context,
    builder: (_) => HealthSheet(access: access, asked: asked),
  );

  @override
  State<HealthSheet> createState() => _HealthSheetState();
}

class _HealthSheetState extends State<HealthSheet> {
  bool _busy = false;

  Future<void> _continue() async {
    setState(() => _busy = true);
    await widget.access.connect();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: SheetPage(
      title: 'Apple Health',
      children: <Widget>[
        Text(
          'With your permission, Lift reads your heart rate and active energy '
          'from Health during a session, and saves each session to Health as '
          'a workout. $kHealthNeeds',
          style: _body,
        ),
        const SizedBox(height: AppSpacing.md),
        Text(kHealthStays, style: _body),
        const SizedBox(height: AppSpacing.md),
        if (widget.asked)
          Text(
            'To change what Lift can read or save, open Settings on your '
            'iPhone, then Privacy & Security, Health, Lift.',
            style: _body,
          )
        else ...<Widget>[
          Text(
            'This is off. Your iPhone will ask what to allow, and it starts '
            'with your next session.',
            style: _body,
          ),
          const SizedBox(height: AppSpacing.lg),
          SlabButton(label: 'Continue', busy: _busy, onPressed: _continue),
        ],
      ],
    ),
  );

  static final TextStyle _body = LiftType.text(
    16,
    color: AppColors.textBody,
    height: 1.4,
  );
}
