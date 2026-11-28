import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/home_controller.dart';
import 'data/db/database.dart';
import 'data/health/device_health_source.dart';
import 'data/health/health_store.dart';
import 'data/health/health_sync.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final db = AppDatabase();
  final health = HealthSync(source: DeviceHealthSource(), store: HealthStore(db));
  final controller = HomeController(health: health)..refresh();
  runApp(StudyPlannerApp(controller: controller));
}
