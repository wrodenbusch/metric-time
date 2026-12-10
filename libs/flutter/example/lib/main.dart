// The smallest app that shows the face: `flutter create . && flutter run` in this
// directory adds the platform folders and runs it. The package's tests also build it.
import 'package:earthmetrictime_flutter/earthmetrictime_flutter.dart';
import 'package:flutter/widgets.dart';

void main() => runApp(const EmtExampleApp());

class EmtExampleApp extends StatelessWidget {
  const EmtExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = EmtColors.resolve(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: colors.background,
        child: const Padding(padding: EdgeInsets.all(24), child: Center(child: EmtClock())),
      ),
    );
  }
}
