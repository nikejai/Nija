import 'package:flutter/material.dart';

import 'app/app.dart';
import 'infrastructure/services/background_backup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await BackgroundBackupScheduler.initialize();
  runApp(const NijaApp());
}
