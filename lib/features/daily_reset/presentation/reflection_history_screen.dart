// SCAFFOLD: replaced by feature implementation
import 'package:daylight/core/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

class ReflectionHistoryScreen extends StatelessWidget {
  const ReflectionHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const DaylightPage(
      title: 'Reflections',
      body: Padding(
        padding: EdgeInsets.all(Space.screen),
        child: Align(
          alignment: Alignment.topCenter,
          child: GlassCard(child: Text('Reflections', style: AppText.title)),
        ),
      ),
    );
  }
}
