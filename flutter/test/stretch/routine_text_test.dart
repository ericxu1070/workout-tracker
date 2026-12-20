import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/stretch/stretch_moves.dart';
import 'package:repsilon/stretch/stretch_routine.dart';

void main() {
  final onFeet = {
    for (final m in [
      StretchMoves.doorwayPecStretch,
      StretchMoves.behindBackClasp,
      StretchMoves.crossBodyShoulder,
      StretchMoves.overheadTriceps,
      StretchMoves.overheadSideBend,
      StretchMoves.eagleArms,
      StretchMoves.standingBackbend,
      StretchMoves.shoulderBackbend,
      StretchMoves.rearHandClasp,
      StretchMoves.wristBiceps,
      StretchMoves.standingQuadStretch,
      StretchMoves.standingForwardFold,
      StretchMoves.wallCalfStretch,
      StretchMoves.heelDropStretch,
      StretchMoves.bandPec,
      StretchMoves.rackLat,
      StretchMoves.bandDislocates,
    ])
      m.id,
  };

  test('a built-in routine that promises standing stretches or no mat or '
      'floor holds only moves done on the feet', () {
    final day = Day(2030, 3, 14);
    final promising = [
      for (final id in StretchRoutines.ids)
        if (StretchRoutines.of(id, null, day) case final r
            when RegExp(r'^Standing|no mat|no floor')
                .hasMatch('${r.description} ${r.pick}'))
          r,
    ];
    expect(promising.map((r) => r.name), contains('Desk reset'));
    for (final r in promising) {
      expect(
        [
          for (final m in r.moves)
            if (!onFeet.contains(m.id)) m.name,
        ],
        isEmpty,
        reason: r.name,
      );
    }
  });
}
