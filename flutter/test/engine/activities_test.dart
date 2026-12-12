import 'package:repsilon/engine/activities.dart';

import 'cases.dart';

Map<String, Object?>? _json(Activity? a) => a == null
    ? null
    : {
        'id': a.id,
        'name': a.name,
        'unit': switch (a.unit) {
          null => null,
          final u => {'label': u.label, 'meters': u.meters},
        },
        'aliases': a.aliases,
      };

void main() {
  replay('activities_all', 0, (_) => Activities.all.map(_json).toList());
  replay('activities_of', 0, (i) => _json(Activities.of(i['id'] as String)));
  replay(
    'activities_search',
    0,
    (i) => [for (final a in Activities.search(i['q'] as String)) a.id],
  );
  replay(
    'activities_typed',
    0,
    (i) => _json(Activities.typed(i['name'] as String)),
  );
}
