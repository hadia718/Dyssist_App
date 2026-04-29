import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';
import 'app_router.dart';
import 'theme/app_theme.dart';
import 'providers/font_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: 'assets/.env');

  await Supabase.initialize(
    url: dotenv.env['SUPABASE_URL']!,
    anonKey: dotenv.env['SUPABASE_ANON_KEY']!,
  );

  runApp(
    ChangeNotifierProvider(
      create: (_) => FontProvider(),
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const DyssistApp();
  }
}

class DyssistApp extends StatelessWidget {
  const DyssistApp({super.key});

  @override
  Widget build(BuildContext context) {
    final fontFamily = context.watch<FontProvider>().fontFamily;
    return MaterialApp(
      title: 'Dyssist',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.getLight(fontFamily: fontFamily),
      darkTheme: AppTheme.getDark(fontFamily: fontFamily),
      themeMode: ThemeMode.light,
      initialRoute: AppRoutes.ftue,
      onGenerateRoute: AppRouter.generateRoute,
    );
  }
}