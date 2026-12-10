// The smallest app that shows the face. `flutter run` from libs/flutter/example needs a
// pubspec there; this file is also compiled by the package's tests.
import 'package:earthmetrictime_flutter/earthmetrictime_flutter.dart';
import 'package:flutter/widgets.dart';

void main() => runApp(const EmtExampleApp());

class EmtExampleApp extends StatelessWidget {
  const EmtExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = EmtColors.of(MediaQuery.platformBrightnessOf(context));
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: colors.background,
        child: const Padding(padding: EdgeInsets.all(24), child: Center(child: EmtClock())),
      ),
    );
  }
}
