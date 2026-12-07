import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'core/app_colors.dart';
import 'core/supabase_config.dart';
import 'models/auth_store.dart';
import 'screens/landing_screen.dart';

class _ParveScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.unknown,
      };
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SupabaseConfig.initialize();
  await AuthStore.loadInitialDataFromSupabase();

  runApp(const ParveApp());
}

class ParveApp extends StatelessWidget {
  const ParveApp({super.key});

  @override
  Widget build(BuildContext context) {
    final poppinsFamily = GoogleFonts.poppins().fontFamily;
    final lightBase = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: const Color(0xFFF7F7F4),
      fontFamily: poppinsFamily,
    );
    final darkBase = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF151715),
      fontFamily: poppinsFamily,
    );

    return ValueListenableBuilder<bool>(
      valueListenable: AppColors.isDarkMode,
      builder: (context, isDark, _) {
        return MaterialApp(
          title: 'PARVE - Tiket Parkir Digital',
          debugShowCheckedModeBanner: false,
          scrollBehavior: _ParveScrollBehavior(),
          themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
          theme: lightBase.copyWith(
            textTheme: GoogleFonts.poppinsTextTheme(lightBase.textTheme),
            primaryTextTheme: GoogleFonts.poppinsTextTheme(
              lightBase.primaryTextTheme,
            ),
          ),
          darkTheme: darkBase.copyWith(
            textTheme: GoogleFonts.poppinsTextTheme(darkBase.textTheme),
            primaryTextTheme: GoogleFonts.poppinsTextTheme(
              darkBase.primaryTextTheme,
            ),
          ),
          home: const LandingScreen(),
        );
      },
    );
  }
}
