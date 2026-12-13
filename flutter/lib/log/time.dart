final class Day implements Comparable<Day> {
  const Day(this.year, this.month, this.day);

  factory Day.ofEpochDay(int epochDay) {
    if (epochDay < -365243219162 || epochDay > 365241780471) {
      throw RangeError.range(epochDay, -365243219162, 365241780471, 'epochDay');
    }
    final z = epochDay + 719468;
    final era = (z >= 0 ? z : z - 146096) ~/ 146097;
    final doe = z - era * 146097;
    final yoe = (doe - doe ~/ 1460 + doe ~/ 36524 - doe ~/ 146096) ~/ 365;
    final doy = doe - (365 * yoe + yoe ~/ 4 - yoe ~/ 100);
    final mp = (5 * doy + 2) ~/ 153;
    final d = doy - (153 * mp + 2) ~/ 5 + 1;
    final m = mp < 10 ? mp + 3 : mp - 9;
    return Day(yoe + era * 400 + (m <= 2 ? 1 : 0), m, d);
  }

  static Day parse(String s) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
    if (m == null) throw FormatException('Not a date: $s');
    final day = Day(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    if (day.month < 1 ||
        day.month > 12 ||
        day.day < 1 ||
        day.day > lengthOfMonth(day.year, day.month)) {
      throw FormatException('Not a date: $s');
    }
    return day;
  }

  final int year;
  final int month;
  final int day;

  int get epochDay {
    final y = month <= 2 ? year - 1 : year;
    final era = (y >= 0 ? y : y - 399) ~/ 400;
    final yoe = y - era * 400;
    final mp = month > 2 ? month - 3 : month + 9;
    final doy = (153 * mp + 2) ~/ 5 + day - 1;
    final doe = yoe * 365 + yoe ~/ 4 - yoe ~/ 100 + doy;
    return era * 146097 + doe - 719468;
  }

  Day plusDays(int days) => days == 0 ? this : Day.ofEpochDay(epochDay + days);

  Day minusDays(int days) => plusDays(-days);

  int get dayOfWeek => (epochDay + 3) % 7 + 1;

  Day get monday => minusDays(dayOfWeek - 1);

  bool isAfter(Day other) => compareTo(other) > 0;

  bool isBefore(Day other) => compareTo(other) < 0;

  static bool isLeap(int year) =>
      year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);

  static int lengthOfMonth(int year, int month) => switch (month) {
    2 => isLeap(year) ? 29 : 28,
    4 || 6 || 9 || 11 => 30,
    _ => 31,
  };

  @override
  int compareTo(Day other) => year != other.year
      ? year.compareTo(other.year)
      : month != other.month
      ? month.compareTo(other.month)
      : day.compareTo(other.day);

  @override
  bool operator ==(Object other) =>
      other is Day &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() {
    final abs = year.abs();
    final String y;
    if (abs < 1000) {
      y = year < 0
          ? '-${(year - 10000).toString().substring(2)}'
          : (year + 10000).toString().substring(1);
    } else {
      y = year > 9999 ? '+$year' : '$year';
    }
    return '$y-${_two(month)}-${_two(day)}';
  }
}

String _two(int n) => n.toString().padLeft(2, '0');

final class Stamp implements Comparable<Stamp> {
  const Stamp(this.date, this.secondOfDay, this.offset);

  final Day date;
  final int secondOfDay;
  final int offset;

  factory Stamp.ofEpochSecond(int epochSecond, int offset) {
    final local = epochSecond + offset;
    final second = local % 86400;
    return Stamp(Day.ofEpochDay((local - second) ~/ 86400), second, offset);
  }

  static Stamp? tryParse(String s) => _parseLog(s);

  static Stamp parse(String s) =>
      _parseLog(s) ?? (throw FormatException('Not a log time: $s'));

  int get epochSecond => date.epochDay * 86400 + secondOfDay - offset;

  int get hour => secondOfDay ~/ 3600;

  int get minute => secondOfDay ~/ 60 % 60;

  int get second => secondOfDay % 60;

  Day toLocalDate() => date;

  Stamp plusSeconds(int seconds) {
    final total = secondOfDay + seconds;
    final days = (total - total % 86400) ~/ 86400;
    return Stamp(date.plusDays(days), total % 86400, offset);
  }

  Stamp minusDays(int days) => Stamp(date.minusDays(days), secondOfDay, offset);

  bool isBefore(Stamp other) => epochSecond < other.epochSecond;

  bool isAfter(Stamp other) => epochSecond > other.epochSecond;

  static int secondsBetween(Stamp from, Stamp to) =>
      to.epochSecond - from.epochSecond;

  int _compareLocal(Stamp other) {
    final c = date.compareTo(other.date);
    return c != 0 ? c : secondOfDay.compareTo(other.secondOfDay);
  }

  @override
  int compareTo(Stamp other) {
    if (offset == other.offset) return _compareLocal(other);
    final c = epochSecond.compareTo(other.epochSecond);
    return c != 0 ? c : _compareLocal(other);
  }

  @override
  bool operator ==(Object other) =>
      other is Stamp &&
      other.date == date &&
      other.secondOfDay == secondOfDay &&
      other.offset == offset;

  @override
  int get hashCode => Object.hash(date, secondOfDay, offset);

  String get _time =>
      '${_two(hour)}:${_two(minute)}${second > 0 ? ':${_two(second)}' : ''}';

  String get _offsetId {
    if (offset == 0) return 'Z';
    final abs = offset.abs();
    final s = abs % 60;
    return '${offset < 0 ? '-' : '+'}${_two(abs ~/ 3600)}:${_two(abs ~/ 60 % 60)}'
        '${s > 0 ? ':${_two(s)}' : ''}';
  }

  @override
  String toString() => '${date}T$_time$_offsetId';

  String format() {
    final yoe = date.year >= 1 ? date.year : 1 - date.year;
    final y = yoe > 9999 ? '+$yoe' : yoe.toString().padLeft(4, '0');
    final abs = offset.abs();
    final zone = offset == 0
        ? 'Z'
        : '${offset < 0 ? '-' : '+'}${_two(abs ~/ 3600)}:${_two(abs ~/ 60 % 60)}';
    return '$y-${_two(date.month)}-${_two(date.day)}T${_two(hour)}:${_two(minute)}:${_two(second)}$zone';
  }
}

final class _Cursor {
  _Cursor(this.s);

  final String s;
  int pos = 0;

  bool get atEnd => pos >= s.length;

  int? digit() {
    if (atEnd) return null;
    final c = s.codeUnitAt(pos) - 0x30;
    return c >= 0 && c <= 9 ? c : null;
  }

  bool literal(String c) {
    if (atEnd || s[pos] != c) return false;
    pos++;
    return true;
  }

  int? fixed(int width) {
    var v = 0;
    for (var i = 0; i < width; i++) {
      final d = digit();
      if (d == null) return null;
      v = v * 10 + d;
      pos++;
    }
    return v;
  }

  int? year({required int subsequentWidth, required bool yearOfEra}) {
    if (atEnd) return null;
    var negative = false;
    var positive = false;
    final first = s[pos];
    if (first == '+') {
      positive = true;
      pos++;
    } else if (first == '-') {
      negative = true;
      pos++;
    }
    final start = pos;
    if (start + 4 > s.length) return null;
    var run = 0;
    while (start + run < s.length &&
        run < 19 + subsequentWidth &&
        _isDigit(s.codeUnitAt(start + run))) {
      run++;
    }
    if (run < 4) return null;
    final width = subsequentWidth > 0
        ? (run - subsequentWidth > 4 ? run - subsequentWidth : 4)
        : run;
    final digits = s.substring(start, start + width);
    if (negative) {
      if (BigInt.parse(digits) == BigInt.zero) return null;
    } else if (positive ? width <= 4 : width > 4) {
      return null;
    }
    final value = BigInt.parse(digits);
    if (value > BigInt.from(999999999)) return null;
    pos = start + width;
    final v = negative ? -value.toInt() : value.toInt();
    if (yearOfEra && v < 1) return null;
    return v;
  }

  int? offset({required bool colon, required String noOffset}) {
    if (s.startsWith(noOffset, pos)) {
      pos += noOffset.length;
      return 0;
    }
    if (atEnd) return null;
    final sign = s[pos];
    if (sign != '+' && sign != '-') return null;
    pos++;
    final h = _twoDigits();
    if (h == null) return null;
    if (colon && !literal(':')) return null;
    final m = _twoDigits();
    if (m == null || h > 23) return null;
    final total = h * 3600 + m * 60;
    if (total > 18 * 3600) return null;
    return sign == '-' ? -total : total;
  }

  int? _twoDigits() {
    final v = fixed(2);
    return v == null || v > 59 ? null : v;
  }
}

bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

Stamp? _resolve(
  int year,
  int month,
  int day,
  int hour,
  int minute,
  int second,
  int offset,
) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final dom = day > Day.lengthOfMonth(year, month)
      ? Day.lengthOfMonth(year, month)
      : day;
  var date = Day(year, month, dom);
  if (minute > 59 || second > 59) return null;
  if (hour == 24 && minute == 0 && second == 0) {
    date = date.plusDays(1);
    hour = 0;
  } else if (hour > 23) {
    return null;
  }
  if (date.year > 999999999) return null;
  return Stamp(date, hour * 3600 + minute * 60 + second, offset);
}

Stamp? _parseLog(String s) {
  final c = _Cursor(s);
  final year = c.year(subsequentWidth: 0, yearOfEra: true);
  if (year == null || !c.literal('-')) return null;
  final month = c.fixed(2);
  if (month == null || !c.literal('-')) return null;
  final day = c.fixed(2);
  if (day == null || !c.literal('T')) return null;
  final hour = c.fixed(2);
  if (hour == null || !c.literal(':')) return null;
  final minute = c.fixed(2);
  if (minute == null || !c.literal(':')) return null;
  final second = c.fixed(2);
  if (second == null) return null;
  final offset = c.offset(colon: true, noOffset: 'Z');
  if (offset == null || !c.atEnd) return null;
  return _resolve(year, month, day, hour, minute, second, offset);
}

Stamp? parseMealStamp(String s) {
  final c = _Cursor(s);
  final year = c.year(subsequentWidth: 4, yearOfEra: false);
  if (year == null) return null;
  final month = c.fixed(2);
  final day = c.fixed(2);
  if (month == null || day == null || !c.literal('T')) return null;
  final hour = c.fixed(2);
  final minute = c.fixed(2);
  final second = c.fixed(2);
  if (hour == null || minute == null || second == null) return null;
  final offset = c.offset(colon: false, noOffset: '+0000');
  if (offset == null || !c.atEnd) return null;
  return _resolve(year, month, day, hour, minute, second, offset);
}
