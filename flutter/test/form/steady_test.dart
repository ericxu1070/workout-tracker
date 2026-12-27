import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/motion.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/rig.dart';

import 'cases.dart';

/// The most any bone's end changes speed from one 60th of a second to the
/// next over a whole rep of [m], in metres a second.
double jump(Motion m) {
  final p = Poser();
  final frames = (m.tempo.period * 60).round();
  List<V> at(int i) {
    m.pose(p, m.tempo.at(i / 60));
    return [for (final b in Bone.values) p[b].at(0.0, Figure.length(b), 0.0)];
  }

  var most = 0.0;
  var (a, b) = (at(0), at(1));
  for (var i = 2; i <= frames + 1; i++) {
    final c = at(i);
    for (var j = 0; j < c.length; j++) {
      most = math.max(most, (c[j] - b[j] * 2.0 + a[j]).len * 60);
    }
    (a, b) = (b, c);
  }
  return most;
}

/// The furthest a foot moves over the floor while it stands on it.
double slide(Motion m) {
  final p = Poser();
  final from = <int, V>{};
  var most = 0.0;
  for (var i = 0; i <= 120; i++) {
    m.pose(p, i / 120);
    for (final s in sides) {
      var low = double.infinity;
      p.skin([Bone.foot(s), Bone.toes(s)], (x, y, z) => low = math.min(low, y));
      if (low > 0.015) {
        from.remove(s);
        continue;
      }
      final toes = p[Bone.toes(s)].o;
      final gone = toes - from.putIfAbsent(s, () => toes);
      most = math.max(most, V(gone.x, 0.0, gone.z).len);
    }
  }
  return most;
}

/// How many degrees [bone] tips away from where a rep starts.
double Function(Motion) tip(Bone bone) => (m) {
  final p = Poser();
  m.pose(p, 0.0);
  final from = p[bone].y;
  var most = 0.0;
  for (var i = 1; i <= 30; i++) {
    m.pose(p, i / 30);
    final it = p[bone].y;
    most = math.max(most, math.atan2(from.cross(it).len, from.dot(it)) / deg);
  }
  return most;
};

void main() {
  setUpAll(loadBodies);

  void holds(String what, double Function(Motion) of, Map<String, double> top) {
    for (final body in Figure.bodies) {
      test('on the $body body $what', () {
        withBody(body, () {
          final got = {for (final id in top.keys) id: of(Motions.of(id))};
          expect({
            for (final e in got.entries)
              if (e.value > top[e.key]!) e.key: e.value,
          }, isEmpty);
        });
      });
    }
  }

  holds('no part snaps', jump, const {
    'deadlift': 0.35,
    'sumo_deadlift': 0.35,
    'romanian_deadlift': 0.35,
    'stiff_leg_deadlift': 0.35,
    'rack_pull': 0.35,
    'trap_bar_deadlift': 0.35,
    'front_squat': 0.35,
    'concentration_curl': 0.35,
    'skullcrusher': 0.35,
    'crunch': 0.35,
    'push_press': 1.0,
    'reverse_lunge': 1.1,
    'hips_mountain_climber': 1.4,
    'muscle_up': 1.5,
    'jump_squat': 2.2,
  });

  holds('a planted foot stays where it is', slide, const {
    'farmers_carry': 0.015,
    'reverse_lunge': 0.015,
    'jump_squat': 0.015,
    'trap_bar_deadlift': 0.015,
  });

  holds('the torso stays still while the arms row', tip(Bone.chest), const {
    'barbell_row': 1.0,
    'pendlay_row': 1.0,
    't_bar_row': 1.0,
    'chest_supported_row': 1.0,
  });

  holds('the lower back stays on the floor', tip(Bone.waist), const {
    'crunch': 1.0,
  });

  holds('the upper arm stays still', tip(Bone.armL), const {
    'skullcrusher': 2.0,
  });
}
