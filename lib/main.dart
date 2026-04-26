import 'package:flutter/material.dart';
import 'app_router.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DyssistApp());
}

class DyssistApp extends StatelessWidget {
  const DyssistApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dyssist',
      debugShowCheckedModeBanner: false,

      // Theme
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.light,

      // Navigation
      initialRoute: AppRoutes.ftue,
      onGenerateRoute: AppRouter.generateRoute,
    );
  }
}