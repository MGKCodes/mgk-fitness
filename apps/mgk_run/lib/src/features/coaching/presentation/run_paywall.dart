import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../auth/presentation/form_pieces.dart';
import '../../auth/presentation/photo_page.dart';
import '../../home/presentation/tab_photo_ground.dart';

/// The paywall, as the Coach tab's door leads to it: the same ground, the same
/// title, and ruled rows where there were cards.
///
/// **`mgk_ui`'s `CoachPaywall` in direction F**, with its words and its states.
/// It is here because Lift sells through the shared one and has not moved to
/// the new look.
///
/// The app's own icon and name stand where the decision is made (the two apps
/// look alike on purpose, so the paywall says which one is charging). Then what
/// is added, short enough to scan with the sentence behind each a tap away, the
/// two tiers with the price as the largest figure in each, one button that buys
/// whichever is chosen, and the store's terms under it.
///
/// **It decides nothing about money.** `PurchaseScreen` runs the purchase, the
/// restore and the sign-in, and tells this what to show.
///
/// Fits a 393 point phone without scrolling. It scrolls when it must: large
/// text, or a small phone. The way out stays put when it does.
class RunPaywall extends StatefulWidget {
  const RunPaywall({
    super.key,
    required this.appName,
    required this.headline,
    required this.benefits,
    required this.tiers,
    required this.loading,
    required this.busyTierId,
    required this.restoring,
    required this.note,
    required this.noteAction,
    required this.platform,
    required this.nothingToSell,
    required this.onSubscribe,
    required this.onRestore,
    required this.onClose,
    required this.onTerms,
    required this.onPrivacy,
  });

  /// `MGKFitness: Run`.
  final String appName;

  final String headline;
  final List<PaywallBenefit> benefits;

  /// The tiers on sale, cheapest first. The first is chosen to begin with.
  /// Empty when the store has nothing to offer.
  final List<PaywallTier> tiers;

  /// Still asking the store what it sells.
  final bool loading;

  /// The tier being bought, by [PaywallTier.id].
  final String? busyTierId;

  final bool restoring;

  /// Something that needs saying: a payment pending, no connection, nothing to
  /// restore.
  final String? note;

  /// What to do about [note], when there is one thing: signing in.
  final Widget? noteAction;

  /// Which store's words to use.
  final TargetPlatform platform;

  /// Said when there is nothing to buy.
  final String nothingToSell;

  /// Buys the tier chosen. Null while something is in flight.
  final ValueChanged<PaywallTier>? onSubscribe;

  /// Restores an earlier purchase. Null while something is in flight.
  final VoidCallback? onRestore;

  /// Leaves. Null while something is in flight.
  final VoidCallback? onClose;

  final VoidCallback onTerms;
  final VoidCallback onPrivacy;

  @override
  State<RunPaywall> createState() => _RunPaywallState();
}

class _RunPaywallState extends State<RunPaywall> {
  String? _chosen;

  PaywallTier? get _tier {
    final List<PaywallTier> tiers = widget.tiers;
    if (tiers.isEmpty) return null;
    for (final PaywallTier tier in tiers) {
      if (tier.id == _chosen) return tier;
    }
    return tiers.first;
  }

  bool get _busy => widget.busyTierId != null || widget.restoring;

  Future<void> _explain(PaywallBenefit benefit) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _BenefitSheet(benefit: benefit),
  );

  /// The room the tiers take, held while the store is asked, so that nothing
  /// under them moves when it answers.
  static const double _tiersHeight = 2 * _tierHeight + 1;
  static const double _tierHeight = 68;

  static const EdgeInsets _side = EdgeInsets.symmetric(
    horizontal: AppSpacing.screen,
  );

  @override
  Widget build(BuildContext context) {
    final PaywallTier? tier = _tier;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: AppColors.ground,
        body: TabPhotoGround(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PageBar(
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: AppIconButton(
                      icon: Icons.close,
                      tooltip: 'Close',
                      color: AppColors.textPrimary,
                      onPressed: _busy ? null : widget.onClose,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: FadeUnderBar(
                  child: LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: box.maxHeight),
                        child: Padding(
                          padding: EdgeInsets.only(
                            top: FadeUnderBar.extent,
                            // The links end in their own touch targets.
                            bottom: screenFoot(context, least: AppSpacing.sm),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              ..._offer(),
                              const SizedBox(height: AppSpacing.lg),
                              ..._sale(tier),
                            ],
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

  /// Whose this is, and what it adds.
  List<Widget> _offer() => <Widget>[
    Padding(
      padding: _side,
      child: Row(
        children: <Widget>[
          Container(
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.veilEdge),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/brand/app_icon.png',
                width: 34,
                height: 34,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox.square(dimension: 34),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              widget.appName,
              style: AppType.text(17, weight: FontWeight.w600, line: 22),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          // The coach's own mark, as its tab is headed with, so what is for
          // sale is plainly the thing that tab opens.
          const CoachBadge(size: 30),
        ],
      ),
    ),
    const SizedBox(height: AppSpacing.md),
    Padding(
      padding: _side,
      child: Semantics(
        header: true,
        child: Text(widget.headline, style: statementTitle),
      ),
    ),
    const SizedBox(height: AppSpacing.md),
    RuledTable(
      inset: AppSpacing.screen,
      rows: <RuledRow>[
        for (final PaywallBenefit benefit in widget.benefits)
          RuledRow(
            onTap: () => _explain(benefit),
            semanticsLabel: '${benefit.title}. More about this',
            cells: <RuledCell>[
              RuledCell.fit(
                Icon(benefit.icon, size: 20, color: AppColors.textBody),
              ),
              const RuledCell.fit(SizedBox(width: AppSpacing.md)),
              RuledCell(
                Padding(
                  // Room above and below when large text takes two lines.
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Text(
                    benefit.title,
                    style: AppType.text(16, weight: FontWeight.w500, line: 22),
                  ),
                ),
              ),
              const RuledCell.fit(
                Icon(Icons.info_outline, size: 20, color: AppColors.textLabel),
              ),
            ],
          ),
      ],
    ),
  ];

  /// The tiers, the button and the store's terms.
  List<Widget> _sale(PaywallTier? tier) => <Widget>[
    if (widget.loading && widget.tiers.isEmpty)
      const SizedBox(
        height: _tiersHeight,
        child: Center(
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.textPrimary,
          ),
        ),
      )
    else if (tier == null)
      Padding(
        padding: _side,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('Not available to buy yet', style: AppType.finding),
            const SizedBox(height: AppSpacing.xs),
            Text(widget.nothingToSell, style: AppType.body),
          ],
        ),
      )
    else
      RuledTable(
        inset: AppSpacing.screen,
        rows: <RuledRow>[
          for (final PaywallTier option in widget.tiers)
            _tierRow(
              option,
              chosen: identical(option, tier),
              prices: _prices(),
            ),
        ],
      ),
    if (widget.note case final String note) ...<Widget>[
      const SizedBox(height: AppSpacing.md),
      Padding(
        padding: _side,
        child: Semantics(
          liveRegion: true,
          child: Text(note, style: AppType.text(15, line: 22)),
        ),
      ),
      if (widget.noteAction case final Widget action)
        Padding(
          padding: _side,
          child: Align(alignment: Alignment.centerLeft, child: action),
        ),
    ],
    const SizedBox(height: AppSpacing.lg),
    Padding(
      padding: _side,
      child: PillButton(
        // The price again, on the thing that charges it.
        label: tier == null
            ? 'Subscribe'
            : 'Subscribe · ${tier.price}/${tier.period}',
        busy: tier != null && widget.busyTierId == tier.id,
        onPressed: tier == null || _busy || widget.onSubscribe == null
            ? null
            : () => widget.onSubscribe!(tier),
      ),
    ),
    const SizedBox(height: AppSpacing.md),
    Padding(
      padding: _side,
      child: Text(
        'Tracking stays free. ${renewalShort(widget.platform)}',
        textAlign: TextAlign.center,
        style: smallPrint,
      ),
    ),
    const SizedBox(height: AppSpacing.xs),
    // Wrap, not Row: these are the links Guideline 3.1.2 requires present and
    // working, so a layout that clips one at a large text size is a rejection.
    Wrap(
      alignment: WrapAlignment.center,
      spacing: AppSpacing.sm,
      children: <Widget>[
        QuietButton(
          label: 'Restore',
          busy: widget.restoring,
          onPressed: _busy ? null : widget.onRestore,
        ),
        QuietButton(label: 'Terms', onPressed: widget.onTerms),
        QuietButton(label: 'Privacy', onPressed: widget.onPrivacy),
      ],
    ),
  ];

  static TextStyle _priceStyle(double size) => AppType.text(
    size,
    weight: FontWeight.w300,
    tracking: -0.03 * size,
    line: 30,
    tabular: true,
  );

  /// How large the prices are set, and the room they get.
  ///
  /// The store writes the price, and *Rp 19.000,00* is twice as long as
  /// *£0.99*. Shrunk into the same room it would take *a month* down with it,
  /// so a shop with a long price sets both of its prices smaller instead.
  (TextStyle, double) _prices() {
    double widest(TextStyle style) {
      double most = 0;
      for (final PaywallTier tier in widget.tiers) {
        final TextPainter painter = TextPainter(
          text: TextSpan(text: tier.price, style: style),
          textDirection: TextDirection.ltr,
        )..layout();
        most = math.max(most, painter.width);
        painter.dispose();
      }
      return most.ceilToDouble();
    }

    final TextStyle large = _priceStyle(28);
    if (widest(large) case final double room when room <= 100) {
      return (large, math.max(82, room));
    }
    final TextStyle small = _priceStyle(20);
    return (small, math.min(132, widest(small)));
  }

  /// One tier: its name, the line that sets it apart, and its price as the
  /// largest figure in it. The chosen one is the row the table lifts out.
  RuledRow _tierRow(
    PaywallTier tier, {
    required bool chosen,
    required (TextStyle, double) prices,
  }) => RuledRow(
    height: _tierHeight,
    highlighted: chosen,
    onTap: _busy ? null : () => setState(() => _chosen = tier.id),
    semanticsLabel:
        '${tier.name}, ${tier.price} a ${tier.period}'
        '${tier.recommended ? ', recommended' : ''}. ${tier.line}',
    cells: <RuledCell>[
      RuledCell.fit(
        Icon(
          chosen ? Icons.check_circle : Icons.circle_outlined,
          size: 22,
          color: chosen ? AppColors.textPrimary : AppColors.textLabel,
        ),
      ),
      const RuledCell.fit(SizedBox(width: AppSpacing.md)),
      RuledCell.drawing(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(
                    tier.name,
                    style: AppType.text(17, weight: FontWeight.w600, line: 22),
                  ),
                  if (tier.recommended) const _Recommended(),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                tier.line,
                style: AppType.text(14, color: AppColors.textBody, line: 19),
              ),
            ],
          ),
        ),
      ),
      const RuledCell.fit(SizedBox(width: AppSpacing.md)),
      // The billed amount, and the largest price on the screen (Apple: "the
      // most prominent pricing element").
      RuledCell.end(
        prices.$2,
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Text(tier.price, style: prices.$1),
            Text(
              '/${tier.period}',
              style: AppType.text(13, color: AppColors.textBody, line: 17),
            ),
          ],
        ),
      ),
    ],
  );
}

/// The studio's own advice, not a claim about what other people buy.
class _Recommended extends StatelessWidget {
  const _Recommended();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.textLabel),
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: Text(
        'Recommended',
        style: AppType.text(13, weight: FontWeight.w500, line: 20),
      ),
    ),
  );
}

/// The sentence behind a benefit.
class _BenefitSheet extends StatelessWidget {
  const _BenefitSheet({required this.benefit});

  final PaywallBenefit benefit;

  @override
  Widget build(BuildContext context) => StatementSheet(
    title: benefit.title,
    detail: benefit.detail,
    actions: <Widget>[
      PillButton(
        label: 'Close',
        kind: PillButtonKind.quietOnPhoto,
        onPressed: () => Navigator.of(context).maybePop(),
      ),
    ],
  );
}

/// The door's statement as a sheet: a title, what it means, and what can be
/// done about it. As tall as what is in it, and it scrolls past a screen.
class StatementSheet extends StatelessWidget {
  const StatementSheet({
    super.key,
    required this.title,
    required this.detail,
    this.aside,
    required this.actions,
  });

  final String title;
  final String detail;

  /// A quieter line under [detail].
  final String? aside;

  /// Top to bottom, the one to press first.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    // **A surface of its own.** `showModalBottomSheet` is given a transparent
    // background so the sheet can draw its own corners, which means a child
    // that draws nothing gets no panel at all: the gate shipped that way, its
    // copy straight over Home.
    decoration: const BoxDecoration(
      color: AppColors.surface,
      // The session's sheet has the same corner.
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.md),
            child: SheetHandle(bottomSpacing: AppSpacing.lg),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.screen,
                0,
                AppSpacing.screen,
                screenFoot(context),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text(title, style: statementTitle),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    detail,
                    style: AppType.text(
                      16,
                      color: AppColors.textBody,
                      line: 24,
                    ),
                  ),
                  if (aside case final String aside) ...<Widget>[
                    const SizedBox(height: AppSpacing.md),
                    Text(aside, style: AppType.body),
                  ],
                  const SizedBox(height: AppSpacing.xl),
                  for (int i = 0; i < actions.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(height: 10),
                    actions[i],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
