/// The unit distance is entered in for an activity; the log always stores
/// meters.
enum DistanceUnit {
  mi(1609.344, 'mi'),
  yd(0.9144, 'yd'),
  m(1.0, 'm');

  const DistanceUnit(this.meters, this.label);

  final double meters;
  final String label;
}

/// A cardio activity. [unit] is null when distance does not apply. [aliases]
/// only widen search.
final class Activity {
  const Activity(this.id, this.name, [this.unit, this.aliases = const []]);

  final String id;
  final String name;
  final DistanceUnit? unit;
  final List<String> aliases;
}

const _mi = DistanceUnit.mi;
const _yd = DistanceUnit.yd;
const _m = DistanceUnit.m;

abstract final class Activities {
  static const all = [
    Activity('running', 'Running', _mi, ['jog', 'jogging']),
    Activity('treadmill', 'Treadmill run', _mi, ['treadmill']),
    Activity('walking', 'Walking', _mi, ['walk']),
    Activity('hiking', 'Hiking', _mi, ['hike', 'trail']),
    Activity('cycling', 'Cycling', _mi, ['bike', 'biking']),
    Activity('stationary_bike', 'Stationary bike', _mi, [
      'spin',
      'spinning',
      'indoor cycling',
    ]),
    Activity('swimming', 'Swimming (pool)', _yd, ['swim', 'laps']),
    Activity('open_water_swim', 'Open water swim', _yd, [
      'swim',
      'ocean',
      'lake',
    ]),
    Activity('rowing_machine', 'Rowing machine', _m, ['erg', 'rower']),
    Activity('rowing', 'Rowing (on water)', _m, ['crew', 'scull']),
    Activity('paddling', 'Kayaking and paddling', _mi, [
      'kayak',
      'canoe',
      'paddleboard',
      'sup',
    ]),
    Activity('elliptical', 'Elliptical', _mi, ['cross trainer']),
    Activity('inline_skating', 'Inline skating', _mi, [
      'rollerblade',
      'roller skating',
    ]),
    Activity('cross_country_skiing', 'Cross-country skiing', _mi, [
      'nordic',
      'xc ski',
    ]),
    Activity('snowshoeing', 'Snowshoeing', _mi),
    Activity('wheelchair', 'Wheelchair', _mi, ['push']),
    Activity('stair_climber', 'Stair climber', null, [
      'stairmaster',
      'stepmill',
    ]),
    Activity('stairs', 'Stair climbing', null, ['steps']),
    Activity('jump_rope', 'Jump rope', null, ['skipping']),
    Activity('hiit', 'HIIT', null, ['intervals', 'tabata', 'circuit', 'wod']),
    Activity('boot_camp', 'Boot camp'),
    Activity('fitness_class', 'Fitness class', null, ['aerobics', 'class']),
    Activity('calisthenics', 'Calisthenics', null, ['bodyweight']),
    Activity('yoga', 'Yoga'),
    Activity('pilates', 'Pilates'),
    Activity('stretching', 'Stretching', null, ['mobility', 'foam rolling']),
    Activity('dancing', 'Dancing', null, ['dance', 'zumba']),
    Activity('boxing', 'Boxing', null, ['heavy bag', 'sparring']),
    Activity('kickboxing', 'Kickboxing', null, ['muay thai']),
    Activity('martial_arts', 'Martial arts', null, [
      'bjj',
      'jiu jitsu',
      'judo',
      'karate',
      'taekwondo',
      'mma',
      'wrestling',
    ]),
    Activity('climbing', 'Climbing', null, ['bouldering', 'rock climbing']),
    Activity('gymnastics', 'Gymnastics'),
    Activity('basketball', 'Basketball', null, ['hoops']),
    Activity('soccer', 'Soccer', null, ['football', 'futsal']),
    Activity('american_football', 'American football', null, ['flag football']),
    Activity('volleyball', 'Volleyball', null, ['beach volleyball']),
    Activity('baseball', 'Baseball'),
    Activity('softball', 'Softball'),
    Activity('ice_hockey', 'Ice hockey', null, ['hockey']),
    Activity('roller_hockey', 'Roller hockey'),
    Activity('rugby', 'Rugby'),
    Activity('lacrosse', 'Lacrosse'),
    Activity('ultimate', 'Ultimate frisbee', null, ['frisbee', 'disc']),
    Activity('cricket', 'Cricket'),
    Activity('handball', 'Handball'),
    Activity('water_polo', 'Water polo'),
    Activity('tennis', 'Tennis'),
    Activity('pickleball', 'Pickleball'),
    Activity('badminton', 'Badminton'),
    Activity('squash', 'Squash'),
    Activity('racquetball', 'Racquetball'),
    Activity('table_tennis', 'Table tennis', null, ['ping pong']),
    Activity('golf', 'Golf'),
    Activity('fencing', 'Fencing'),
    Activity('skiing', 'Skiing', null, ['ski', 'downhill', 'alpine']),
    Activity('snowboarding', 'Snowboarding'),
    Activity('ice_skating', 'Ice skating', null, ['skate']),
    Activity('surfing', 'Surfing'),
    Activity('other', 'Other'),
  ];

  static final _byId = {for (final a in all) a.id: a};

  static Activity? of(String id) => _byId[id];

  static const nameMax = 40;

  /// Case-insensitive substring match over names and aliases; names starting
  /// with [q] first, then alphabetical. Blank lists all.
  static List<Activity> search(String q) {
    final t = _lower(_trim(q));
    bool starts(Activity a) => _lower(a.name).startsWith(t);
    return all
        .where(
          (a) =>
              _lower(a.name).contains(t) || a.aliases.any((s) => s.contains(t)),
        )
        .toList()
      ..sort(
        (a, b) => starts(a) != starts(b)
            ? (starts(a) ? -1 : 1)
            : _lower(a.name).compareTo(_lower(b.name)),
      );
  }

  /// The activity the user typed: the built-in with that name, else a custom
  /// one whose id is the name slugged like a custom exercise, suffixed when it
  /// collides with a built-in id. Null for a blank name.
  static Activity? typed(String name) {
    final spaced = _trim(name).replaceAll(RegExp(r'[ \t\n\x0B\f\r]+'), ' ');
    final clean = _trim(
      spaced.length > nameMax ? spaced.substring(0, nameMax) : spaced,
    );
    if (clean.isEmpty) return null;
    for (final a in all) {
      if (_sameIgnoringCase(a.name, clean)) return a;
    }
    final slug = _lower(clean)
        .replaceAll(RegExp('[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final base = slug.isEmpty ? 'activity' : slug;
    var n = 1;
    while (_byId.containsKey(n == 1 ? base : '${base}_$n')) {
      n++;
    }
    return Activity(n == 1 ? base : '${base}_$n', clean);
  }
}

const _ktSpaces = {
  0x09,
  0x0A,
  0x0B,
  0x0C,
  0x0D,
  0x1C,
  0x1D,
  0x1E,
  0x1F,
  0x20,
  0xA0,
  0x1680,
  0x2000,
  0x2001,
  0x2002,
  0x2003,
  0x2004,
  0x2005,
  0x2006,
  0x2007,
  0x2008,
  0x2009,
  0x200A,
  0x2028,
  0x2029,
  0x202F,
  0x205F,
  0x3000,
};

String _trim(String s) {
  var (a, b) = (0, s.length);
  while (a < b && _ktSpaces.contains(s.codeUnitAt(a))) {
    a++;
  }
  while (b > a && _ktSpaces.contains(s.codeUnitAt(b - 1))) {
    b--;
  }
  return s.substring(a, b);
}

String _lower(String s) => s.replaceAll('İ', 'i̇').toLowerCase();

const _ascii = {0x130: 0x69, 0x131: 0x69, 0x17F: 0x73, 0x212A: 0x6B};

int _fold(int c) => _ascii[c] ?? (c >= 0x41 && c <= 0x5A ? c + 0x20 : c);

bool _sameIgnoringCase(String ascii, String s) {
  if (ascii.length != s.length) return false;
  for (var i = 0; i < s.length; i++) {
    if (_fold(ascii.codeUnitAt(i)) != _fold(s.codeUnitAt(i))) return false;
  }
  return true;
}
