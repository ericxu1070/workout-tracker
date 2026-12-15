import 'package:flutter/widgets.dart';

import '../platform/links.dart';
import '../settings/science.dart';
import '../ui/components.dart';
import '../ui/theme.dart';

/// The science page's rows: a note, then each [ScienceGroup]'s rules, each
/// opening its source in the browser.
List<Widget> scienceRows(BuildContext context) {
  final p = RepsilonTheme.of(context);
  return [
    const SizedBox(height: Space.sm),
    Txt(scienceNote, TextStyles.footnote, color: p.fg2),
    for (final g in ScienceGroup.values) ...[
      GroupHeader(g.title),
      Group(
        children: [
          for (final (i, r) in scienceRules.where((r) => r.group == g).indexed)
            GroupRow(
              first: i == 0,
              onTap: () => openLink(r.url),
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Txt(r.rule, TextStyles.body),
                      const SizedBox(height: Space.xs),
                      Txt(r.source, TextStyles.footnote, color: p.accent),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    ],
  ];
}
