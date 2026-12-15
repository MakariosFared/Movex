import 'package:material_ui/material_ui.dart';
import 'package:movex/app.dart';
import 'package:movex/core/di/service_locator.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await configureDependencies();
  runApp(const MovexApp());
}
