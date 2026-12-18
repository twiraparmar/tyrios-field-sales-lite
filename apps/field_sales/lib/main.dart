import 'package:flutter/widgets.dart';

import 'app/app.dart';
import 'app/di/app_dependencies.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dependencies = await AppDependencies.initialize();
  runApp(FieldSalesApp(controller: dependencies.sessionViewModel));
}
