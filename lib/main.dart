import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/home_controller.dart';
import 'data/health/device_health_source.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = HomeController(health: DeviceHealthSource())..refresh();
  runApp(StudyPlannerApp(controller: controller));
}
