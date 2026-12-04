// SCAFFOLD: replaced by feature implementation
import 'package:daylight/core/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

class RoutineRunScreen extends StatelessWidget {
  const RoutineRunScreen({super.key, required this.routineId});

  final String routineId;

  @override
  Widget build(BuildContext context) {
    return const DaylightPage(
      title: 'Routine',
      body: Padding(
        padding: EdgeInsets.all(Space.screen),
        child: Align(
          alignment: Alignment.topCenter,
          child: GlassCard(child: Text('Routine', style: AppText.title)),
        ),
      ),
    );
  }
}
