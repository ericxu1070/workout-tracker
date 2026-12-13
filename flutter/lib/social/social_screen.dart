import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../account/account_ui.dart';
import '../account/social.dart';
import '../account/social_model.dart';
import '../stretch_ui/parts.dart' show PageFrame;
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'social_text.dart';

/// The questions Social asks in a sheet.
sealed class SocialAsk {
  const SocialAsk();
}

final class AddFriend extends SocialAsk {
  const AddFriend();
}

final class Rename extends SocialAsk {
  const Rename(this.name);

  final String name;
}

final class AcceptRequest extends SocialAsk {
  const AcceptRequest(this.person);

  final Person person;
}

final class RemoveFriend extends SocialAsk {
  const RemoveFriend(this.person);

  final Person person;
}

final class DeclineRequest extends SocialAsk {
  const DeclineRequest(this.person);

  final Person person;
}

const friendsPage = 50;

/// The Social tab, as `SocialScreen` in `ui/Social.kt`: signed out, one line
/// and Sign in; then a name to choose; then requests, friends, requests
/// sent, and the user's code and name. It reads only while [shown].
class SocialScreen extends StatefulWidget {
  const SocialScreen({
    super.key,
    required this.account,
    required this.ui,
    required this.shown,
    required this.onShow,
    required this.onSignIn,
    required this.onSetName,
    required this.onAsk,
    required this.onCancel,
    required this.onOpen,
    required this.onShare,
  });

  final AccountUi account;
  final SocialUi ui;
  final bool shown;
  final VoidCallback onShow;
  final VoidCallback onSignIn;
  final ValueChanged<String> onSetName;
  final ValueChanged<SocialAsk> onAsk;
  final ValueChanged<String> onCancel;
  final ValueChanged<String> onOpen;
  final ValueChanged<String> onShare;

  @override
  State<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends State<SocialScreen> {
  var _shownFriends = friendsPage;

  @override
  void initState() {
    super.initState();
    _read(null);
  }

  @override
  void didUpdateWidget(SocialScreen old) {
    super.didUpdateWidget(old);
    _read(old);
  }

  void _read(SocialScreen? old) {
    final now = widget.shown && widget.account.signedIn;
    final was = old != null && old.shown && old.account.signedIn;
    if (now && !was) {
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onShow());
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final account = widget.account;
    final ui = widget.ui;
    final c = ui.circle;
    final expired =
        account.backup == BackupState.expired ||
        ui.problem == SocialProblem.expired;
    return PageFrame(
      children: [
        const SizedBox(height: Sizes.row),
        Semantics(header: true, child: Txt('Social', TextStyles.largeTitle)),
        if (!account.signedIn) ...[
          const SizedBox(height: Space.sm),
          Txt(
            "Add friends by code to see each other's lifts and compare your best sets.",
            TextStyles.body,
            color: p.fg2,
          ),
          const SizedBox(height: Space.xxl),
          PillButton(
            account.busy == AccountBusy.signingIn
                ? account.busy!.label
                : 'Sign in with Google',
            widget.onSignIn,
            primary: true,
            enabled: account.busy == null,
          ),
          if (account.notice case final n?) GroupFooter(n),
        ] else ...[
          if (expired || ui.problem != null)
            ProblemRow(
              problemLine(ui.problem, expired: expired, stale: c != null),
              expired: expired,
              signingIn: account.busy == AccountBusy.signingIn,
              onSignIn: widget.onSignIn,
              onRetry: widget.onShow,
            ),
          if (c == null)
            if (ui.problem == null && !expired) ...[
              const SizedBox(height: Space.xxl),
              Txt('Loading friends…', TextStyles.body, color: p.fg2),
            ] else
              const SizedBox.shrink()
          else if (c.name == null)
            _NameStep(
              initial: displayName(account.name ?? '') ?? '',
              busy: ui.busy == SocialBusy.saving,
              notice: ui.notice,
              onSave: widget.onSetName,
            )
          else
            ..._circle(context, c),
        ],
      ],
    );
  }

  List<Widget> _circle(BuildContext context, Circle c) {
    final p = RepsilonTheme.of(context);
    final ui = widget.ui;
    SocialBusy? busyFor(String id) => ui.about == id ? ui.busy : null;
    final shown = c.friends.take(_shownFriends).toList();
    return [
      if (ui.notice case final n?) ...[
        const SizedBox(height: Space.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          child: Txt(n, TextStyles.footnote, color: p.red),
        ),
      ],
      if (c.incoming.isNotEmpty) ...[
        const GroupHeader('Requests'),
        Group(
          children: [
            for (final (i, r) in c.incoming.indexed)
              GroupRow(
                first: i == 0,
                children: [
                  Expanded(
                    child: Beside(
                      text: wrapping(r.name),
                      style: TextStyles.body,
                      color: p.fg,
                      trailing: switch (busyFor(r.id)) {
                        final b? => Txt(
                          b.label,
                          TextStyles.subhead,
                          color: p.fg2,
                        ),
                        null => Wrap(
                          alignment: WrapAlignment.end,
                          spacing: Space.sm,
                          runSpacing: Space.sm,
                          children: [
                            SmallPill(
                              'Decline',
                              () => widget.onAsk(DeclineRequest(r)),
                            ),
                            SmallPill(
                              'Accept',
                              () => widget.onAsk(AcceptRequest(r)),
                              primary: true,
                            ),
                          ],
                        ),
                      },
                    ),
                  ),
                ],
              ),
          ],
        ),
        const GroupFooter(
          'A name is what its sender typed, not proof of who they are.',
        ),
      ],
      const GroupHeader('Friends'),
      Group(
        children: [
          for (final (i, f) in shown.indexed)
            GroupRow(
              first: i == 0,
              onTap: () => widget.onOpen(f.id),
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Txt(wrapping(f.name), TextStyles.body),
                      if (busyFor(f.id) case final b?)
                        Txt(b.label, TextStyles.footnote, color: p.fg2),
                    ],
                  ),
                ),
                GlyphIcon(Glyph.chevronRight, color: p.fg3, size: Sizes.icon),
              ],
            ),
          if (c.friends.length > _shownFriends)
            GroupRow(
              first: false,
              onTap: () => setState(() => _shownFriends += friendsPage),
              children: [Txt('Show more', TextStyles.body, color: p.accent)],
            ),
          GroupRow(
            first: c.friends.isEmpty,
            onTap: () => widget.onAsk(const AddFriend()),
            children: [
              GlyphIcon(Glyph.plus, color: p.accent, size: Sizes.icon),
              const SizedBox(width: Space.md),
              Expanded(
                child: Txt('Add a friend', TextStyles.body, color: p.accent),
              ),
            ],
          ),
        ],
      ),
      if (c.friends.isEmpty)
        const GroupFooter(
          'Friends see when you train and for how long, and for each exercise your best set, how many sets you did and your estimated 1RM. Never your food, water or body weight.',
        ),
      if (c.outgoing.isNotEmpty) ...[
        const GroupHeader('Sent requests'),
        Group(
          children: [
            for (final (i, id) in c.outgoing.indexed)
              GroupRow(
                first: i == 0,
                children: [
                  Expanded(
                    child: Beside(
                      text: switch (ui.sentTo[id]) {
                        final code? => showCode(code),
                        null => 'Sent from another phone',
                      },
                      style: ui.sentTo[id] != null
                          ? TextStyles.tabularOf(TextStyles.body)
                          : TextStyles.body,
                      color: ui.sentTo[id] != null ? p.fg : p.fg2,
                      trailing: switch (busyFor(id)) {
                        final b? => Txt(
                          b.label,
                          TextStyles.subhead,
                          color: p.fg2,
                        ),
                        null => SmallPill('Cancel', () => widget.onCancel(id)),
                      },
                    ),
                  ),
                ],
              ),
          ],
        ),
        const GroupFooter('Nothing is shared until they accept.'),
      ],
      const GroupHeader('You'),
      Group(
        children: [
          GroupRow(
            first: true,
            children: [
              Expanded(
                child: Beside(
                  over: 'Friend code',
                  text: c.code == null ? 'No code yet' : showCode(c.code!),
                  style: TextStyles.tabularOf(TextStyles.title3),
                  color: c.code != null ? p.fg : p.fg2,
                  gap: 0,
                  trailing: c.code == null
                      ? const SizedBox.shrink()
                      : SmallPill('Share', () => widget.onShare(c.code!)),
                ),
              ),
            ],
          ),
          GroupRow(
            first: false,
            onTap: () => widget.onAsk(Rename(c.name ?? '')),
            children: [
              Expanded(
                child: BesideOrUnder(
                  lead: Txt('Name', TextStyles.body),
                  trail: Txt(
                    wrapping(c.name ?? ''),
                    TextStyles.body,
                    color: p.fg2,
                    align: TextAlign.end,
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              GlyphIcon(Glyph.chevronRight, color: p.fg3, size: Sizes.icon),
            ],
          ),
        ],
      ),
      const GroupFooter(
        'Give your code to a friend so they can send you a request.',
      ),
      if (sharingLine(widget.account) case final line?) GroupFooter(line),
    ];
  }
}

/// The text the Share sheet sends with [code].
String shareText(String code) =>
    'Add me as a friend in Repsilon with my friend code ${showCode(code)}.';

/// A break the line breaker may take, zero width.
const wrap = '\u200b';

/// [name] with a [wrap] after each hyphen, so it breaks there rather than
/// inside a word wider than the row.
String wrapping(String name) => name.replaceAll('-', '-$wrap');

/// A failed read: Try again (or Sign in again) over why.
class ProblemRow extends StatelessWidget {
  const ProblemRow(
    this.line, {
    super.key,
    required this.expired,
    required this.signingIn,
    required this.onSignIn,
    required this.onRetry,
  });

  final String line;
  final bool expired;
  final bool signingIn;
  final VoidCallback onSignIn;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: Space.xxl),
      child: Group(
        children: [
          GroupRow(
            first: true,
            onTap: signingIn ? null : (expired ? onSignIn : onRetry),
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt(
                      !expired
                          ? 'Try again'
                          : signingIn
                          ? AccountBusy.signingIn.label
                          : 'Sign in again',
                      TextStyles.body,
                      color: signingIn ? p.fg2 : p.accent,
                    ),
                    Txt(line, TextStyles.footnote, color: p.fg2),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NameStep extends StatefulWidget {
  const _NameStep({
    required this.initial,
    required this.busy,
    required this.notice,
    required this.onSave,
  });

  final String initial;
  final bool busy;
  final String? notice;
  final ValueChanged<String> onSave;

  @override
  State<_NameStep> createState() => _NameStepState();
}

class _NameStepState extends State<_NameStep> {
  late var _name = widget.initial;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final clean = displayName(_name);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.sm),
        Txt(
          'Choose the name friends see beside your lifts. Saving it gives you a friend code to share.',
          TextStyles.body,
          color: p.fg2,
        ),
        const SizedBox(height: Space.xxl),
        NameField(
          _name,
          (v) => setState(() => _name = v),
          placeholder: 'Your name',
        ),
        if (widget.notice case final n?) GroupFooter(n, color: p.red),
        const SizedBox(height: Space.lg),
        PillButton(
          widget.busy ? SocialBusy.saving.label : 'Save name',
          () => clean == null ? null : widget.onSave(clean),
          primary: true,
          enabled: clean != null && !widget.busy,
        ),
      ],
    );
  }
}

/// [text] beside [trailing] while its widest word fits there; otherwise
/// [trailing] goes on a line of its own under it, at the trailing edge.
/// [over] is a footnote above [text]; [gap] the least room beside it.
class Beside extends StatelessWidget {
  const Beside({
    super.key,
    required this.text,
    required this.style,
    required this.color,
    required this.trailing,
    this.over,
    this.gap = Space.md,
  });

  final String text;
  final TextStyle style;
  final Color color;
  final Widget trailing;
  final String? over;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final widest = text
        .split(RegExp('[ $wrap]'))
        .map(
          (w) => (TextPainter(
            text: TextSpan(text: w, style: style),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
          )..layout()).width,
        )
        .fold(0.0, math.max);
    return _BesideBox(
      widest: widest,
      gap: gap,
      under: Space.sm,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (over case final o?)
              Txt(o, TextStyles.footnote, color: RepsilonTheme.of(context).fg2),
            Txt(text, style, color: color),
          ],
        ),
        trailing,
      ],
    );
  }
}

class _BesideBox extends MultiChildRenderObjectWidget {
  const _BesideBox({
    required this.widest,
    required this.gap,
    required this.under,
    required super.children,
  });

  final double widest;
  final double gap;
  final double under;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBeside(widest, gap, under);

  @override
  void updateRenderObject(BuildContext context, _RenderBeside r) => r
    ..widest = widest
    ..gap = gap
    ..under = under
    ..markNeedsLayout();
}

class _BesideData extends ContainerBoxParentData<RenderBox> {}

class _RenderBeside extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _BesideData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _BesideData> {
  _RenderBeside(this.widest, this.gap, this.under);

  double widest;
  double gap;
  double under;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _BesideData) child.parentData = _BesideData();
  }

  void _at(RenderBox c, double x, double y) =>
      (c.parentData! as _BesideData).offset = Offset(x, y);

  @override
  void performLayout() {
    final w = constraints.maxWidth;
    final head = firstChild!;
    final tail = childAfter(head)!;
    tail.layout(BoxConstraints(maxWidth: w), parentUsesSize: true);
    final room = w - tail.size.width - gap;
    if (widest <= room) {
      head.layout(BoxConstraints(maxWidth: room), parentUsesSize: true);
      final h = math.max(head.size.height, tail.size.height);
      _at(head, 0, (h - head.size.height) / 2);
      _at(tail, w - tail.size.width, (h - tail.size.height) / 2);
      size = constraints.constrain(Size(w, h));
    } else {
      head.layout(BoxConstraints(maxWidth: w), parentUsesSize: true);
      _at(head, 0, 0);
      _at(tail, w - tail.size.width, head.size.height + under);
      size = constraints.constrain(
        Size(w, head.size.height + under + tail.size.height),
      );
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
