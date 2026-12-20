import '../log/kotlin.dart' show thousands;
import '../log/time.dart';

export '../log/kotlin.dart' show thousands;

/// [n] and its unit, never split across lines.
String plural(int n, String one, [String? many]) =>
    '${thousands(n)}$nb${n == 1 ? one : many ?? '${one}s'}';

/// [n] to the half: "4", "4.5".
String half(double n) =>
    '${thousands(n.toInt())}${n == n.floorToDouble() ? '' : '.5'}';

/// [n] sets to the half set: "1 set", "4.5 sets".
String halfSets(double n) => '${half(n)}$nb${n == 1 ? 'set' : 'sets'}';

/// A no-break space, between a number and its unit.
const nb = '\u00a0';

/// Each weekday's name, Monday first.
const weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// Each month's name, January first.
const monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Times, dates and lengths as the Kotlin app's `Fmt` prints them, in
/// US English.
abstract final class Fmt {
  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = [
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

  /// Mon, for a [Day.dayOfWeek].
  static String weekday(int dayOfWeek) => _weekdays[dayOfWeek - 1];

  /// 7:02 AM.
  static String clockTime(int hour, int minute) {
    final h = hour % 12 == 0 ? 12 : hour % 12;
    return '$h:${_two(minute)} ${hour < 12 ? 'AM' : 'PM'}';
  }

  static String time(Stamp t) => clockTime(t.hour, t.minute);

  /// Sun, Nov 8; with its year when that is not [today]'s, so a date over
  /// a year back, or one last year that would read as later than today,
  /// says when it was: Sun, Dec 21, 2025.
  static String date(Day d, Day today) =>
      '${_weekdays[d.dayOfWeek - 1]}, ${_months[d.month - 1]} ${d.day}'
      '${_year(d, today)}';

  /// Nov 8, never split; Dec 21, 2025 in another year than [today]'s.
  static String shortDate(Day d, Day today) =>
      '${_months[d.month - 1]}$nb${d.day}${_year(d, today)}';

  static String _year(Day d, Day today) =>
      d.year == today.year ? '' : ',$nb${d.year}';

  /// Today, Yesterday, Tomorrow, or Sun, Nov 8.
  static String day(Day d, Day today) => d == today
      ? 'Today'
      : d == today.minusDays(1)
      ? 'Yesterday'
      : d == today.plusDays(1)
      ? 'Tomorrow'
      : date(d, today);

  /// Today, 7:02 AM; Sun, Nov 8, 7:02 AM.
  static String weighInTime(Stamp t, Day today) =>
      '${day(t.date, today)}, ${time(t)}';

  /// 1:47, or 1:04:18 past an hour.
  static String clock(int totalSec) {
    final s = totalSec < 0 ? 0 : totalSec;
    final h = s ~/ 3600;
    final m = s % 3600 ~/ 60;
    return h > 0 ? '$h:${_two(m)}:${_two(s % 60)}' : '$m:${_two(s % 60)}';
  }

  /// The whole minutes [minutes] shows for [totalSec], to the nearest.
  static int wholeMinutes(int totalSec) =>
      ((totalSec < 0 ? 0 : totalSec) + 30) ~/ 60;

  /// <1 min, 52 min, 1 hr 20 min, 3 hr; never negative.
  static String minutes(int totalSec) {
    final s = totalSec < 0 ? 0 : totalSec;
    final m = wholeMinutes(s);
    return m == 0 && s > 0
        ? '<1 min'
        : m < 60
        ? '$m min'
        : m % 60 == 0
        ? '${m ~/ 60} hr'
        : '${m ~/ 60} hr ${m % 60} min';
  }

  /// 7:05 – 7:46 AM, or 11:40 AM – 12:20 PM when the halves differ.
  static String timeRange(Stamp a, Stamp b) {
    final x = time(a);
    final y = time(b);
    final half = x.substring(x.length - 2) == y.substring(y.length - 2);
    return '${half ? x.substring(0, x.length - 3) : x} – $y';
  }

  /// 8, 8.5.
  static String rpe(double r) => r % 1 == 0 ? '${r.toInt()}' : '$r';
}

String _two(int n) => n.toString().padLeft(2, '0');
