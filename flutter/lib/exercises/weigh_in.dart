import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../history/deletes.dart';
import '../history/history_math.dart';
import '../log/body_weight.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/kotlin.dart';
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/haptics.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';

/// The weigh-in slider's stops: [count] + 1 weights from [min] in [step] lb,
/// starting at stop [start], the reference weight when there is one
/// ([centered]).
typedef WeighInScale = ({
  double min,
  double step,
  int count,
  int start,
  bool centered,
});

double scaleLb(WeighInScale s, int stop) =>
    mathRound((s.min + stop.clamp(0, s.count) * s.step) * 10) / 10.0;

/// Stops around [last]: ±5 lb in tenths when it was weighed within 3 days of
/// [today], ±25 lb in halves when older, and 80 to 400 lb in whole pounds
/// from 170 with no weigh-in at all.
WeighInScale weighInScale(BodyWeight? last, Day today) {
  if (last == null) {
    return (min: 80.0, step: 1.0, count: 320, start: 90, centered: false);
  }
  final recent = !last.at.date.isBefore(today.minusDays(3));
  final (span, step) = recent ? (5.0, 0.1) : (25.0, 0.5);
  final half = (span / step).toInt();
  final below = math.min(
    half,
    mathRound((last.lb - Commands.bodyWeightMin) * 10) ~/ mathRound(step * 10),
  );
  return (
    min: last.lb - below * step,
    step: step,
    count: below + half,
    start: below,
    centered: true,
  );
}

/// A new weigh-in when [id] is null, else an edit of that one, at stop
/// [stop] of [scale], or the [typed] weight when the number was typed; no
/// weight while the typed text is [unread]. A first weigh-in has no
/// reference to start from, so it has no weight until one is typed.
final class WeighInDraft {
  WeighInDraft(
    this.id,
    this.scale,
    this.at,
    this.today, {
    int? stop,
    this.typed,
    this.unread = false,
  }) : stop = stop ?? scale.start;

  final String? id;
  final WeighInScale scale;
  final Stamp at;
  final Day today;
  final int stop;
  final double? typed;
  final bool unread;

  double? get lb =>
      unread ? null : typed ?? (scale.centered ? scaleLb(scale, stop) : null);

  WeighInDraft copyWith({Stamp? at, int? stop, double? typed}) => WeighInDraft(
    id,
    scale,
    at ?? this.at,
    today,
    stop: stop ?? this.stop,
    typed: stop != null ? typed : typed ?? this.typed,
    unread: stop == null && typed == null && unread,
  );

  /// The draft with [lb] typed, or with no weight for text that is none.
  WeighInDraft typedAs(double? lb) => WeighInDraft(
    id,
    scale,
    at,
    today,
    stop: stop,
    typed: lb,
    unread: lb == null,
  );
}

/// Log weight and a weigh-in's edit: the sheet, its save with an undo, and
/// Delete weigh-in on an edit, which also undoes.
mixin WeighIns<T extends StatefulWidget> on Deletes<T> {
  Stamp Function() get weighInNow;

  WeighInDraft? _weighIn;
  WeighInDraft? _lastWeighIn;
  var _weighInOpens = 0;

  void openWeighIn([BodyWeight? entry]) {
    final today = weighInNow().date;
    final scale = entry != null
        ? weighInScale(entry, entry.at.date)
        : weighInScale(deleteState.weighIns().lastOrNull, today);
    _weighInOpens++;
    _setWeighIn(
      WeighInDraft(entry?.id, scale, entry?.at ?? weighInNow(), today),
    );
  }

  void _setWeighIn(WeighInDraft? d) => setState(() {
    _weighIn = d;
    if (d != null) _lastWeighIn = d;
  });

  void _saveWeighIn() {
    final d = _weighIn;
    final lb = d?.lb;
    if (d == null || lb == null) return;
    Haptics.heavyImpact();
    final s = deleteState;
    final events = Commands.logBodyWeight(s, d.id, d.at, lb);
    final w = events.whereType<BodyWeightLogged>().firstOrNull;
    deleteApply(events);
    _setWeighIn(null);
    if (w != null) {
      final before = s.bodyWeights[w.entryId];
      showUndo((
        'Saved ${lbTenths(w.weight)}',
        (now) => Commands.undoBodyWeight(now, w.entryId, before),
      ));
    }
  }

  void _deleteWeighIn() {
    final id = _weighIn?.id;
    _setWeighIn(null);
    final before = id == null ? null : deleteState.bodyWeights[id];
    if (id == null || before == null) return;
    deleteApply(Commands.clearBodyWeight(deleteState, id));
    showUndo((
      'Deleted weigh-in',
      (now) => Commands.undoBodyWeight(now, id, before),
    ));
  }

  Widget weighInLayer(BuildContext context) {
    final s = _weighIn ?? _lastWeighIn;
    return Positioned.fill(
      child: Sheet(
        visible: _weighIn != null,
        onDismiss: () => _setWeighIn(null),
        children: [
          if (s != null)
            ..._weighInSheet(context, s, (d) {
              if (_weighIn != null) _setWeighIn(d);
            }),
        ],
      ),
    );
  }

  List<Widget> _weighInSheet(
    BuildContext context,
    WeighInDraft s,
    ValueChanged<WeighInDraft> update,
  ) {
    final save = switch (s.lb) {
      final lb? => 'Save ${lbTenths(lb)}',
      null => 'Save',
    };
    return [
      SheetTitle(s.id == null ? 'Log weight' : 'Edit weigh-in'),
      WeighInNumber(
        s.lb,
        (lb) => update(s.typedAs(lb)),
        key: ValueKey(_weighInOpens),
      ),
      if (s.scale.centered) ...[
        StepSlider(
          s.stop,
          s.scale.count,
          (stop) {
            if (stop != s.stop) Haptics.selectionClick();
            update(s.copyWith(stop: stop));
          },
          description: 'Weight',
          say: (stop) => lbTenths(scaleLb(s.scale, stop)),
          from: s.scale.start,
        ),
        _TickLabel(
          s.scale.start,
          s.scale.count,
          '${s.id == null ? 'Last' : 'Was'} '
          '${lbTenths(scaleLb(s.scale, s.scale.start))}',
        ),
      ],
      Row(
        children: [
          MiniStep(
            Glyph.chevronLeft,
            'Day before',
            () => update(s.copyWith(at: s.at.minusDays(1))),
          ),
          Expanded(
            child: Txt(
              Fmt.weighInTime(s.at, s.today),
              TextStyles.tabularOf(TextStyles.body),
              align: TextAlign.center,
            ),
          ),
          MiniStep(
            Glyph.chevronRight,
            'Day after',
            () => update(s.copyWith(at: s.at.minusDays(-1))),
            enabled: s.at.date.isBefore(s.today),
          ),
        ],
      ),
      if (s.id == null)
        PillButton(
          save,
          _saveWeighIn,
          primary: true,
          enabled: s.lb != null,
          writes: true,
        )
      else
        PillWithRound(
          PillButton(save, _saveWeighIn, primary: true),
          glyph: Glyph.trash,
          label: 'Delete weigh-in',
          onTap: _deleteWeighIn,
          danger: true,
        ),
    ];
  }
}

/// The slider's reference weight, under its stop.
class _TickLabel extends StatelessWidget {
  const _TickLabel(this.stop, this.count, this.text);

  final int stop;
  final int count;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final style = TextStyles.tabularOf(TextStyles.footnote);
    return LayoutBuilder(
      builder: (context, box) {
        final w = textWidth(context, text, style);
        const knob = Sizes.sliderKnob;
        final x = knob / 2 + (box.maxWidth - knob) * stop / math.max(count, 1);
        return Padding(
          padding: EdgeInsetsDirectional.only(
            start: (x - w / 2).clamp(0.0, math.max(box.maxWidth - w, 0.0)),
          ),
          child: Txt(text, style, color: p.fg2, maxLines: 1),
        );
      },
    );
  }
}

/// The weigh-in readout. A tap selects it for typing; a weight in range
/// sets as it is typed, other text leaves no weight, and Done marks it
/// red; a slider move resets it to the slider's weight. With no weight yet
/// it is empty and takes the focus.
class WeighInNumber extends StatefulWidget {
  const WeighInNumber(this.lb, this.onSet, {super.key});

  final double? lb;
  final ValueChanged<double?> onSet;

  @override
  State<WeighInNumber> createState() => _WeighInNumberState();
}

class _WeighInNumberState extends State<WeighInNumber> {
  late final _text = TextEditingController(text: _shown);
  final _focus = FocusNode();
  var _bad = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      final shown = _shown;
      _text.value = TextEditingValue(
        text: shown,
        selection: _focus.hasFocus
            ? TextSelection(baseOffset: 0, extentOffset: shown.length)
            : TextSelection.collapsed(offset: shown.length),
      );
    });
  }

  @override
  void didUpdateWidget(WeighInNumber old) {
    super.didUpdateWidget(old);
    if (old.lb != widget.lb) {
      _bad = false;
      if (!_focus.hasFocus) _text.text = _shown;
    }
  }

  String get _shown => switch (widget.lb) {
    final lb? => tenths(lb),
    null => '',
  };

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  double? get _typed {
    final v = double.tryParse(_text.text.replaceAll(',', '.'));
    final typed = v == null ? null : mathRound(v * 10) / 10.0;
    return typed == null ||
            typed < Commands.bodyWeightMin ||
            typed > Commands.bodyWeightMax
        ? null
        : typed;
  }

  void _done() {
    final typed = _typed;
    if (typed == null) {
      setState(() => _bad = true);
      return;
    }
    _focus.unfocus();
    widget.onSet(typed);
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final style = TextStyles.display.copyWith(color: _bad ? p.red : p.fg);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Semantics(
          label: 'Weight in pounds',
          textField: true,
          child: IntrinsicWidth(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 40),
              child: EditableText(
                controller: _text,
                focusNode: _focus,
                style: style,
                textScaler: TextScaler.noScaling,
                textHeightBehavior: TextStyles.trim,
                cursorColor: p.accent,
                backgroundCursorColor: p.fg3,
                maxLines: 1,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.done,
                keyboardAppearance: p.brightness,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
                  LengthLimitingTextInputFormatter(6),
                ],
                autofocus: widget.lb == null,
                onChanged: (_) {
                  if (_bad) setState(() => _bad = false);
                  if (_typed != widget.lb) widget.onSet(_typed);
                },
                onSubmitted: (_) => _done(),
              ),
            ),
          ),
        ),
        Txt(' lb', TextStyles.title3, color: p.fg2),
      ],
    );
  }
}
