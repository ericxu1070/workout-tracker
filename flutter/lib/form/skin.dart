import 'dart:math' as math;
import 'dart:typed_data';

import '../log/muscles.dart';
import 'figure.dart';
import 'rig.dart';

/// What a body's skin looks like beyond its shape, a number a vertex of its
/// [Figure] mesh, baked beside it into `skin-<body>.bin` (see NOTICE).
final class Skin {
  Skin._(ByteData b) {
    final verts = b.getInt32(0, Endian.little);
    final from = 8 + b.getInt32(4, Endian.little) * verts;
    final all = Uint8List.sublistView(b);
    _map = all.sublist(8, from);
    shade = all.sublist(from, from + verts);
    _head = all.sublist(from + verts, from + 2 * verts);
    hair = all.sublist(from + 2 * verts, from + 3 * verts);
  }

  /// How deep each vertex is in each of [Muscle.values], four steps a unit
  /// from [edge] on the muscle's outline.
  late final Uint8List _map;

  /// How much of the vertex is head, 255 all of it.
  late final Uint8List _head;

  /// How much light reaches the vertex, 255 but in the hollows between muscles.
  late final Uint8List shade;

  /// How deep in the hair the vertex is, past [edge] inside it.
  late final Uint8List hair;

  static const edge = 128;

  /// The most units, of [_unit] metres, a depth counts to either side of a
  /// muscle's outline.
  static const rim = 24.0;
  static const _unit = 0.00128;

  /// How far from the spine the lower back reaches, in metres.
  static const _back = 0.1;
  static final _hands = {Bone.handL.index, Bone.handR.index};

  /// Whether vertex [v] is in the hair or so near it that it stays unlit.
  bool hairy(int v) => hair[v] > 110;

  /// How deep each vertex is in the nearest of the muscles [lit], each with
  /// the side of the body it is on, in units from -[rim] outside it to [rim].
  /// The head and the hair are in none. The baked map has a bit of thigh on
  /// the hands and of lower back on the hips, which are left out here.
  Float32List depth(Set<(Muscle, int)> lit) {
    final out = Float32List(shade.length)..fillRange(0, shade.length, -rim);
    final rest = Figure.mesh.pos;
    for (final (m, side) in lit) {
      final cut = !lit.contains((m, -side));
      for (var v = 0; v < out.length; v++) {
        if (_head[v] > 200 || hairy(v)) continue;
        if (m != Muscle.forearms && _hands.contains(Figure.lead[v])) continue;
        var d = (_map[v * Muscle.values.length + m.index] - edge) / 4;
        if (cut) d = math.min(d, rest[v * 3] * side / _unit);
        if (m == Muscle.lowerBack) {
          d = math.min(d, (_back - rest[v * 3].abs()) / _unit);
        }
        if (d > out[v]) out[v] = math.min(d, rim);
      }
    }
    return out;
  }

  static final _of = <String, Skin>{};

  /// Reads the skin of the body [name] from its baked file's [bytes].
  static void load(String name, ByteData bytes) => _of[name] ??= Skin._(bytes);

  /// The skin of the body [Figure.shape] names, loaded before that body.
  static Skin get current => _of[Figure.shape]!;
}
