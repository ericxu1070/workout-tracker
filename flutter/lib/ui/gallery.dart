import 'package:flutter/widgets.dart';

import 'components.dart';
import 'icons.dart';
import 'sheets.dart';
import 'step_pill.dart';
import 'theme.dart';

/// Every shared control in each of its resting states, on synthetic data,
/// for golden tests and widget tests only; no screen of the app opens it.
class Gallery extends StatefulWidget {
  const Gallery({super.key});

  @override
  State<Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<Gallery> {
  var _toggle = true;
  var _segment = 1;
  var _mode = 0;
  var _weight = 135;
  String _number = '';
  var _chip = 0;
  var _more = false;
  var _step = 1;
  var _tab = Tab.exercises;
  var _name = '';
  String? _undo = 'Saved 182.4 lb';
  var _sheet = true;

  Widget _section(String title, List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      GroupHeader(title, inset: 0),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.md,
        children: children,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    void noop() {}
    return ColoredBox(
      color: p.bg,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: Space.lg),
            Txt('Gallery', TextStyles.largeTitle),
            _section('Type', [
              Txt('Title 1 · 225 lb', TextStyles.title1),
              Txt('Title 2', TextStyles.title2),
              Txt('Title 3', TextStyles.title3),
              Txt('Headline', TextStyles.headline),
              Txt('Body: the next workout is Day B.', TextStyles.body),
              Txt('Subhead', TextStyles.subhead, color: p.fg2),
              Txt('Footnote', TextStyles.footnote, color: p.fg2),
              Txt('Caption', TextStyles.caption, color: p.fg3),
            ]),
            _section('Buttons', [
              PillButton('Start workout', noop, primary: true),
              PillButton('Log weight', noop),
              PillButton('Delete weigh-in', noop, danger: true),
              PillButton('Delete workout', noop, destructive: true),
              PillButton('Save 135 lb', noop, primary: true, enabled: false),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  SmallPill('Skip rest', noop),
                  SmallPill('Use 140 lb', noop, primary: true),
                ],
              ),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  IconButton(Glyph.x, 'Close', noop),
                  MiniStep(Glyph.minus, 'Lighter', noop),
                  MiniStep(Glyph.plus, 'Heavier', noop, enabled: false),
                  const SliderThumb(),
                ],
              ),
            ]),
            _section('Stepper', [
              Stepper(
                '$_weight',
                () => setState(() => _weight -= 5),
                () => setState(() => _weight += 5),
                unit: 'lb',
                label: 'squat weight',
              ),
            ]),
            _section('NumberField', [
              Row(
                spacing: Space.md,
                children: [
                  for (final live in [true, false])
                    NumberField(
                      _number,
                      (v) => setState(() => _number = v),
                      label: live ? 'Turns at once' : 'Turns when held',
                      placeholder: '45',
                      live: live,
                      wheel: const WheelRange(0, 500, step: 5, start: 45),
                    ),
                ],
              ),
            ]),
            _section('Segmented', [
              Segmented(
                const ['Week', 'Month', 'All'],
                _segment,
                (i) => setState(() => _segment = i),
              ),
              Segmented(
                const ['Light', 'Dark', 'System'],
                _mode,
                (i) => setState(() => _mode = i),
              ),
            ]),
            _section('Filter chips', [
              Wrap(
                spacing: Space.sm,
                children: [
                  for (final (i, area) in const [
                    'All',
                    'Hips',
                    'Hamstrings',
                    'Shoulders',
                  ].indexed)
                    FilterChip(
                      area,
                      i == _chip,
                      () => setState(() => _chip = i),
                    ),
                ],
              ),
            ]),
            _section('Rows', [
              Group(
                children: [
                  GroupRow(
                    first: true,
                    children: [
                      Expanded(
                        child: BesideOrUnder(
                          lead: Txt('Rest after a heavy set', TextStyles.body),
                          trail: Txt('3 min', TextStyles.body, color: p.fg2),
                        ),
                      ),
                    ],
                  ),
                  GroupRow(
                    first: false,
                    children: [
                      Expanded(child: Txt('Rest timer sound', TextStyles.body)),
                      Toggle(
                        _toggle,
                        'Rest timer sound',
                        (v) => setState(() => _toggle = v),
                      ),
                    ],
                  ),
                  GroupRow(
                    first: false,
                    children: [
                      Expanded(child: Txt('Reminders', TextStyles.body)),
                      Toggle(false, 'Reminders', (_) {}),
                    ],
                  ),
                  GroupRow(
                    first: false,
                    onTap: noop,
                    children: [
                      Expanded(child: Txt('Appearance', TextStyles.body)),
                      Txt(p.name, TextStyles.body, color: p.fg2),
                      const SizedBox(width: Space.xs),
                      GlyphIcon(Glyph.chevronRight, color: p.fg3, size: 16),
                    ],
                  ),
                  Disclosed(
                    open: _more,
                    child: GroupRow(
                      first: false,
                      children: [
                        Expanded(child: Txt('Sync folder', TextStyles.body)),
                        Txt('Not set', TextStyles.body, color: p.fg2),
                      ],
                    ),
                  ),
                  ShowMoreRow(_more, () => setState(() => _more = !_more)),
                ],
              ),
            ]),
            _section('Current set', [
              Group(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(Space.lg),
                    child: StepPillHost(
                      surface: p.elevated,
                      child: Column(
                        spacing: Space.sm,
                        children: [
                          for (var i = 0; i < 3; i++)
                            StepPill(
                              on: i == _step,
                              child: GestureDetector(
                                onTap: () => setState(() => _step = i),
                                child: SizedBox(
                                  height: Sizes.tapTarget,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Txt(
                                          'Set ${i + 1}',
                                          TextStyles.body,
                                        ),
                                      ),
                                      Txt(
                                        '5 × 135 lb',
                                        TextStyles.tabularOf(TextStyles.body),
                                        color: p.fg2,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ]),
            _section('Empty state', [
              EmptyState(
                'No workouts yet',
                action: PillButton('Log weight', noop),
              ),
            ]),
            _section('Name field', [
              NameField(_name, (v) => setState(() => _name = v)),
              NameField('Face pull', (_) {}),
              Suggestions(const [
                ('Face pull', 'Face pull'),
                ('Back to Squat', 'Squat'),
              ], (_) {}),
            ]),
            _section('Confirm', [
              CancelOr('Delete workout', noop, noop, destructive: true),
              PillPair('Resume workout', noop, 'End workout', noop),
            ]),
            _section('Sheet', [
              SizedBox(
                height: MediaQuery.textScalerOf(context).scale(340),
                child: Semantics(
                  container: true,
                  child: ClipRect(
                    child: Stack(
                      children: [
                        Positioned.fill(child: ColoredBox(color: p.bg)),
                        Sheet(
                          visible: _sheet,
                          onDismiss: () => setState(() => _sheet = false),
                          children: [
                            const SheetTitle(
                              'End workout?',
                              body: '3 sets not logged',
                            ),
                            PillPair(
                              'Resume workout',
                              () => setState(() => _sheet = false),
                              'End workout',
                              noop,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ]),
            _section('Undo and bottom bar', [
              UndoBar(
                _undo,
                () => setState(() => _undo = null),
                onDismiss: () => setState(() => _undo = null),
              ),
              BottomBar(
                children: [
                  PillButton('Swap', noop),
                  PillButton('Finish workout', noop, primary: true),
                ],
              ),
            ]),
            _section('Tab bar', [
              SizedBox(
                height: 200,
                child: TabFrame(
                  tab: _tab,
                  onSelect: (t) => setState(() => _tab = t),
                  onTrack: noop,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: Space.sm,
                      children: [
                        for (final w in const ['Squat', 'Bench press', 'Row'])
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: p.elevated,
                              borderRadius: BorderRadius.circular(Radii.lg),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(Space.lg),
                              child: Txt(w, TextStyles.body),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: Space.x4),
          ],
        ),
      ),
    );
  }
}

/// [Gallery] in [palette], [width] logical pixels wide, at [textScale], on a
/// bare app shell, the way the golden and widget tests pump it.
class GalleryApp extends StatelessWidget {
  const GalleryApp({
    super.key,
    required this.palette,
    this.width = 360,
    this.textScale = 1,
  });

  final Palette palette;
  final double width;
  final double textScale;

  @override
  Widget build(BuildContext context) => WidgetsApp(
    color: palette.accent,
    debugShowCheckedModeBanner: false,
    builder: (context, _) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: RepsilonTheme(
        palette: palette,
        child: DefaultTextStyle(
          style: TextStyles.body.copyWith(color: palette.fg),
          child: ColoredBox(
            color: palette.bg,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: const SingleChildScrollView(child: Gallery()),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
