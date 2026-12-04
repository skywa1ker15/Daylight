// SCAFFOLD: replaced by feature implementation
import 'package:daylight/core/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const DaylightPage(
      title: 'About',
      body: Padding(
        padding: EdgeInsets.all(Space.screen),
        child: Align(
          alignment: Alignment.topCenter,
          child: GlassCard(child: Text('About', style: AppText.title)),
        ),
      ),
    );
  }
}
