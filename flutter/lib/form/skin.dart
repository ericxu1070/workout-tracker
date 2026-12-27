import 'dart:typed_data';

import 'figure.dart';

/// What a body's skin looks like beyond its shape, a number a vertex of its
/// [Figure] mesh, baked beside it into `skin-<body>.bin` (see NOTICE).
final class Skin {
  Skin._(ByteData b) {
    final verts = b.getInt32(0, Endian.little);
    final from = 8 + b.getInt32(4, Endian.little) * verts;
    final all = Uint8List.sublistView(b);
    shade = all.sublist(from, from + verts);
    hair = all.sublist(from + 2 * verts, from + 3 * verts);
  }

  /// How much light reaches the vertex, 255 but in the hollows between muscles.
  late final Uint8List shade;

  /// How deep in the hair the vertex is, past [edge] inside it.
  late final Uint8List hair;

  static const edge = 128;

  static final _of = <String, Skin>{};

  /// Reads the skin of the body [name] from its baked file's [bytes].
  static void load(String name, ByteData bytes) => _of[name] ??= Skin._(bytes);

  /// The skin of the body [Figure.shape] names, loaded before that body.
  static Skin get current => _of[Figure.shape]!;
}
