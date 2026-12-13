import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';

import '../log/events.dart';
import '../log/kotlin.dart';
import 'exif.dart';
import 'food_log.dart';
import 'food_memory.dart';
import 'nutrition.dart';
import 'pixels.dart';

const inputSize = 384;
const embeddingSize = 512;

final class Prediction {
  const Prediction(this.label, this.score, this.kcalRange, {this.why});

  final String label;

  /// Cosine between the photo and the label's text, a float32 value.
  final double score;
  final KcalRange kcalRange;

  /// Why this guess leads, when it comes from [FoodMemory] rather than the model.
  final String? why;

  FoodEstimate toEstimate(String mealFileName) => FoodEstimate(
    meal: mealFileName,
    label: label,
    kcalLow: kcalRange.low,
    kcalHigh: kcalRange.high,
    confirmed: true,
  );

  @override
  bool operator ==(Object other) =>
      other is Prediction &&
      other.label == label &&
      other.score == score &&
      other.kcalRange == kcalRange &&
      other.why == why;

  @override
  int get hashCode => Object.hash(label, score, kcalRange, why);

  @override
  String toString() => 'Prediction($label, $score, $kcalRange, $why)';
}

/// The labels the model ranks, each with its text embedding and calories.
final class Labels {
  Labels(this.names, this.text, this.kcal);

  /// `labels.txt`, `text.bin` (float16, little-endian, one row of
  /// [embeddingSize] per label) and `calories.json`. A table of the wrong
  /// size is null, and then nothing is ranked.
  factory Labels.parse({
    required String labels,
    required Uint8List text,
    required String calories,
  }) {
    final names = [
      for (final l in kotlinLines(labels))
        if (l.isNotEmpty) l,
    ];
    final rows = text.length == names.length * embeddingSize * 2
        ? Float32List.fromList([
            for (var i = 0; i < text.length; i += 2)
              _half(text[i] | text[i + 1] << 8),
          ])
        : null;
    return Labels(names, rows, kcalTable(calories));
  }

  final List<String> names;
  final Float32List? text;
  final Map<String, KcalRange> kcal;

  bool get usable => names.isNotEmpty && text != null;

  /// The [topK] labels nearest [embedding], best first.
  List<Prediction> scored(Float32List embedding, int topK) {
    final table = text;
    if (table == null) return const [];
    final scores = [
      for (var row = 0; row < names.length; row++)
        _dot(table, row * embeddingSize, embedding),
    ];
    final order = sortedByDescending<int, double>(
      List.generate(names.length, (i) => i),
      (i) => scores[i],
    );
    return [
      for (final i in order.take(topK))
        Prediction(names[i], scores[i], kcalRange(names[i], kcal)),
    ];
  }
}

double _dot(Float32List table, int offset, Float32List e) {
  var s = 0.0;
  for (var j = 0; j < embeddingSize; j++) {
    s = toFloat(s + toFloat(table[offset + j] * e[j]));
  }
  return s;
}

double _half(int bits) {
  final sign = bits & 0x8000 != 0 ? -1.0 : 1.0;
  final exp = bits >> 10 & 0x1f;
  final mantissa = bits & 0x3ff;
  return switch (exp) {
    0 => sign * mantissa * math.pow(2, -24),
    0x1f => mantissa == 0 ? sign * double.infinity : double.nan,
    _ => sign * (1024 + mantissa) * math.pow(2, exp - 25),
  };
}

/// [raw] L2-normalised in float32, or null for the near-empty embedding a
/// runtime without the model's kernels returns.
Float32List? normalized(Float32List raw) {
  var sum = 0.0;
  for (final v in raw) {
    sum += toFloat(v * v);
  }
  final norm = toFloat(math.sqrt(sum));
  if (toFloat(norm * norm) < 0.5) return null;
  return Float32List.fromList([for (final v in raw) toFloat(v / norm)]);
}

/// The model's input for [square]: R, G, B per pixel as floats 0 to 255.
Float32List tensorOf(Pixels square) {
  final px = square.rgba;
  final t = Float32List(square.width * square.height * 3);
  for (var i = 0, j = 0; i < px.length; i += 4) {
    t[j++] = px[i].toDouble();
    t[j++] = px[i + 1].toDouble();
    t[j++] = px[i + 2].toDouble();
  }
  return t;
}

/// [photo] upright, its short side at most [shortSide] and never enlarged,
/// as the Kotlin `FoodLog.downscale` decodes it: a JPEG sampled down by a
/// power of two in the decoder, then one bilinear step, then EXIF's turn.
Future<Pixels?> downscale(
  Uint8List photo, {
  int shortSide = FoodLog.shortSide,
}) async {
  final orientation = exifOrientation(photo);
  final swap = orientation >= 5 && orientation <= 8;
  final (w, h) = await _bounds(photo) ?? (0, 0);
  final rawW = swap ? h : w;
  final rawH = swap ? w : h;
  if (math.min(rawW, rawH) <= 0) return null;
  double fit(int a, int b) => math.min(
    1.0,
    math.min(
      toFloat(shortSide / math.min(a, b)),
      toFloat(FoodLog.longLimit / math.max(a, b)),
    ),
  );
  final want = fit(rawW, rawH);
  var sample = 1;
  while (toFloat(sample * 2 * want) <= 1) {
    sample *= 2;
  }
  final sw = (rawW / sample).ceil();
  final sh = (rawH / sample).ceil();
  final decoded = await _decode(
    photo,
    width: sample == 1 ? null : (swap ? sh : sw),
    height: sample == 1 ? null : (swap ? sw : sh),
  );
  if (decoded == null) return null;
  final raw = decoded.unoriented(orientation);
  final scale = fit(raw.width, raw.height);
  final degrees = switch (orientation) {
    6 => 90,
    3 => 180,
    8 => 270,
    _ => 0,
  };
  return scale == 1 && degrees == 0
      ? raw
      : raw.transformed(scale, scale, degrees);
}

/// [photo] upright, scaled so its short side is about [size], centre-cropped
/// to a [size] square: the Kotlin `Classifier.square`.
Future<Pixels?> square(Uint8List photo, {int size = inputSize}) async {
  final (w, h) = await _bounds(photo) ?? (0, 0);
  final short = math.min(w, h);
  if (short <= 0) return null;
  final long = math.max(w, h);
  final upright = await downscale(
    photo,
    shortSide: (size * long / short).ceil(),
  );
  return upright == null ? null : centreSquare(upright, size);
}

/// The centre square of [p], scaled to [size].
Pixels centreSquare(Pixels p, int size) {
  if (p.width == size && p.height == size) return p;
  final s = math.min(p.width, p.height);
  final crop = p.crop((p.width - s) ~/ 2, (p.height - s) ~/ 2, s, s);
  return s == size ? crop : crop.scaledTo(size, size);
}

Future<(int, int)?> _bounds(Uint8List photo) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(photo);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final size = (descriptor.width, descriptor.height);
    descriptor.dispose();
    buffer.dispose();
    return size;
  } on Object {
    return null;
  }
}

Future<Pixels?> _decode(Uint8List photo, {int? width, int? height}) async {
  try {
    final codec = await ui.instantiateImageCodec(
      photo,
      targetWidth: width,
      targetHeight: height,
    );
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final pixels = Pixels(
      image.width,
      image.height,
      data!.buffer.asUint8List(),
    );
    image.dispose();
    return pixels;
  } on Object {
    return null;
  }
}

/// On-device food photo guesses: the model turns a photo into an embedding,
/// and [Labels] ranks each label by its cosine with it (ADR 11).
final class Classifier {
  Classifier(this._interpreter, this.labels);

  static const modelAsset = 'assets/food/model.tflite';
  static const labelsAsset = 'assets/food/labels.txt';
  static const textAsset = 'assets/food/text.bin';
  static const caloriesAsset = 'assets/food/calories.json';

  /// Loads the model and its tables from [bundle], or null when any is missing.
  static Future<Classifier?> load([AssetBundle? bundle]) async {
    final assets = bundle ?? rootBundle;
    try {
      final model = await assets.load(modelAsset);
      final labels = Labels.parse(
        labels: await assets.loadString(labelsAsset),
        text: (await assets.load(textAsset)).buffer.asUint8List(),
        calories: await assets.loadString(caloriesAsset),
      );
      return Classifier(await interpreter(model.buffer.asUint8List()), labels);
    } on Object {
      return null;
    }
  }

  /// The model on LiteRT's CPU kernels through XNNPACK with four threads, as
  /// the Kotlin app's `Interpreter` runs it by default.
  static Future<IsolateInterpreter> interpreter(Uint8List model) {
    final options = InterpreterOptions()
      ..threads = 4
      ..addDelegate(
        XNNPackDelegate(options: XNNPackDelegateOptions(numThreads: 4)),
      );
    final it = Interpreter.fromBuffer(model, options: options);
    return IsolateInterpreter.create(address: it.address);
  }

  final IsolateInterpreter _interpreter;
  final Labels labels;

  /// [photo]'s L2-normalised embedding, or null when it cannot be read.
  Future<Float32List?> embed(File photo) async {
    if (!labels.usable) return null;
    try {
      final sq = await square(await photo.readAsBytes());
      return sq == null ? null : await embedSquare(sq);
    } on Object {
      return null;
    }
  }

  Future<Float32List?> embedSquare(Pixels sq) async {
    final output = Float32List(embeddingSize);
    await _interpreter.run(tensorOf(sq), output);
    return normalized(output);
  }

  /// [photo]'s top [topK] labels from the model alone.
  Future<List<Prediction>> classify(File photo, {int topK = 3}) async {
    final emb = await embed(photo);
    return emb == null ? const [] : labels.scored(emb, topK);
  }

  /// [photo]'s guesses: the food [memory] recalls for photos like it first,
  /// then the model's, [topK] in all.
  Future<List<Prediction>> guesses(
    File photo,
    FoodMemory memory, {
    int topK = 3,
  }) async {
    final emb = await embed(photo);
    if (emb == null) return const [];
    return FoodMemory.merge(
      memory.suggest(emb),
      labels.scored(emb, topK),
      topK,
    );
  }

  Future<void> close() => _interpreter.close();
}
