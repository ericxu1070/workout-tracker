import 'package:flutter/widgets.dart';

import '../app/app_model.dart';
import '../log/body_weight.dart';
import '../form/figure.dart';
import '../form_ui/form_view.dart' show FormView;
import '../settings_ui/rows.dart' show CheckRow;
import '../settings_ui/settings_nav.dart';
import '../settings_ui/settings_screen.dart' show SettingsPage;
import '../strength_ui/strength_screen.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';

/// The questions that left the setup to be asked when they first matter:
/// Your body at the first strength percentile, Body weight at the
/// first weigh-in, Reminders from Home's card before the first one.
enum ProfileItem {
  body('Your body'),
  weight('Body weight'),
  reminders('Reminders');

  const ProfileItem(this.label);

  final String label;

  /// The items [model] has not had answered yet; none on an install set
  /// up before they left the setup.
  static List<ProfileItem> open(AppModel model) => !model.prefs.profileDue
      ? const []
      : [
          if (!model.prefs.profileBody) body,
          if (model.state.weighIns().isEmpty) weight,
          if (!model.prefs.profileReminders) reminders,
        ];
}

/// Opens [item]'s page over [context]; Body weight is the weigh-in sheet,
/// [onWeighIn].
Future<void> openProfile(
  BuildContext context,
  SettingsNav nav,
  ProfileItem item,
  VoidCallback onWeighIn,
) async {
  switch (item) {
    case ProfileItem.body:
      await nav.push(context, (_) => ProfileBodyPage(model: nav.model));
    case ProfileItem.weight:
      onWeighIn();
    case ProfileItem.reminders:
      await nav.page(context, SettingsPage.reminders);
  }
}

/// Home's "Finish your profile" card: a row for each of [items], which
/// [onOpen] opens, and Not now, which puts the card away for good.
class ProfileCard extends StatelessWidget {
  const ProfileCard({
    super.key,
    required this.items,
    required this.onOpen,
    required this.onClose,
  });

  final List<ProfileItem> items;
  final ValueChanged<ProfileItem> onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupHeader('Finish your profile'),
        Group(
          children: [
            for (final (i, item) in items.indexed)
              GroupRow(
                first: i == 0,
                onTap: () => onOpen(item),
                children: [
                  Expanded(child: Txt(item.label, TextStyles.body)),
                  GlyphIcon(Glyph.chevronRight, color: p.fg3),
                ],
              ),
            GroupRow(
              first: false,
              onTap: onClose,
              children: [
                Expanded(
                  child: Txt('Not now', TextStyles.body, color: p.accent),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

/// Your body: the exercise figure, which wears what is chosen, gender,
/// build and birth year, at first only what Settings was given; Save writes
/// them and answers Your body.
class ProfileBodyPage extends StatefulWidget {
  const ProfileBodyPage({super.key, required this.model});

  final AppModel model;

  @override
  State<ProfileBodyPage> createState() => _ProfileBodyPageState();
}

class _ProfileBodyPageState extends State<ProfileBodyPage> {
  static const _builds = [
    ('athletic', 'Athletic'),
    ('bodybuilder', 'Bodybuilder'),
    ('normal', 'Normal'),
  ];

  late bool? _female = widget.model.prefs.bodyFemaleSet;
  late String? _build = widget.model.prefs.bodyBuildSet;
  late int? _birthYear = widget.model.prefs.birthYear;

  void _choose(VoidCallback choice) => setState(() {
    choice();
    final prefs = widget.model.prefs;
    Figure.shape = Figure.body(
      _female ?? prefs.bodyFemale,
      _build ?? prefs.bodyBuild,
    );
  });

  @override
  void dispose() {
    final prefs = widget.model.prefs;
    Figure.shape = Figure.body(prefs.bodyFemale, prefs.bodyBuild);
    super.dispose();
  }

  void _save() {
    final (female, build) = (_female, _build);
    if (female == null || build == null) return;
    widget.model.changeSettings(
      (p) => p
        ..bodyFemale = female
        ..bodyBuild = build
        ..birthYear = _birthYear
        ..profileBody = true,
    );
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return PageFrame(
      bottom: BottomBar(
        children: [
          PillButton(
            'Save',
            _save,
            primary: true,
            enabled: _female != null && _build != null,
            writes: true,
          ),
        ],
      ),
      children: [
        NavRow(onBack: () => Navigator.of(context).maybePop()),
        PageTitle(ProfileItem.body.label, header: true),
        const SizedBox(height: Space.xxl),
        Container(
          height: 280,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: p.elevated,
            borderRadius: BorderRadius.circular(Radii.lg),
          ),
          child: FormView(
            'squat',
            still: Motion.on(context) ? null : 0,
            turning: 1,
          ),
        ),
        const GroupHeader('Gender'),
        Group(
          children: [
            for (final (i, (female, name)) in const [
              (false, 'Male'),
              (true, 'Female'),
            ].indexed)
              CheckRow(
                name,
                _female == female,
                () => _choose(() => _female = female),
                first: i == 0,
              ),
          ],
        ),
        const GroupHeader('Build'),
        Group(
          children: [
            for (final (i, (id, name)) in _builds.indexed)
              CheckRow(
                name,
                _build == id,
                () => _choose(() => _build = id),
                first: i == 0,
              ),
          ],
        ),
        const SizedBox(height: Space.xxl),
        Group(
          children: birthYearRows(
            birthYear: _birthYear,
            today: widget.model.now().date,
            first: true,
            onBirthYear: (y) => setState(() => _birthYear = y),
            accent: p.accent,
          ),
        ),
      ],
    );
  }
}
