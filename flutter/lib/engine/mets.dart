import 'activities.dart';
import 'norms.dart';

/// A Compendium [code] and its MET [value]. In a speed ladder, [fromMph] is
/// the lowest speed the row applies at.
typedef Met = ({String code, double value, double fromMph});

Met _m(String code, double value, [double fromMph = 0]) =>
    (code: code, value: value, fromMph: fromMph);

final _running = [
  _m('12026', 3.3),
  _m('12028', 6.5, 4.0),
  _m('12029', 7.8, 4.3),
  _m('12030', 8.5, 5.0),
  _m('12045', 9.0, 5.5),
  _m('12050', 9.3, 6.0),
  _m('12060', 10.5, 6.7),
  _m('12070', 11.0, 7.0),
  _m('12080', 11.8, 7.5),
  _m('12090', 12.0, 8.0),
  _m('12100', 12.5, 8.6),
  _m('12110', 13.0, 9.0),
  _m('12115', 14.8, 9.3),
  _m('12120', 14.8, 10.0),
  _m('12130', 16.8, 11.0),
  _m('12132', 18.5, 12.0),
  _m('12134', 19.8, 13.0),
  _m('12135', 23.0, 14.0),
];
final _walking = [
  _m('17151', 2.3),
  _m('17152', 2.8, 2.0),
  _m('17170', 3.0, 2.5),
  _m('17190', 3.8, 2.8),
  _m('17200', 4.8, 3.5),
  _m('17220', 5.5, 4.0),
  _m('17230', 7.0, 4.5),
  _m('17231', 8.5, 5.0),
];
final _cycling = [
  _m('01010', 4.0),
  _m('01020', 6.8, 10.0),
  _m('01030', 8.0, 12.0),
  _m('01040', 10.0, 14.0),
  _m('01050', 12.0, 16.0),
  _m('01060', 16.8, 20.0),
];
final _ladders = {
  'running': _running,
  'treadmill': _running,
  'walking': _walking,
  'cycling': _cycling,
};

final _general = {
  'running': _m('12150', 8.0),
  'treadmill': _m('12150', 8.0),
  'walking': _m('17160', 3.5),
  'hiking': _m('17080', 6.0),
  'cycling': _m('01014', 7.0),
  'stationary_bike': _m('01200', 6.8),
  'swimming': _m('18240', 5.8),
  'open_water_swim': _m('18300', 6.0),
  'rowing_machine': _m('02071', 5.0),
  'rowing': _m('18070', 3.5),
  'paddling': _m('18100', 5.0),
  'elliptical': _m('02048', 5.0),
  'inline_skating': _m('15591', 7.5),
  'cross_country_skiing': _m('19090', 8.5),
  'snowshoeing': _m('19190', 5.3),
  'stair_climber': _m('02065', 9.3),
  'stairs': _m('17131', 6.8),
  'jump_rope': _m('02068', 11.0),
  'hiit': _m('02214', 11.0),
  'boot_camp': _m('02008', 5.0),
  'fitness_class': _m('02000', 7.3),
  'calisthenics': _m('02022', 3.8),
  'yoga': _m('02150', 2.3),
  'pilates': _m('02105', 2.8),
  'stretching': _m('02101', 2.3),
  'dancing': _m('03070', 3.8),
  'boxing': _m('15110', 5.8),
  'kickboxing': _m('15457', 7.3),
  'martial_arts': _m('15430', 10.3),
  'climbing': _m('15533', 8.0),
  'gymnastics': _m('15300', 3.8),
  'basketball': _m('15055', 7.5),
  'soccer': _m('15610', 7.0),
  'american_football': _m('15210', 8.0),
  'volleyball': _m('15710', 4.0),
  'baseball': _m('15620', 5.0),
  'softball': _m('15620', 5.0),
  'ice_hockey': _m('15360', 8.0),
  'rugby': _m('15560', 8.3),
  'lacrosse': _m('15460', 8.0),
  'ultimate': _m('15250', 8.0),
  'cricket': _m('15150', 4.8),
  'handball': _m('15330', 8.0),
  'water_polo': _m('18360', 10.0),
  'tennis': _m('15675', 6.8),
  'badminton': _m('15030', 5.5),
  'squash': _m('15652', 7.3),
  'racquetball': _m('15530', 7.0),
  'table_tennis': _m('15660', 4.0),
  'golf': _m('15255', 4.5),
  'fencing': _m('15200', 6.0),
  'skiing': _m('19075', 7.0),
  'snowboarding': _m('19201', 7.5),
  'ice_skating': _m('19030', 7.0),
  'surfing': _m('18220', 3.0),
};

/// MET values from the 2024 Adult Compendium of Physical Activities
/// (pacompendium.com). Wheelchair, roller hockey and pickleball have no row
/// there, so they get no value, like a custom activity and Other.
abstract final class Mets {
  /// The row for a session of [activity]: walking, running and cycling with a
  /// distance and a time take the speed band their average speed (to 0.01
  /// mph) falls in; everything else takes the activity's general row.
  static Met? of(String activity, int? distanceM, int durationSec) {
    final ladder = _ladders[activity];
    if (ladder != null &&
        distanceM != null &&
        distanceM > 0 &&
        durationSec > 0) {
      final mph =
          (distanceM / DistanceUnit.mi.meters / (durationSec / 3600.0) * 100)
              .round() /
          100.0;
      return ladder.lastWhere((m) => m.fromMph <= mph);
    }
    return _general[activity];
  }

  /// kcal = MET x body weight in kg x hours.
  static double kcal(double met, double bodyLb, int durationSec) =>
      met * bodyLb * Norms.kgPerLb * durationSec / 3600.0;
}
