import '../home/format.dart';
import '../log/time.dart';

/// What the account is doing right now; its button waits meanwhile.
enum AccountBusy {
  signingIn('Signing in…'),
  backingUp('Backing up…'),
  restoring('Restoring…'),
  deleting('Deleting…');

  const AccountBusy(this.label);

  final String label;
}

/// Where the backup stood after its last run, saved under the Kotlin
/// enum's name ([saved]) so a carried-over state reads back.
enum BackupState {
  idle,
  offline,
  unavailable,
  serverBusy,
  full,
  expired,
  diverged,
  stuck,
  off;

  String get saved => name[0].toUpperCase() + name.substring(1);

  static BackupState? of(Object? saved) =>
      values.where((s) => s.saved == saved).firstOrNull;

  /// The states that need the user to look: shown in red.
  bool get problem =>
      this == full || this == expired || this == diverged || this == stuck;
}

/// The account as the screens show it, as `AccountUi` in `ui/Account.kt`.
final class AccountUi {
  const AccountUi({
    this.signedIn = false,
    this.email,
    this.name,
    this.busy,
    this.backup = BackupState.idle,
    this.lastBackup,
    this.seq,
    this.notice,
    this.noticeFrom,
    this.liftsFull = false,
  });

  final bool signedIn;
  final String? email;
  final String? name;
  final AccountBusy? busy;
  final BackupState backup;
  final String? lastBackup;
  final int? seq;
  final String? notice;
  final AccountBusy? noticeFrom;
  final bool liftsFull;

  AccountUi withoutNotice() => AccountUi(
    signedIn: signedIn,
    email: email,
    name: name,
    busy: busy,
    backup: backup,
    lastBackup: lastBackup,
    seq: seq,
    liftsFull: liftsFull,
  );
}

/// What the account asks before it deletes or replaces anything.
enum AccountAsk {
  restore(
    'Restore from backup?',
    'Everything logged on this phone is replaced by your backup.',
    'Restore backup',
    destructive: false,
  ),
  usePhone(
    "Keep this phone's log?",
    "Your backup on the server is deleted, and this phone's log is backed up in its place.",
    'Replace backup',
  ),
  deleteBackup(
    'Delete your backup?',
    'The copy of your log on the server is deleted, and friends stop seeing your lifts. Your log on this phone stays. Neither comes back until you choose Back up now.',
    'Delete backup',
  ),
  deleteAccount(
    'Delete your account?',
    'Your account, your backup, your friend code and your friends are deleted from the server, and you are signed out. Your log on this phone stays.',
    'Delete account',
  );

  const AccountAsk(
    this.title,
    this.body,
    this.action, {
    this.destructive = true,
  });

  final String title;
  final String body;
  final String action;
  final bool destructive;
}

String _entries(int n) => '${thousands(n)} ${n == 1 ? 'entry' : 'entries'}';

/// The line under Back up now: when it last went up, or why it waits.
String backupLine(AccountUi ui, {bool started = true}) {
  final last = ui.lastBackup == null
      ? 'Not backed up yet.'
      : 'Last backed up ${ui.lastBackup}.';
  return switch (ui.backup) {
    BackupState.idle => last,
    BackupState.offline =>
      'Waiting for a connection. Your log is safe on this phone.',
    BackupState.unavailable =>
      'Waiting for the server. Your log is safe on this phone.',
    BackupState.serverBusy => 'The server is short of room, so backup waits a few hours. Your log is safe on this phone.',
    BackupState.full => 'Your backup is full (100,000 entries or 20 MB), so nothing more goes up. Your log is safe on this phone.',
    BackupState.expired =>
      'Signed out on the server. Sign in again to keep backing up.',
    BackupState.diverged => () {
      final of = ui.seq == null ? '' : ' of ${_entries(ui.seq!)}';
      return started
          ? "This phone's log and your backup$of differ. Choose which to keep."
          : 'You have a backup$of. Restore it to use it on this phone.';
    }(),
    BackupState.stuck =>
      'Backup stopped at entry ${ui.seq == null ? '?' : thousands(ui.seq!)}, which it cannot send. Your log is safe on this phone.',
    BackupState.off =>
      'Off since you deleted your backup. Back up now turns it on again.',
  };
}

/// Why friends' lifts may be behind this phone's log.
String? sharingLine(AccountUi a) => switch (a) {
  AccountUi(backup: BackupState.off) => 'Friends see none of your workouts since you deleted your backup. Back up now in Settings shares them again.',
  AccountUi(backup: BackupState.diverged) => 'New workouts are not shared until you choose which log to keep in Settings.',
  AccountUi(backup: BackupState.full) =>
    'Your backup is full, so new workouts are not shared.',
  AccountUi(backup: BackupState.stuck) => 'Backup stopped at an entry it cannot send, so new workouts are not shared.',
  AccountUi(liftsFull: true) => 'You share the most lifts the server keeps (10,000), so new workouts are not shared.',
  _ => null,
};

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Mon, Nov 30, 6:42 PM", as `Fmt.date` and `Fmt.time` print [t].
String dateTime(Stamp t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '${_days[t.date.dayOfWeek - 1]}, ${_months[t.date.month - 1]} '
      '${t.date.day}, $h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// [email] with a zero-width break after each `@` and `.`, so a long one
/// wraps there rather than inside a word.
String breakable(String email) =>
    email.replaceAllMapped(RegExp('[@.]'), (m) => '${m[0]}\u200b');

/// "Nov\u00a030", as `Fmt.shortDate` prints [t].
String shortDate(Stamp t) => '${_months[t.date.month - 1]}\u00a0${t.date.day}';
