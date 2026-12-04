// SCAFFOLD: replaced by feature implementation
import 'package:daylight/core/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Space.screen),
          child: GlassCard(child: Text('Insights', style: AppText.title)),
        ),
      ),
    );
  }
}
