import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/app_palette.dart';
import 'core/app_theme.dart';
import 'screens/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Screens draw under the status and navigation bars.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const ImageToPdfApp());
}

class ImageToPdfApp extends StatelessWidget {
  const ImageToPdfApp({super.key});

  static final _light = AppTheme.glass(AppPalette.light);
  static final _dark = AppTheme.glass(AppPalette.dark);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Image to PDF',
      debugShowCheckedModeBanner: false,
      theme: _light,
      darkTheme: _dark,
      themeMode: ThemeMode.system,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.systemBars(AppPalette.of(context)),
        child: child ?? const SizedBox.shrink(),
      ),
      home: const HomeScreen(),
    );
  }
}
