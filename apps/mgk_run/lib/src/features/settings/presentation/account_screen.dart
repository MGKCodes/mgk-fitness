import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../auth/data/auth_repository.dart';
import '../../auth/presentation/form_pieces.dart';
import '../../coaching/data/purchase_client.dart';
import '../../coaching/domain/coach_subscription.dart';
import '../../coaching/domain/manage_subscription.dart';
import '../../coaching/presentation/manage_subscription_link.dart';
import '../../legal/domain/account_deleter.dart';
import '../../legal/presentation/delete_account_screen.dart';
import 'avatar.dart';
import 'settings_pieces.dart';

/// The account, as a profile: a face, a name, what it is paying for, and the
/// two ways out of it.
///
/// ## Why the ways out are behind a tap
///
/// They were buttons on the settings index, which put **Sign out** and **Delete
/// account** — the two things on the whole screen a person could regret — in
/// permanent view of somebody who opened Settings to change their units. It
/// also produced a second Delete account button, because one already exists
/// inside Privacy & legal where the law expects to find it.
///
/// ## Why it is called Account rather than Profile
///
/// The app already has a **Profile tab**, and that one is about running —
/// lifetime totals, records, the log. Naming this screen Profile too would give
/// the app two of them meaning different things. It looks like a profile, which
/// is what somebody arriving here expects to see; it is named for what it holds.
class AccountScreen extends StatelessWidget {
  const AccountScreen({
    super.key,
    required this.auth,
    required this.deleter,
    required this.subscription,
    required this.memberSince,
    required this.name,
    required this.photo,
    required this.onSignOut,
    required this.onEditName,
    required this.onPickPhoto,
    required this.onRemovePhoto,
    required this.onCreateAccount,
    this.purchases,
    this.openUrl,
  });

  final AuthRepository auth;
  final AccountDeleter deleter;

  /// Opens the store's management page on an iPhone. Null looks in
  /// `PhoneScope`, which is where the app keeps it.
  final PurchaseClient? purchases;

  /// Opens a store page in the browser. Null is the real browser; tests pass
  /// their own, having none.
  final UrlOpener? openUrl;

  /// Null while the entitlement read is still in flight.
  final CoachSubscription? subscription;

  final DateTime? memberSince;
  final String? name;
  final File? photo;

  /// Runs the confirmation and the sign-out itself. Owned by the settings
  /// screen because signing out has to drop the whole pushed stack.
  final Future<void> Function() onSignOut;

  final Future<void> Function() onEditName;
  final Future<void> Function() onPickPhoto;

  /// Null when there is no photo to remove, which is what hides the row.
  final Future<void> Function()? onRemovePhoto;

  /// Raises sign-up. Reached only when there is no account yet.
  final VoidCallback onCreateAccount;

  @override
  Widget build(BuildContext context) {
    final String? email = auth.currentEmail;

    return SettingsPage(
      title: 'Account',
      children: <Widget>[
        _Person(
          photo: photo,
          name: name,
          onPickPhoto: onPickPhoto,
          onRemovePhoto: onRemovePhoto,
        ),
        const SizedBox(height: AppSpacing.md),
        Aside(
          // Said once, here, where the photo is chosen. It is the only
          // claim on this screen somebody might not assume. Not "not
          // included in backup": nothing excludes it from the phone's own.
          'Your photo stays with you. It is never uploaded to us and never '
          "sent to your coach, though your phone's own backup may include "
          'it.',
        ),

        const SizedBox(height: AppSpacing.xxl),
        SettingsSection(
          title: 'Details',
          rows: <RuledRow>[
            settingsRow(
              'Coach calls you',
              value: name ?? 'Nothing in particular',
              onTap: () => unawaited(onEditName()),
            ),
            if (email != null) settingsRow('Email', value: email),
            if (memberSince case final DateTime since)
              settingsRow('Running since', value: _monthYear(since)),
          ],
        ),

        if (subscription case final CoachSubscription sub) ...<Widget>[
          const SizedBox(height: AppSpacing.xxl),
          _SubscriptionBlock(sub, purchases: purchases, openUrl: openUrl),
        ],

        const SizedBox(height: AppSpacing.xxl),

        // **The ways out need an account to be ways out of.** Signed out,
        // offering to sign out of nothing and delete what was never made
        // is two controls that can only fail, so the invitation takes
        // their place.
        //
        // The screen itself stays reachable signed out, which it briefly
        // was not: the name and the photo are PROFILE, and both exist
        // before an account does. The intro gathers a name with no
        // account, ADR-0019 expects it to be correctable, and gating this
        // screen on a session quietly took away the only place to do it.
        if (email == null) ...<Widget>[
          Padding(
            padding: settingsSide,
            child: PillButton(
              label: 'Create an account',
              onPressed: onCreateAccount,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          const Aside(
            'Backs up your training, and lets you ask for a plan. Your '
            'name and photo are already yours either way.',
          ),
        ] else ...<Widget>[
          Padding(
            padding: settingsSide,
            child: PillButton(
              label: 'Sign out',
              kind: PillButtonKind.quiet,
              onPressed: () => unawaited(onSignOut()),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          const Aside('Your runs stay on this device.'),

          const SizedBox(height: AppSpacing.xxl),
          Padding(
            padding: settingsSide,
            child: MarkPill.destructive(
              label: 'Delete account',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DeleteAccountScreen(
                    auth: auth,
                    deleter: deleter,
                    purchases: purchases,
                    openUrl: openUrl,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          const Aside(
            'Permanently removes your runs, profile, plans and coach '
            'conversations. It cannot be undone.',
          ),
        ],
      ],
    );
  }
}

/// The face and the name, and the photo's two controls.
///
/// This is the one screen where the person is the subject, so the name is set
/// as the title of one.
class _Person extends StatelessWidget {
  const _Person({
    required this.photo,
    required this.name,
    required this.onPickPhoto,
    required this.onRemovePhoto,
  });

  final File? photo;
  final String? name;
  final Future<void> Function() onPickPhoto;
  final Future<void> Function()? onRemovePhoto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: settingsSide,
    child: Row(
      children: <Widget>[
        Avatar(
          photo: photo,
          name: name,
          size: 84,
          onTap: () => unawaited(onPickPhoto()),
        ),
        const SizedBox(width: AppSpacing.xl),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                name ?? 'No name',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppType.title.copyWith(
                  // A name that was never given is absence, not a value.
                  color: name == null
                      ? AppColors.textLabel
                      : AppColors.textPrimary,
                ),
              ),
              Wrap(
                spacing: AppSpacing.sm,
                children: <Widget>[
                  QuietButton(
                    label: photo == null ? 'Add a photo' : 'Change photo',
                    onPressed: () => unawaited(onPickPhoto()),
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                  ),
                  if (onRemovePhoto case final Future<void> Function() remove)
                    QuietButton(
                      label: 'Remove photo',
                      onPressed: () => unawaited(remove()),
                      padding: const EdgeInsets.only(right: AppSpacing.sm),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// What the subscription is, in the detail an index cannot carry.
class _SubscriptionBlock extends StatelessWidget {
  const _SubscriptionBlock(this.subscription, {this.purchases, this.openUrl});

  final CoachSubscription subscription;
  final PurchaseClient? purchases;
  final UrlOpener? openUrl;

  @override
  Widget build(BuildContext context) {
    // The store that bills them. This was `storeName(defaultTargetPlatform)`,
    // which is where the app is running: an App Store subscriber signed in on
    // Android was told to cancel in Google Play, where there is nothing to
    // cancel.
    final billing = billingStoreFor(subscription, defaultTargetPlatform);

    final (String status, bool bad) = switch (subscription.standing) {
      SubscriptionStanding.none => ('Not subscribed', false),
      SubscriptionStanding.active => ('Active', false),
      SubscriptionStanding.billingRetry => ('Payment failed', true),
      SubscriptionStanding.ended => ('Ended', false),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SettingsSection(
          title: 'Coaching',
          rows: <RuledRow>[
            settingsRow('Plan', value: subscription.tier.label),
            settingsRow('Status', value: status, bad: bad),
            // The way out, where the sentence below says there is one. Every
            // state but "never subscribed": a lapsed runner resubscribes or
            // checks the charges stopped on the same page.
            if (hasSubscriptionToManage(subscription))
              settingsRow(
                'Manage subscription',
                leaves: true,
                onTap: () => unawaited(
                  openManageSubscription(
                    context,
                    subscription,
                    purchases: purchases,
                    open: openUrl,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Padding(
          padding: settingsSide,
          child: Text(_explanation(billing), style: AppType.body),
        ),
      ],
    );
  }

  /// The sentence the index has no room for: what this state means, and what
  /// to do about it if anything.
  ///
  /// [billing] rather than its name, because the name is spelt two ways: the
  /// payment-failed sentence opens with it.
  String _explanation(BillingStore billing) => switch (subscription.standing) {
    // Says what the free app *is* rather than what it lacks: recording is the
    // product, not a trial of one (ADR-0030).
    SubscriptionStanding.none =>
      'Recording your runs, your history and your pace are free and always '
          'will be. The coach (a plan, and its reading of your training) is '
          'the subscription.',
    SubscriptionStanding.active =>
      'Renews monthly. Cancel or change it in ${billing.label}; we cannot do '
          'either from here, because ${billing.label} takes the payment.',
    // The one worth explaining properly. The coach is locked and the runner
    // has cancelled nothing, so this has to carry both facts or it reads as
    // the app having lost their subscription.
    SubscriptionStanding.billingRetry =>
      'Your last payment did not go through. ${billing.sentenceLabel} is '
          'retrying it, and the coach stays locked until it succeeds. Updating '
          'your payment method in ${billing.label} is the fix. There is '
          'nothing to do here.',
    SubscriptionStanding.ended =>
      'Your subscription has ended and you are not being charged. Everything '
          'you recorded is still yours.',
  };
}

const List<String> _months = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String _monthYear(DateTime at) => '${_months[at.month - 1]} ${at.year}';
