import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';

final today = Day(2030, 3, 14);
final now = Stamp(today, 15 * 3600 + 7 * 60, -7 * 3600);

Stamp at(Day d, int hour, int minute) =>
    Stamp(d, hour * 3600 + minute * 60, -7 * 3600);

/// A synthetic day of water: three cups today, one yesterday.
final waterSeed = <Event>[
  WaterLogged(id: 'wt1', at: at(today.minusDays(1), 9, 0).format(), ml: 400),
  WaterLogged(id: 'wt2', at: at(today, 8, 10).format(), ml: 250),
  WaterLogged(id: 'wt3', at: at(today, 10, 30).format(), ml: 500),
  WaterLogged(id: 'wt4', at: at(today, 13, 5).format(), ml: 330),
];
