import '../engine/programs.dart';
import 'events.dart';
import 'load.dart';
import 'muscles.dart';

/// The built-in catalog as one log sees it. A move added after the Kotlin
/// app answers only for ids the log never defined itself (ADR 44).
final class Builtins {
  const Builtins([this.defined = const {}]);

  factory Builtins.of(Iterable<String> ids) =>
      ids.fold(const Builtins(), (b, id) => b.define(id));

  final Set<String> defined;

  Builtins define(String id) =>
      Catalog.addedIds.contains(catalogKey(id)) && !defined.contains(id)
      ? Builtins({...defined, id})
      : this;

  bool _added(String id) =>
      defined.isEmpty || !defined.map(catalogKey).contains(catalogKey(id));

  bool hold(String id) => Catalog.hold.contains(id) && _added(id);

  bool oneSided(String id) => Catalog.oneSided.contains(id) && _added(id);

  bool barbell(String id) => Catalog.barbell.contains(id) && _added(id);

  Targets? targets(String id) => Muscles.of(id, _added(id));

  double? baseFactor(String id) => defaultBodyweightFactor(id, _added(id));

  double? factor(String id, [ExerciseMeta? meta]) =>
      meta?.bodyweightFactor ??
      (meta?.parent == null ? null : baseFactor(meta!.parent!)) ??
      baseFactor(id);

  bool calisthenics(String id) => baseFactor(id) != null;

  Equipment gear(String id) => equipmentOf(id, _added(id));
}
