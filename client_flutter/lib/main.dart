import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/app_state.dart';
import 'screens/auth/force_password_change_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/workspace/app_shell.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState()..bootstrap(),
      child: const VinayTaskManagerApp(),
    ),
  );
}

class VinayTaskManagerApp extends StatelessWidget {
  const VinayTaskManagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeMode = context.select<AppState, ThemeMode>((s) => s.themeMode);

    return MaterialApp(
      title: 'TVE Task Manager',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: AppTheme.lightTheme(),
      darkTheme: AppTheme.darkTheme(),
      home: Consumer<AppState>(
        builder: (context, state, _) {
          if (state.initializing) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          final user = state.currentUser;
          if (user == null) {
            return const LoginScreen();
          }
          if (user.mustChangePassword) {
            return const ForcePasswordChangeScreen();
          }
          return const AppShell();
        },
      ),
    );
  }
}
