import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../account/social.dart';
import '../account/social_model.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'social_screen.dart';
import 'social_text.dart';

/// What a Social sheet shows for [ask], as `SocialSheetContent` in
/// `ui/Social.kt`. Add and Rename stay open on a failure, showing why.
class SocialSheetContent extends StatefulWidget {
  const SocialSheetContent({
    super.key,
    required this.ask,
    required this.ui,
    required this.onClose,
    required this.onSend,
    required this.onRename,
    required this.onAccept,
    required this.onRemove,
    required this.onDecline,
  });

  final SocialAsk ask;
  final SocialUi ui;
  final VoidCallback onClose;
  final ValueChanged<String> onSend;
  final ValueChanged<String> onRename;
  final ValueChanged<Person> onAccept;
  final ValueChanged<Person> onRemove;
  final ValueChanged<Person> onDecline;

  @override
  State<SocialSheetContent> createState() => _SocialSheetContentState();
}

class _SocialSheetContentState extends State<SocialSheetContent> {
  late var _typed = switch (widget.ask) {
    Rename(:final name) => name,
    _ => '',
  };

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final ui = widget.ui;
    Widget? notice() => ui.notice == null
        ? null
        : Txt(ui.notice!, TextStyles.footnote, color: p.red);
    final children = switch (widget.ask) {
      AddFriend() => [
        const SheetTitle('Add a friend', body: sendConsent),
        CodeField(_typed, (v) => setState(() => _typed = v)),
        ?notice(),
        PillWithRound(
          PillButton(
            ui.busy == SocialBusy.sending
                ? SocialBusy.sending.label
                : 'Send request',
            () => switch (friendCode(_typed)) {
              final c? => widget.onSend(c),
              null => null,
            },
            primary: true,
            enabled: friendCode(_typed) != null && ui.busy == null,
          ),
          glyph: Glyph.x,
          label: 'Cancel',
          onTap: widget.onClose,
        ),
      ],
      Rename() => [
        const SheetTitle(
          'Change your name',
          body: 'Friends see this name beside your lifts.',
        ),
        NameField(
          _typed,
          (v) => setState(() => _typed = v),
          placeholder: 'Your name',
        ),
        ?notice(),
        PillWithRound(
          PillButton(
            ui.busy == SocialBusy.saving
                ? SocialBusy.saving.label
                : 'Save name',
            () => switch (displayName(_typed)) {
              final n? => widget.onRename(n),
              null => null,
            },
            primary: true,
            enabled: displayName(_typed) != null && ui.busy == null,
          ),
          glyph: Glyph.x,
          label: 'Cancel',
          onTap: widget.onClose,
        ),
      ],
      AcceptRequest(:final person) => [
        SheetTitle(
          'Accept the request from ${iso(person.name)}?',
          body: acceptConsent(person.name),
        ),
        CancelOr('Accept', widget.onClose, () => widget.onAccept(person)),
      ],
      RemoveFriend(:final person) => [
        SheetTitle(
          'Remove ${iso(person.name)}?',
          body:
              "You stop seeing each other's lifts at once. ${iso(person.name)} can send you a request again with your code.",
        ),
        CancelOr(
          'Remove friend',
          widget.onClose,
          () => widget.onRemove(person),
          destructive: true,
        ),
      ],
      DeclineRequest(:final person) => [
        SheetTitle(
          "Decline ${iso(person.name)}'s request?",
          body:
              'Nothing is shared. ${iso(person.name)} can send you a request again with your code.',
        ),
        CancelOr(
          'Decline',
          widget.onClose,
          () => widget.onDecline(person),
          destructive: true,
        ),
      ],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.xl,
      children: children,
    );
  }
}

/// A friend code field: capitals shown, the value kept as typed, no
/// suggestions, up to 16 characters.
class CodeField extends StatefulWidget {
  const CodeField(this.value, this.onChanged, {super.key});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<CodeField> createState() => _CodeFieldState();
}

class _CodeFieldState extends State<CodeField> {
  late final _text = _Capitals(text: widget.value);
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final style = TextStyles.tabularOf(TextStyles.body);
    return Semantics(
      label: 'Friend code',
      textField: true,
      child: GestureDetector(
        onTap: _focus.requestFocus,
        child: Container(
          constraints: const BoxConstraints(minHeight: Sizes.row),
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          alignment: AlignmentDirectional.centerStart,
          decoration: BoxDecoration(
            color: p.fill,
            borderRadius: BorderRadius.circular(Radii.md),
          ),
          child: Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              if (widget.value.isEmpty)
                ExcludeSemantics(
                  child: Txt(
                    'Friend code, e.g. 7K3M-9QAZ',
                    TextStyles.body,
                    color: p.fg3,
                    maxLines: 1,
                  ),
                ),
              EditableText(
                controller: _text,
                focusNode: _focus,
                style: style.copyWith(color: p.fg),
                textHeightBehavior: TextStyles.trim,
                cursorColor: p.accent,
                backgroundCursorColor: p.fg3,
                maxLines: 1,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.visiblePassword,
                textCapitalization: TextCapitalization.characters,
                keyboardAppearance: p.brightness,
                inputFormatters: [LengthLimitingTextInputFormatter(16)],
                onChanged: widget.onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows the value in capitals while keeping it as typed.
class _Capitals extends TextEditingController {
  _Capitals({super.text});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) => TextSpan(
    text: text.replaceAllMapped(RegExp('[a-z]'), (m) => m[0]!.toUpperCase()),
    style: style,
  );
}
