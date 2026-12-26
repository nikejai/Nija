import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app/app.dart';
import 'infrastructure/services/background_backup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Fonts ship in assets/fonts; the app must not contact Google to fetch them.
  GoogleFonts.config.allowRuntimeFetching = false;
  await BackgroundBackupScheduler.initialize();
  runApp(const NijaApp());
}
