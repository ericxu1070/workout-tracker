import 'package:flutter/widgets.dart';

import '../log/app_state.dart';
import '../log/time.dart';
import '../stretch/stretch_move.dart';
import '../stretch/stretch_moves.dart';
import '../stretch/stretch_routine.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'parts.dart';

/// The Workout tab's Stretching page: every routine to pick and start, each
/// with its own page, then the move library.
const _figure = 44.0;

class StretchScreen extends StatefulWidget {
  const StretchScreen({
    super.key,
    required this.state,
    required this.today,
    required this.defaultId,
    required this.onStart,
    required this.onOpen,
    required this.onNewRoutine,
    this.onBack,
  });

  final AppState? state;
  final Day today;
  final String defaultId;
  final ValueChanged<StretchRoutine> onStart;
  final ValueChanged<StretchRoutine> onOpen;

  /// Called with the name typed in the New routine sheet.
  final ValueChanged<String> onNewRoutine;

  /// Back to the page it was pushed over.
  final VoidCallback? onBack;

  @override
  State<StretchScreen> createState() => _StretchScreenState();
}

class _StretchScreenState extends State<StretchScreen> {
  late String _selected = _defaultKey;
  late bool _more = _moreHasDefault;
  BodyArea? _area;
  StretchMove? _preview;
  String? _naming;

  String get _defaultKey =>
      StretchRoutines.of(widget.defaultId, widget.state, widget.today).key;

  bool get _moreHasDefault =>
      StretchRoutines.more.any((r) => r.key == _defaultKey);

  @override
  void didUpdateWidget(StretchScreen old) {
    super.didUpdateWidget(old);
    if (old.defaultId != widget.defaultId) {
      _selected = _defaultKey;
      _more = _moreHasDefault;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final routines = StretchRoutines.all(widget.state, widget.today);
    final current = routines.firstWhere(
      (r) => r.key == _selected,
      orElse: () => routines.first,
    );
    final defaultKey = _defaultKey;
    final custom = widget.state?.customStretches.values.toList() ?? const [];
    final moves = _area == null
        ? StretchMoves.all
        : StretchMoves.forArea(_area!);

    final room =
        MediaQuery.sizeOf(context).width -
        Space.lg * 4 -
        _figure -
        Space.sm -
        Sizes.smallGlyph -
        Space.sm -
        Sizes.tapTarget;
    final figures = routines.every(
      (r) => widestWord(context, r.name, TextStyles.body) <= room,
    );
    final lead = figures ? _figure + Space.sm : 0.0;

    Widget row(StretchRoutine r, {required bool first}) => GroupRow(
      first: first,
      onTap: () => setState(() => _selected = r.key),
      inset: Space.lg + lead,
      children: [
        if (figures) ...[
          switch (r.moves) {
            [final m, ...] => FigureSlot(m, height: _figure, width: _figure),
            [] => Container(
              width: _figure,
              height: _figure,
              decoration: BoxDecoration(
                color: p.fill,
                borderRadius: BorderRadius.circular(Radii.sm),
              ),
              alignment: Alignment.center,
              child: GlyphIcon(Glyph.stretch, color: p.fg3),
            ),
          },
          const SizedBox(width: Space.sm),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  text: r.name,
                  children: [
                    if (r.key == defaultKey)
                      TextSpan(
                        text: '  Default',
                        style: TextStyles.footnote.copyWith(color: p.fg2),
                      ),
                  ],
                ),
                style: TextStyles.body.copyWith(color: p.fg),
                textHeightBehavior: TextStyles.trim,
              ),
              Txt(routineMeta(r), TextStyles.footnote, color: p.fg2),
            ],
          ),
        ),
        if (r.key == current.key)
          Semantics(
            label: 'Selected',
            child: GlyphIcon(
              Glyph.check,
              color: p.accent,
              size: Sizes.smallGlyph,
            ),
          ),
        const SizedBox(width: Space.sm),
        Pressable(
          onTap: () => widget.onOpen(r),
          shape: const CircleBorder(),
          label: 'Open ${r.name}',
          scale: Motion.smallPressScale,
          child: SizedBox(
            width: 28,
            height: 36,
            child: Center(child: GlyphIcon(Glyph.chevronRight, color: p.fg3)),
          ),
        ),
      ],
    );

    Widget list(double room) => ListView(
      padding: EdgeInsets.fromLTRB(
        Space.lg,
        MediaQuery.paddingOf(context).top,
        Space.lg,
        Space.x3 + room,
      ),
      children: [
        if (widget.onBack case final back?)
          NavRow(onBack: back)
        else
          const SizedBox(height: Sizes.row),
        Semantics(
          header: true,
          child: FitTxt('Stretching', TextStyles.largeTitle),
        ),
        const GroupHeader('Your routines'),
        Group(
          children: [
            for (final (i, r) in custom.indexed) row(r, first: i == 0),
            AddRow(
              'New routine',
              () => setState(() => _naming = ''),
              first: custom.isEmpty,
              inset: Space.lg + lead,
            ),
          ],
        ),
        const GroupHeader('Routines'),
        Group(
          children: [
            row(routines.first, first: true),
            for (final r in StretchRoutines.popular) row(r, first: false),
            Disclosed(
              open: _more,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final r in StretchRoutines.more) row(r, first: false),
                ],
              ),
            ),
            ShowMoreRow(
              _more,
              () => setState(() => _more = !_more),
              lead: lead,
            ),
          ],
        ),
        const GroupHeader('Moves'),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(vertical: Space.xs),
          child: Row(
            spacing: Space.xs,
            children: [
              FilterChip('All', _area == null, () {
                setState(() => _area = null);
              }),
              for (final a in BodyArea.values)
                FilterChip(a.displayName, _area == a, () {
                  setState(() => _area = _area == a ? null : a);
                }),
            ],
          ),
        ),
        const SizedBox(height: Space.xs),
        for (final (i, m) in moves.indexed)
          GroupSlice(
            i,
            moves.length,
            child: MoveRow(
              m,
              moveMeta(m),
              first: i == 0,
              onTap: () => setState(() => _preview = m),
            ),
          ),
      ],
    );

    return Stack(
      children: [
        OverBottom(
          body: list,
          bottom: BottomBar(
            children: [
              PillButton(
                'Start routine',
                () => widget.onStart(current),
                primary: true,
                enabled: current.moves.isNotEmpty,
              ),
            ],
          ),
        ),
        if (_preview case final m?)
          Positioned.fill(
            child: MovePreview(m, () => setState(() => _preview = null)),
          ),
        Positioned.fill(
          child: Sheet(
            visible: _naming != null,
            onDismiss: () => setState(() => _naming = null),
            children: [
              const SheetTitle('New routine'),
              NameField(
                _naming ?? '',
                (v) => setState(() => _naming = v),
                placeholder: 'Name, e.g. Morning',
              ),
              PillButton(
                'Create routine',
                () {
                  final name = _naming ?? '';
                  setState(() => _naming = null);
                  widget.onNewRoutine(name);
                },
                primary: true,
                enabled: (_naming ?? '').trim().isNotEmpty,
                writes: true,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
