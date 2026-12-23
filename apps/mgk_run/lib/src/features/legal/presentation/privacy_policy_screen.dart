import 'package:flutter/material.dart';

import '../../settings/presentation/settings_pieces.dart';
import '../domain/legal_copy.dart';
import 'legal_document_view.dart';

/// The privacy policy, rendered in-app.
///
/// `docs/compliance.md` requires the policy to be "published and linked in-app".
/// It is rendered from bundled copy rather than fetched, so it is readable
/// offline and cannot silently change under the user.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) => SettingsPage(
    title: privacyPolicy.title,
    children: legalDocument(privacyPolicy),
  );
}
