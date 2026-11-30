import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_app/phone_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
    DeviceOrientation.portraitUp,
  ]);

  runApp(
    MaterialApp(
      title: 'BarcodeLink Pro',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF176B87),
          surface: const Color(0xFFF7F9FC),
        ),
        useMaterial3: true,
      ),
      home: const PhoneApp(),
    ),
  );
}
