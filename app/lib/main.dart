import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/push_service.dart';
import 'services/settings.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NiaSettings.load();
  runApp(const NiaApp());
  // Start push after the first frame so a missing Firebase config never blocks the app.
  PushService.init();
}

class NiaApp extends StatelessWidget {
  const NiaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nia',
      debugShowCheckedModeBanner: false,
      theme: NiaTheme.light,
      home: NiaSettings.onboarded ? const HomeScreen() : const OnboardingScreen(),
    );
  }
}
