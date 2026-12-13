import 'package:material_ui/material_ui.dart';

import 'ui/theme.dart';

void main() => runApp(const Repsilon());

class Repsilon extends StatelessWidget {
  const Repsilon({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Repsilon',
    builder: (context, child) => RepsilonTheme(
      palette: Palettes.resolve(
        Appearance.fallback,
        systemDark: MediaQuery.platformBrightnessOf(context) == Brightness.dark,
      ),
      child: child!,
    ),
    home: const Scaffold(body: Center(child: Text('Repsilon'))),
  );
}
