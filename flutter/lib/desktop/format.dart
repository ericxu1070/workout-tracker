import 'dart:math' as math;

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

DateTime _at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);

/// A chart time as `MMM d`.
String dayLabel(int ms) {
  final d = _at(ms);
  return '${_months[d.month - 1]} ${d.day}';
}

/// A clock time as `h:mm AM`, with `MMM d, ` before it unless [today].
String syncedLabel(DateTime at, {required bool today}) {
  final h = at.hour % 12 == 0 ? 12 : at.hour % 12;
  final time =
      '$h:${at.minute.toString().padLeft(2, '0')} ${at.hour < 12 ? 'AM' : 'PM'}';
  return today ? time : '${_months[at.month - 1]} ${at.day}, $time';
}

String grouped(num v) {
  final n = v.round();
  final digits = n.abs().toString();
  final out = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

String clock(num sec) {
  final s = sec.round();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

String hm(double minutes) {
  final m = minutes.round();
  final h = m ~/ 60;
  if (m == 0) return minutes > 0 ? '<1 min' : '0 min';
  if (h == 0) return '$m min';
  return m % 60 == 0 ? '$h hr' : '$h hr ${m % 60} min';
}

String plural(num n, String one, String many) =>
    (n == 1 ? one : many).replaceFirst('%1', grouped(n));

String tierName(String t) => switch (t) {
  'cycle' => 'Cycle',
  'custom' => 'Custom',
  _ => t.toUpperCase(),
};

/// Week, day and month ticks: every [k]th Monday from the week of [t0] to
/// [t1], at noon, so labels land on the day the bars and dots stand for.
List<int> weekTicks(int t0, int t1, int maxTicks) {
  const day = 86400000;
  final d0 = _at(t0);
  final noon = DateTime.utc(d0.year, d0.month, d0.day, 12);
  final first = noon.subtract(Duration(days: noon.weekday - 1));
  final weeks = math.max(
    1,
    ((t1 - first.millisecondsSinceEpoch) / (7 * day)).ceil(),
  );
  final step = math.max(1, (weeks / math.max(1, maxTicks - 1)).ceil());
  return [
    for (
      var t = first.millisecondsSinceEpoch;
      t <= t1 + day;
      t += 7 * step * day
    )
      if (t >= t0 - 3 * day) t,
  ];
}

/// Round axis values from [min] to [max] about [count] steps apart.
List<double> ticks(double min, double max, int count) {
  if (!(max > min)) {
    final pad = math.max(1.0, min.abs() * 0.05);
    min -= pad;
    max += pad;
  }
  final raw = (max - min) / math.max(1, count);
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final n = raw / mag;
  final step =
      (n <= 1
          ? 1
          : n <= 2
          ? 2
          : n <= 2.5
          ? 2.5
          : n <= 5
          ? 5
          : 10) *
      mag;
  return [
    for (
      var v = (min / step).floor() * step;
      v <= (max / step).ceil() * step + step / 2;
      v += step
    )
      (v * 1000).round() / 1000,
  ];
}
