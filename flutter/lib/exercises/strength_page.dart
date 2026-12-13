import 'package:flutter/widgets.dart';

import '../history/deletes.dart';
import '../log/app_state.dart';
import '../log/time.dart';
import '../strength_ui/strength_screen.dart';
import '../water/water_screen.dart';
import 'weigh_in.dart';

/// The Strength page with its Log weight sheet over it.
class StrengthPage extends StatefulWidget {
  const StrengthPage({
    super.key,
    required this.state,
    required this.now,
    required this.apply,
    required this.female,
    required this.birthYear,
    required this.onBack,
    required this.onBirthYear,
    required this.onOpen,
  });

  final AppState state;
  final Stamp Function() now;
  final Apply apply;
  final bool female;
  final int? birthYear;
  final VoidCallback onBack;
  final ValueChanged<int?> onBirthYear;
  final ValueChanged<String> onOpen;

  @override
  State<StrengthPage> createState() => _StrengthPageState();
}

class _StrengthPageState extends State<StrengthPage>
    with Deletes<StrengthPage>, WeighIns<StrengthPage> {
  @override
  AppState get deleteState => widget.state;

  @override
  Apply get deleteApply => widget.apply;

  @override
  Stamp Function() get weighInNow => widget.now;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: StrengthScreen(
          state: widget.state,
          female: widget.female,
          birthYear: widget.birthYear,
          today: widget.now().date,
          onBack: widget.onBack,
          onBirthYear: widget.onBirthYear,
          onOpen: widget.onOpen,
          onLogWeight: openWeighIn,
        ),
      ),
      weighInLayer(context),
      ...deleteLayers(context),
    ],
  );
}
