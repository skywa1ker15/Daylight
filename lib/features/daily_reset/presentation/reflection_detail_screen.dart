// SCAFFOLD: replaced by feature implementation
import 'package:daylight/core/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

class ReflectionDetailScreen extends StatelessWidget {
  const ReflectionDetailScreen({super.key, required this.date});

  /// Local date, `yyyy-MM-dd`.
  final String date;

  @override
  Widget build(BuildContext context) {
    return const DaylightPage(
      title: 'Reflection',
      body: Padding(
        padding: EdgeInsets.all(Space.screen),
        child: Align(
          alignment: Alignment.topCenter,
          child: GlassCard(child: Text('Reflection', style: AppText.title)),
        ),
      ),
    );
  }
}
