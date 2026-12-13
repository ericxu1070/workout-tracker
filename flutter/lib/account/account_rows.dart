import 'package:flutter/widgets.dart';

import '../platform/features.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'account_ui.dart';

Color _faded(Color c, bool idle) => idle ? c : withAlpha(c, 0.4);

/// Settings, Account, as `AccountRows` in `ui/Account.kt`: who is signed
/// in, the backup and its actions, signing out, and the two deletes. While
/// an action runs, the other rows keep their own color, faded.
class AccountRows extends StatefulWidget {
  const AccountRows({
    super.key,
    required this.ui,
    required this.started,
    required this.onSignIn,
    required this.onSignOut,
    required this.onBackUp,
    required this.onAsk,
    this.onClose,
  });

  final AccountUi ui;
  final bool started;
  final VoidCallback onSignIn;
  final VoidCallback onSignOut;
  final VoidCallback onBackUp;
  final ValueChanged<AccountAsk> onAsk;
  final VoidCallback? onClose;

  @override
  State<AccountRows> createState() => _AccountRowsState();
}

class _AccountRowsState extends State<AccountRows> {
  @override
  void dispose() {
    widget.onClose?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = widget.ui;
    final p = RepsilonTheme.of(context);
    final idle = ui.busy == null;
    Widget text(String s, Color c, {bool enabled = true}) => Semantics(
      enabled: enabled,
      child: Txt(s, TextStyles.body, color: c),
    );
    if (!ui.signedIn && !hasGoogleSignIn) return const SizedBox.shrink();
    if (!ui.signedIn) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: Space.xxl),
          Group(
            children: [
              GroupRow(
                first: true,
                onTap: idle ? widget.onSignIn : null,
                children: [
                  Expanded(
                    child: Txt(
                      ui.busy == AccountBusy.signingIn
                          ? ui.busy!.label
                          : 'Sign in with Google',
                      TextStyles.body,
                      color: idle ? p.accent : p.fg2,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const GroupFooter(
            'Optional: signing in backs up your log and lets you add friends. Everything else works the same without it.',
          ),
          if (ui.notice case final n?) GroupFooter(n),
        ],
      );
    }
    final expired = ui.backup == BackupState.expired;
    final diverged = ui.backup == BackupState.diverged;
    final waits =
        ui.backup == BackupState.offline ||
        ui.backup == BackupState.unavailable ||
        ui.backup == BackupState.serverBusy;
    final backingUp =
        ui.busy == AccountBusy.backingUp || ui.busy == AccountBusy.signingIn
        ? ui.busy
        : null;
    final deleting = ui.noticeFrom == AccountBusy.deleting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.xxl),
        Group(
          children: [
            GroupRow(
              first: true,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Txt(
                        ui.name ?? breakable(ui.email ?? 'Signed in'),
                        TextStyles.body,
                      ),
                      if ((ui.name, ui.email) case (_?, final String e))
                        Txt(breakable(e), TextStyles.footnote, color: p.fg2),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        const GroupHeader('Backup'),
        Group(
          children: [
            GroupRow(
              first: true,
              onTap: idle && !waits && !diverged
                  ? (expired ? widget.onSignIn : widget.onBackUp)
                  : null,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (backingUp != null)
                        Txt(backingUp.label, TextStyles.body, color: p.fg2)
                      else if (!diverged)
                        text(
                          expired ? 'Sign in again' : 'Back up now',
                          _faded(waits ? p.fg : p.accent, idle),
                          enabled: !waits && idle,
                        ),
                      Txt(
                        backupLine(ui, started: widget.started),
                        diverged && backingUp == null
                            ? TextStyles.body
                            : TextStyles.footnote,
                        color: ui.backup.problem ? p.red : p.fg2,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (diverged) ...[
              _ActionRow(
                'Use the backup',
                'Replaces everything logged on this phone.',
                enabled: idle,
                onTap: () => widget.onAsk(AccountAsk.restore),
              ),
              if (widget.started)
                _ActionRow(
                  "Keep this phone's log",
                  'Deletes the backup and backs up this phone\'s log.',
                  enabled: idle,
                  onTap: () => widget.onAsk(AccountAsk.usePhone),
                ),
            ] else if (ui.backup != BackupState.off)
              ui.busy == AccountBusy.restoring
                  ? _ActionRow(
                      ui.busy!.label,
                      'Replaces everything logged on this phone.',
                      enabled: false,
                      color: p.fg2,
                      onTap: () {},
                    )
                  : _ActionRow(
                      'Restore from backup',
                      'Replaces everything logged on this phone.',
                      enabled: idle,
                      onTap: () => widget.onAsk(AccountAsk.restore),
                    ),
          ],
        ),
        if (!deleting && ui.notice != null) GroupFooter(ui.notice!),
        const SizedBox(height: Space.xxl),
        Group(
          children: [
            GroupRow(
              first: true,
              onTap: idle ? widget.onSignOut : null,
              children: [
                text('Sign out', _faded(p.accent, idle), enabled: idle),
              ],
            ),
          ],
        ),
        const GroupFooter(
          'Signing out keeps your backup and your log on this phone.',
        ),
        const SizedBox(height: Space.xxl),
        Group(
          children: [
            GroupRow(
              first: true,
              onTap: idle ? () => widget.onAsk(AccountAsk.deleteBackup) : null,
              children: [
                if (ui.busy == AccountBusy.deleting)
                  Txt(ui.busy!.label, TextStyles.body, color: p.fg2)
                else
                  text('Delete backup', _faded(p.red, idle), enabled: idle),
              ],
            ),
            GroupRow(
              first: false,
              onTap: idle ? () => widget.onAsk(AccountAsk.deleteAccount) : null,
              children: [
                text('Delete account', _faded(p.red, idle), enabled: idle),
              ],
            ),
          ],
        ),
        if (deleting && ui.notice != null) GroupFooter(ui.notice!),
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow(
    this.title,
    this.detail, {
    required this.enabled,
    required this.onTap,
    this.color,
  });

  final String title;
  final String detail;
  final bool enabled;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return GroupRow(
      first: false,
      onTap: enabled ? onTap : null,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                enabled: enabled,
                child: Txt(
                  title,
                  TextStyles.body,
                  color: color ?? _faded(p.accent, enabled),
                ),
              ),
              Txt(detail, TextStyles.footnote, color: p.fg2),
            ],
          ),
        ),
      ],
    );
  }
}

/// The sheet an [AccountAsk] opens: what goes, and Cancel beside the action.
class AccountSheet extends StatelessWidget {
  const AccountSheet(
    this.ask, {
    super.key,
    required this.onCancel,
    required this.onConfirm,
  });

  final AccountAsk ask;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.xl,
    children: [
      SheetTitle(ask.title, body: ask.body),
      CancelOr(ask.action, onCancel, onConfirm, destructive: ask.destructive),
    ],
  );
}

/// Onboarding's "Have a log already?" step, its rows: who signed in, or the
/// line about Google, and an account error in red. Its actions are
/// [AccountStepActions].
class AccountStepRows extends StatelessWidget {
  const AccountStepRows({super.key, required this.ui, required this.started});

  final AccountUi ui;
  final bool started;

  static bool offers(AccountUi ui, bool started) =>
      ui.signedIn && !started && ui.backup == BackupState.diverged;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ui.signedIn) ...[
          Group(
            children: [
              GroupRow(
                first: true,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Txt(
                          ui.name ?? breakable(ui.email ?? 'Signed in'),
                          TextStyles.body,
                        ),
                        if ((ui.name, ui.email) case (_?, final String e))
                          Txt(breakable(e), TextStyles.footnote, color: p.fg2),
                      ],
                    ),
                  ),
                  GlyphIcon(Glyph.check, color: p.accent, size: Sizes.icon),
                ],
              ),
            ],
          ),
          GroupFooter(
            offers(ui, started)
                ? backupLine(ui, started: false)
                : 'Your log is backed up as you train.',
          ),
        ] else
          Txt(
            'Uses your Google account. You can skip this and sign in later in Settings.',
            TextStyles.footnote,
            color: p.fg2,
          ),
        if (ui.notice case final n?) ...[
          const SizedBox(height: Space.lg),
          Txt(n, TextStyles.body, color: p.red),
        ],
      ],
    );
  }
}

/// The step's bottom actions: Skip and Sign in; Start fresh and Restore
/// backup when a backup differs from the empty phone; else Continue.
List<Widget> accountStepActions({
  required AccountUi ui,
  required bool started,
  required VoidCallback onNext,
  required VoidCallback onSignIn,
  required VoidCallback onRestore,
  bool reading = false,
}) {
  final idle = ui.busy == null;
  if (!ui.signedIn) {
    return [
      PillButton('Skip', onNext, enabled: idle && !reading),
      PillButton(
        ui.busy?.label ?? 'Sign in',
        onSignIn,
        primary: true,
        enabled: idle && !reading,
      ),
    ];
  }
  if (AccountStepRows.offers(ui, started)) {
    return [
      PillButton('Start fresh', onNext, enabled: idle),
      PillButton(
        ui.busy?.label ?? 'Restore backup',
        onRestore,
        primary: true,
        enabled: idle,
      ),
    ];
  }
  return [
    PillButton(
      ui.busy == AccountBusy.backingUp ? 'Looking for a backup…' : 'Continue',
      onNext,
      primary: true,
      enabled: idle,
    ),
  ];
}
