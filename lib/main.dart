import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/home_screen.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(AppTheme.lightSystemUiOverlayStyle);
  runApp(const IngredientLensApp());
}

class IngredientLensApp extends StatelessWidget {
  const IngredientLensApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '配料镜',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(),
      home: const HomeScreen(),
    );
  }
}
