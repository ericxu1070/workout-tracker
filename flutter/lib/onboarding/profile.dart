import 'package:flutter/widgets.dart';

import '../app/app_model.dart';
import '../log/body_weight.dart';
import '../form_ui/form_view.dart' show FormView;
import '../settings_ui/settings_nav.dart';
import '../settings_ui/settings_screen.dart' show SettingsPage;
import '../strength_ui/strength_screen.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';

/// The questions that left the setup to be asked when they first matter
/// (ADR 86): Your body at the first strength percentile, Body weight at the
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
      nav.model.changeSettings((p) => p.profileReminders = true);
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

/// Your body: the exercise figure, gender, build and birth year, each
/// written the moment it is answered. Opening it counts as asked.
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.model.changeSettings((p) => p.profileBody = true),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.model,
    builder: (context, _) {
      final p = RepsilonTheme.of(context);
      final model = widget.model;
      final prefs = model.prefs;
      return PageFrame(
        children: [
          NavRow(onBack: () => Navigator.of(context).maybePop()),
          Semantics(
            header: true,
            child: Txt(ProfileItem.body.label, TextStyles.largeTitle),
          ),
          const SizedBox(height: Space.xxl),
          Container(
            height: 280,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: p.elevated,
              borderRadius: BorderRadius.circular(Radii.lg),
            ),
            child: FormView('squat', still: Motion.on(context) ? null : 0),
          ),
          const GroupHeader('Gender'),
          Segmented(
            const ['Male', 'Female'],
            prefs.bodyFemale ? 1 : 0,
            (i) => model.changeSettings((p) => p.bodyFemale = i == 1),
          ),
          const GroupHeader('Build'),
          Segmented(
            [for (final (_, name) in _builds) name],
            _builds.indexWhere((b) => b.$1 == prefs.bodyBuild).clamp(0, 2),
            (i) => model.changeSettings((p) => p.bodyBuild = _builds[i].$1),
          ),
          const SizedBox(height: Space.xxl),
          Group(
            children: birthYearRows(
              birthYear: prefs.birthYear,
              today: model.now().date,
              first: true,
              onBirthYear: (y) => model.changeSettings((p) => p.birthYear = y),
              accent: p.accent,
            ),
          ),
        ],
      );
    },
  );
}
