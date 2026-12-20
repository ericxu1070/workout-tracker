enum BodyArea {
  hips('Hips'),
  hamstrings('Hamstrings'),
  quads('Quads'),
  calves('Calves'),
  ankles('Ankles'),
  upperBack('Upper back'),
  chest('Chest'),
  shoulders('Shoulders'),
  lats('Lats'),
  spine('Spine');

  const BodyArea(this.displayName);

  final String displayName;

  String get id => this == upperBack ? 'upper_back' : name;
}

final class Pacing {
  const Pacing(this.stretch, this.hold, this.release);

  final double stretch;
  final double hold;
  final double release;

  static const dynamicPacing = Pacing(1.5, 1.0, 1.5);

  double get period => stretch + hold + release;
}

final class StretchMove {
  const StretchMove({
    required this.id,
    required this.name,
    required this.targetArea,
    required this.holdSec,
    required this.cue,
    this.isUnilateral = false,
    this.isDynamic = false,
    this.pacing,
  });

  final String id;
  final String name;
  final BodyArea targetArea;
  final int holdSec;
  final String cue;
  final bool isUnilateral;
  final bool isDynamic;
  final Pacing? pacing;

  StretchMove copyWith({int? holdSec, bool? isDynamic}) => StretchMove(
    id: id,
    name: name,
    targetArea: targetArea,
    holdSec: holdSec ?? this.holdSec,
    cue: cue,
    isUnilateral: isUnilateral,
    isDynamic: isDynamic ?? this.isDynamic,
    pacing: pacing,
  );

  int get firstSideSec => isUnilateral ? holdSec - holdSec ~/ 2 : holdSec;

  int get secondSideSec => holdSec - firstSideSec;
}
