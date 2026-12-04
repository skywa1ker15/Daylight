// SCAFFOLD: replaced by feature implementation
import 'package:daylight/core/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

class HabitsScreen extends StatelessWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Space.screen),
          child: GlassCard(child: Text('Habits', style: AppText.title)),
        ),
      ),
    );
  }
}
