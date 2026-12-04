// SCAFFOLD: replaced by feature implementation
import 'package:daylight/core/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const DaylightPage(
      title: 'Account',
      body: Padding(
        padding: EdgeInsets.all(Space.screen),
        child: Align(
          alignment: Alignment.topCenter,
          child: GlassCard(child: Text('Account', style: AppText.title)),
        ),
      ),
    );
  }
}
