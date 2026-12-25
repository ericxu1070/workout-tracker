import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../food/food_log.dart';
import '../food/open_food_facts.dart';
import '../log/app_state.dart';
import '../log/events.dart';
import '../log/streak.dart';
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/format.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';

sealed class ScanStage {
  const ScanStage();

  static const cannotStart = ScanProblem(
    'Scanner unavailable',
    'The scanner could not start on this phone, so take a photo of the food '
        'instead.',
  );

  /// The stage a lookup's [result] leads to.
  static ScanStage of(Lookup result) => switch (result) {
    Found(:final product) => ScanFound(product),
    NotFound() => const ScanProblem(
      'Product not found',
      'Open Food Facts does not know this barcode, so take a photo of the '
          'food instead.',
    ),
    NoCalories() => const ScanProblem(
      'No calories listed',
      'Open Food Facts has this product but not its calories, so take a photo '
          'of the food instead.',
    ),
    Offline() => const ScanProblem(
      'No connection',
      'The barcode could not be looked up offline, so scan it again once you '
          'are online.',
    ),
    Failed() => const ScanProblem(
      'Lookup failed',
      'Open Food Facts did not answer, so scan it again in a moment.',
    ),
  };
}

final class ScanNotice extends ScanStage {
  const ScanNotice();
}

final class ScanLooking extends ScanStage {
  const ScanLooking(this.barcode);

  final String barcode;
}

/// A product to add: [usual] when the user has logged it before, and so
/// often that it is one of theirs.
final class ScanFound extends ScanStage {
  const ScanFound(this.product, [this.servings = 1, this.usual = false]);

  final Product product;
  final double servings;
  final bool usual;
}

/// No product to show: [title] says what, and [message], one sentence, what
/// to do instead.
final class ScanProblem extends ScanStage {
  const ScanProblem(this.title, this.message);

  final String title;
  final String message;
}

/// [n] servings as the stepper shows them: whole, or with one decimal.
String servingsText(double n) =>
    n % 1 == 0 ? '${n.toInt()}' : n.toStringAsFixed(1);

/// Where a product's numbers come from, beside its brand: Open Food Facts'
/// data is under the ODbL, which asks for the credit.
String scanSource(String? brand) => [?brand, 'Open Food Facts'].join(' · ');

/// [servings] of [product] as food eaten at [at], confirmed, with its exact
/// calories; a second later while another scan holds that second, removed
/// ones included, so no scan ever replaces another.
FoodEstimate scannedEstimate(
  AppState state,
  Product product,
  double servings,
  Stamp at,
) {
  final kcal = (product.kcal * servings).round();
  var t = Stamp(at.date, at.secondOfDay, at.offset);
  while (state.foodEstimates.containsKey(FoodLog.scanName(t))) {
    t = t.plusSeconds(1);
  }
  return FoodEstimate(
    meal: FoodLog.scanName(t),
    label: product.name,
    kcalLow: kcal,
    kcalHigh: kcal,
    confirmed: true,
    barcode: product.barcode,
    brand: product.brand,
    servings: servings,
  );
}

/// A barcode scan: what leaves the phone (once), the lookup, the product
/// with a servings stepper, or why there is none.
class ScanSheet extends StatelessWidget {
  const ScanSheet({
    super.key,
    required this.stage,
    required this.onServings,
    required this.onCancel,
    required this.onAdd,
    required this.onScan,
    required this.onPhoto,
  });

  final ScanStage stage;
  final ValueChanged<double> onServings;
  final VoidCallback onCancel;
  final VoidCallback onAdd;
  final VoidCallback onScan;
  final VoidCallback onPhoto;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.lg,
    children: switch (stage) {
      ScanNotice() => [
        const SheetTitle(
          'Before you scan',
          body:
              'To find the product, the app sends its barcode, and nothing '
              'else, to Open Food Facts.',
        ),
        CancelOr('Scan barcode', onCancel, onScan),
      ],
      ScanLooking(:final barcode) => [
        SheetTitle(
          'Looking up barcode',
          body: 'Asking Open Food Facts about $barcode.',
        ),
        PillButton('Cancel', onCancel, onSurface: true),
      ],
      ScanFound(product: final pr, :final servings, :final usual) => [
        SheetTitle(pr.name, body: scanSource(pr.brand)),
        if (usual)
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: Tag('Your usual'),
          ),
        Txt(
          '${pr.kcal} kcal per '
          '${pr.serving == '1 serving' ? 'serving' : pr.serving}',
          TextStyles.tabularOf(TextStyles.body),
          color: RepsilonTheme.of(context).fg2,
        ),
        Stepper(
          servingsText(servings),
          () => onServings(math.max(servings - 0.5, 0.5)),
          () => onServings(math.min(servings + 0.5, 20)),
          unit: servings == 1 ? 'serving' : 'servings',
          label: 'servings',
        ),
        PillButton(
          'Add ${(pr.kcal * servings).round()} kcal',
          onAdd,
          primary: true,
          writes: true,
        ),
      ],
      ScanProblem(:final title, :final message) => [
        SheetTitle(title, body: message),
        PillPair('Take photo', onPhoto, 'Scan again', onScan, onSurface: true),
      ],
    },
  );
}

/// A scanned food already logged: what, how much and when, with Remove,
/// which asks first.
class ScannedSheet extends StatelessWidget {
  const ScannedSheet({
    super.key,
    required this.est,
    required this.removing,
    required this.onRemoving,
    required this.onRemove,
    required this.onDone,
  });

  final FoodEstimate est;
  final bool removing;
  final ValueChanged<bool> onRemoving;
  final VoidCallback onRemove;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final rows = [
      ('Calories', '${est.kcalLow} kcal'),
      if (est.servings case final s?) ('Servings', servingsText(s)),
      if (scanTime(est.meal) case final t?) ('Time', Fmt.time(t)),
      if (est.barcode case final b?) ('Barcode', b),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: removing
          ? [
              const SheetTitle(
                'Remove this food?',
                body: "It comes off this day's food.",
              ),
              CancelOr(
                'Remove food',
                () => onRemoving(false),
                onRemove,
                destructive: true,
                afterCircle: true,
              ),
            ]
          : [
              SheetTitle(est.label, body: scanSource(est.brand)),
              Group(
                children: [
                  for (final (i, (label, value)) in rows.indexed)
                    GroupRow(
                      first: i == 0,
                      children: [
                        Expanded(child: Txt(label, TextStyles.body)),
                        Txt(
                          value,
                          TextStyles.tabularOf(TextStyles.body),
                          color: p.fg2,
                        ),
                      ],
                    ),
                ],
              ),
              PillWithRound(
                PillButton('Done', onDone, primary: true),
                glyph: Glyph.trash,
                label: 'Remove food',
                onTap: () => onRemoving(true),
                danger: true,
              ),
            ],
    );
  }
}
