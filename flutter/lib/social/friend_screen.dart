import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../account/account_ui.dart';
import '../account/lifts.dart';
import '../account/social.dart';
import '../account/social_model.dart';
import '../remind/habit.dart' show OffsetOf;
import '../stretch_ui/parts.dart' show NavRow, PageFrame;
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'social_screen.dart';
import 'social_text.dart';

/// One friend, as `FriendScreen` in `ui/Social.kt`: who leads and by how
/// much, the lifts side by side, and Remove friend.
class FriendScreen extends StatefulWidget {
  const FriendScreen({
    super.key,
    required this.account,
    required this.ui,
    required this.id,
    required this.mine,
    required this.offsetOf,
    required this.onBack,
    required this.onLoad,
    required this.onAsk,
    required this.onSignIn,
  });

  final AccountUi account;
  final SocialUi ui;
  final String id;
  final List<LiftRow> mine;
  final OffsetOf offsetOf;
  final VoidCallback onBack;
  final VoidCallback onLoad;
  final ValueChanged<SocialAsk> onAsk;
  final VoidCallback onSignIn;

  @override
  State<FriendScreen> createState() => _FriendScreenState();
}

class _FriendScreenState extends State<FriendScreen> {
  String? _open;

  @override
  void initState() {
    super.initState();
    _load(null);
  }

  @override
  void didUpdateWidget(FriendScreen old) {
    super.didUpdateWidget(old);
    _load(old);
  }

  void _load(FriendScreen? old) {
    if (!widget.account.signedIn) return;
    if (old != null && old.id == widget.id && old.account.signedIn) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onLoad());
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final ui = widget.ui;
    final friend = ui.circle?.friends
        .where((f) => f.id == widget.id)
        .firstOrNull;
    final lifts = ui.friendId == widget.id ? ui.friendLifts : null;
    final problem = ui.circle == null
        ? ui.problem
        : (ui.friendId == widget.id ? ui.friendProblem : null);
    final expired =
        widget.account.backup == BackupState.expired ||
        problem == SocialProblem.expired;
    return PageFrame(
      children: [
        NavRow(onBack: widget.onBack),
        if (!widget.account.signedIn ||
            (ui.circle != null && friend == null)) ...[
          Txt('Not friends', TextStyles.largeTitle),
          const SizedBox(height: Space.sm),
          Txt(
            'You no longer share lifts with this person.',
            TextStyles.body,
            color: p.fg2,
          ),
          const SizedBox(height: Space.xxl),
          PillButton('Back to Social', widget.onBack, primary: true),
        ] else if (friend == null || lifts == null) ...[
          if (friend != null) Txt(friend.name, TextStyles.largeTitle),
          if (problem != null || expired)
            ProblemRow(
              problemLine(problem, expired: expired, stale: false),
              expired: expired,
              signingIn: widget.account.busy == AccountBusy.signingIn,
              onSignIn: widget.onSignIn,
              onRetry: widget.onLoad,
            )
          else ...[
            const SizedBox(height: Space.lg),
            Txt('Loading lifts…', TextStyles.body, color: p.fg2),
          ],
        ] else
          ..._friend(context, friend, lifts),
      ],
    );
  }

  List<Widget> _friend(
    BuildContext context,
    Person friend,
    List<FriendLift> lifts,
  ) {
    final p = RepsilonTheme.of(context);
    final list = matchups(widget.mine, lifts);
    return [
      Txt(friend.name, TextStyles.largeTitle),
      const SizedBox(height: Space.lg),
      if (list.isEmpty)
        Txt(
          'You and ${iso(friend.name)} have no lifts in common yet. Lifts pair up when you both log the same exercise.',
          TextStyles.body,
          color: p.fg2,
        )
      else ...[
        Row(
          children: [
            Txt(score(list), TextStyles.title1),
            const SizedBox(width: Space.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Txt(leadSentence(list, friend.name), TextStyles.headline),
                  if (closest(list) case final c?)
                    Txt(c, TextStyles.footnote, color: p.fg2),
                ],
              ),
            ),
          ],
        ),
        const GroupHeader('Best estimated 1RM, lb'),
        LeadBars(
          list: list,
          them: friend.name,
          open: _open,
          onToggle: (id) => setState(() => _open = _open == id ? null : id),
          detail: (m) {
            final (a, b) = trend(
              m.exercise,
              widget.mine,
              lifts,
              widget.offsetOf,
            );
            return Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                0,
                Space.lg,
                Space.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TrendChart(
                    mine: a,
                    theirs: b,
                    them: short(friend.name),
                    title: m.name,
                  ),
                  Txt(
                    'Each point is the best of a week, over the last $trendWeeks weeks at most.',
                    TextStyles.footnote,
                    color: p.fg2,
                  ),
                ],
              ),
            );
          },
        ),
      ],
      const SizedBox(height: Space.xxl),
      Group(
        children: [
          GroupRow(
            first: true,
            onTap: () => widget.onAsk(RemoveFriend(friend)),
            children: [Txt('Remove friend', TextStyles.body, color: p.red)],
          ),
        ],
      ),
      const GroupFooter("You stop seeing each other's lifts at once."),
    ];
  }
}

const _value = 56.0;
const _margin = 64.0;

/// Each shared lift as one split bar divided by each side's share, values
/// at both ends and the user's signed lead last; a tapped row opens
/// [detail] under it.
class LeadBars extends StatelessWidget {
  const LeadBars({
    super.key,
    required this.list,
    required this.them,
    required this.open,
    required this.onToggle,
    required this.detail,
  });

  final List<Matchup> list;
  final String them;
  final String? open;
  final ValueChanged<String> onToggle;
  final Widget Function(Matchup) detail;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final number = TextStyles.tabularOf(TextStyles.subhead);
    TextStyle lead(bool on) => on ? TextStyles.weighted(number, 600) : number;
    return Group(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.lg,
            Space.sm,
          ),
          child: Row(
            children: [
              SizedBox(
                width: _value,
                child: Txt(
                  'You',
                  TextStyles.footnote,
                  color: p.fg2,
                  maxLines: 1,
                ),
              ),
              const Spacer(),
              SizedBox(
                width: _value + Space.sm,
                child: Txt(
                  them,
                  TextStyles.footnote,
                  color: p.fg2,
                  maxLines: 1,
                  align: TextAlign.end,
                ),
              ),
              SizedBox(
                width: _margin,
                child: Txt(
                  'Lead',
                  TextStyles.footnote,
                  color: p.fg2,
                  maxLines: 1,
                  align: TextAlign.end,
                ),
              ),
            ],
          ),
        ),
        for (final m in list) ...[
          GroupRow(
            first: false,
            onTap: () => onToggle(m.exercise),
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Txt(m.name, TextStyles.body)),
                        AnimatedRotation(
                          turns: open == m.exercise ? 0.25 : 0,
                          duration: Motion.of(context, Motion.chevron),
                          curve: Motion.easeOutQuart,
                          child: GlyphIcon(
                            Glyph.chevronRight,
                            color: p.fg3,
                            size: Sizes.chevron,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.xs),
                    Row(
                      children: [
                        SizedBox(
                          width: _value,
                          child: Txt(
                            num(m.mine),
                            lead(m.margin > 0),
                            color: m.margin < 0 ? p.fg2 : p.fg,
                            maxLines: 1,
                          ),
                        ),
                        Expanded(child: SplitBar(m, them: them)),
                        SizedBox(
                          width: _value + Space.sm,
                          child: Txt(
                            num(m.theirs),
                            lead(m.margin < 0),
                            color: m.margin > 0 ? p.fg2 : p.fg,
                            maxLines: 1,
                            align: TextAlign.end,
                          ),
                        ),
                        SizedBox(
                          width: _margin,
                          child: Txt(
                            signed(m.margin),
                            lead(m.margin != 0),
                            color: m.margin < 0 ? p.fg2 : p.fg,
                            maxLines: 1,
                            align: TextAlign.end,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          Disclosed(open: open == m.exercise, child: detail(m)),
        ],
      ],
    );
  }
}

/// An 8 dp bar split at [Matchup.share] with a gap, under a taller mark at
/// even.
class SplitBar extends StatelessWidget {
  const SplitBar(this.m, {super.key, required this.them});

  final Matchup m;
  final String them;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final says = m.margin > 0
        ? 'You lead by ${lbs(m.margin)}'
        : m.margin < 0
        ? '${iso(them)} leads by ${lbs(-m.margin)}'
        : 'Even';
    return Semantics(
      label: says,
      child: CustomPaint(
        size: const Size(double.infinity, 14),
        painter: _SplitPainter(
          share: m.share,
          margin: m.margin,
          me: m.margin >= 0 ? p.accent : withAlpha(p.accent, 0.3),
          other: m.margin <= 0 ? p.fg2 : withAlpha(p.fg2, 0.3),
          tick: p.fg3,
        ),
      ),
    );
  }
}

class _SplitPainter extends CustomPainter {
  const _SplitPainter({
    required this.share,
    required this.margin,
    required this.me,
    required this.other,
    required this.tick,
  });

  final double share;
  final int margin;
  final Color me;
  final Color other;
  final Color tick;

  @override
  void paint(Canvas canvas, Size size) {
    const bar = 8.0;
    final top = (size.height - bar) / 2;
    final gap = margin == 0 ? 0.0 : 1.0;
    final split = size.width * share;
    canvas
      ..save()
      ..clipRRect(
        RRect.fromLTRBR(
          0,
          top,
          size.width,
          top + bar,
          const Radius.circular(bar / 2),
        ),
      )
      ..drawRect(Rect.fromLTWH(0, top, split - gap, bar), Paint()..color = me)
      ..drawRect(
        Rect.fromLTWH(split + gap, top, size.width - split - gap, bar),
        Paint()..color = other,
      )
      ..restore()
      ..drawRect(
        Rect.fromLTWH(size.width / 2 - 0.5, 0, 1, size.height),
        Paint()..color = tick,
      );
  }

  @override
  bool shouldRepaint(_SplitPainter old) =>
      old.share != share ||
      old.margin != margin ||
      old.me != me ||
      old.other != other ||
      old.tick != tick;
}

/// Two weekly lines, the user's in the accent and the friend's in gray,
/// each named at its last point, over three value ticks.
class TrendChart extends StatelessWidget {
  const TrendChart({
    super.key,
    required this.mine,
    required this.theirs,
    required this.them,
    required this.title,
  });

  final List<Pt> mine;
  final List<Pt> theirs;
  final String them;
  final String title;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final caption = TextStyles.tabularOf(TextStyles.caption);
    final line = scaler.scale(caption.fontSize!) * caption.height!;
    final last = [...mine, ...theirs].map((x) => x.v).fold(0.0, math.max);
    return Semantics(
      label:
          '$title: you ${mine.isEmpty ? 'none' : '${mine.last.v.round()} lb'}, '
          '$them ${theirs.isEmpty ? 'none' : '${theirs.last.v.round()} lb'}',
      child: ExcludeSemantics(
        child: SizedBox(
          height: 160 + line * 2,
          child: CustomPaint(
            size: Size.infinite,
            painter: _TrendPainter(
              series: [(mine, p.accent, 'You'), (theirs, p.fg2, them)],
              grid: p.separator,
              label: caption.copyWith(color: p.fg2),
              scaler: scaler,
              most: last,
            ),
          ),
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({
    required this.series,
    required this.grid,
    required this.label,
    required this.scaler,
    required this.most,
  });

  final List<(List<Pt>, Color, String)> series;
  final Color grid;
  final TextStyle label;
  final TextScaler scaler;
  final double most;

  TextPainter _text(String s, [Color? color]) => TextPainter(
    text: TextSpan(
      text: s,
      style: color == null ? label : label.copyWith(color: color),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final all = [for (final (pts, _, _) in series) ...pts];
    if (all.isEmpty) return;
    final times = {for (final x in all) x.t.epochSecond}.toList()..sort();
    final lo0 = all.map((x) => x.v).reduce(math.min);
    final hi0 = all.map((x) => x.v).reduce(math.max);
    final step = _niceStep(math.max(hi0 - lo0, 15));
    final lo = (lo0 / step + 0.001).floorToDouble() * step;
    var hi = (hi0 / step - 0.001).ceilToDouble() * step;
    if (hi <= lo) hi = lo + step;
    final ticks = [for (var g = lo; g <= hi + step / 2; g += step) g];
    final texts = [
      for (final (i, g) in ticks.indexed)
        _text('${g.round()}${i == ticks.length - 1 ? ' lb' : ''}'),
    ];
    final left = math.max(48.0, texts.map((t) => t.width).reduce(math.max) + 8);
    final names = [
      for (final (pts, c, n) in series)
        _text(pts.isEmpty ? n : '$n ${pts.last.v.round()}', c),
    ];
    final right = names.map((t) => t.width).reduce(math.max) + 8;
    final top = texts.first.height / 2;
    final bottom = size.height - texts.first.height * 2 - 6;
    final plot = math.max(size.width - left - right, 1.0);
    double x(int t) => times.length == 1
        ? left + plot / 2
        : left + plot * (t - times.first) / (times.last - times.first);
    double y(double v) => bottom - (bottom - top) * (v - lo) / (hi - lo);
    for (final (i, g) in ticks.indexed) {
      canvas.drawLine(
        Offset(left, y(g)),
        Offset(left + plot, y(g)),
        Paint()
          ..color = grid
          ..strokeWidth = 1,
      );
      texts[i].paint(
        canvas,
        Offset(left - 8 - texts[i].width, y(g) - texts[i].height / 2),
      );
    }
    final first = all.reduce(
      (a, b) => a.t.epochSecond <= b.t.epochSecond ? a : b,
    );
    final last = all.reduce(
      (a, b) => a.t.epochSecond >= b.t.epochSecond ? a : b,
    );
    final end = _text(shortDate(last.t));
    if (times.length == 1) {
      end.paint(canvas, Offset(x(times.first) - end.width / 2, bottom + 6));
    } else {
      final start = _text(shortDate(first.t));
      if (left + start.width + 4 <= left + plot - end.width) {
        start.paint(canvas, Offset(left, bottom + 6));
      }
      end.paint(canvas, Offset(left + plot - end.width, bottom + 6));
    }
    final ends = <double>[];
    for (final (si, (pts, color, _)) in series.indexed) {
      if (pts.isEmpty) continue;
      final path = Path();
      for (final (i, pt) in pts.indexed) {
        final o = Offset(x(pt.t.epochSecond), y(pt.v));
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
        canvas.drawCircle(o, 2.5, Paint()..color = color);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      final end = Offset(x(pts.last.t.epochSecond), y(pts.last.v));
      var ny = end.dy - names[si].height / 2;
      for (final e in ends) {
        if ((ny - e).abs() < names[si].height) {
          ny = ny < e ? e - names[si].height : e + names[si].height;
        }
      }
      ends.add(ny);
      names[si].paint(
        canvas,
        Offset(left + plot + 8, ny.clamp(0, size.height - names[si].height)),
      );
    }
  }

  static double _niceStep(double span) {
    final raw = span / 3;
    final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final n = raw / mag;
    return mag *
        (n <= 1
            ? 1
            : n <= 2
            ? 2
            : n <= 5
            ? 5
            : 10);
  }

  @override
  bool shouldRepaint(_TrendPainter old) => true;
}
