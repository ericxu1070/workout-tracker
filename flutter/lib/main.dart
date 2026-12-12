import 'package:material_ui/material_ui.dart';

void main() => runApp(const Repsilon());

class Repsilon extends StatelessWidget {
  const Repsilon({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
        title: 'Repsilon',
        home: Scaffold(body: Center(child: Text('Repsilon'))),
      );
}
