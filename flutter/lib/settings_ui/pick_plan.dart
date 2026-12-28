import 'package:file_selector/file_selector.dart';

import '../engine/programs.dart';
import '../log/app_state.dart';
import '../log/plan_file.dart';

/// The plan in a file the user picks, or null when they pick none. Throws
/// [PlanProblem].
// shortcut: Android's picker plugin reads the whole file before the size
// check, so only JSON and text files are offered; replace it if that crashes.
Future<Program?> pickPlan(AppState state) async {
  try {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          mimeTypes: ['application/json', 'text/plain'],
          uniformTypeIdentifiers: ['public.json', 'public.plain-text'],
        ),
      ],
    );
    if (file == null) return null;
    if (await file.length() > PlanFile.bytesMax) throw PlanFile.tooLarge;
    return PlanFile.read(state, await file.readAsBytes());
  } on PlanProblem {
    rethrow;
  } on Object {
    throw const PlanProblem('The app could not open this file.');
  }
}
