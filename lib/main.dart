import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'theme/app_theme.dart';
import 'services/supabase_service.dart';
import 'screens/auth_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load env (optional if you pass --dart-define)
  await dotenv.load(fileName: 'assets/.env', mergeWith: {
    'SUPABASE_URL': const String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://rmctejdyhstcgzxqccwl.supabase.co'),
    'SUPABASE_ANON_KEY': const String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InJtY3RlamR5aHN0Y2d6eHFjY3dsIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjExNTc5NTksImV4cCI6MjA3NjczMzk1OX0.4NvdWA_pFeLnCp3gGZo5LwG9w9zsltI0SjR9qnqE_T8'),
    'GROQ_API_KEY': const String.fromEnvironment('GROQ_API_KEY', defaultValue: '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'),
  });

  await SupaService.init(
    supabaseUrl: dotenv.env['SUPABASE_URL']!,
    supabaseAnonKey: dotenv.env['SUPABASE_ANON_KEY']!,
  );

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Colombia Map AI',
      theme: AppTheme.theme(),
      home: const AuthGate(),
    );
  }
}
