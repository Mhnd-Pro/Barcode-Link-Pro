import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:desktop_app/desktop_app.dart';
import 'package:phone_app/phone_app.dart';

void main() {
  runApp(const BarcodeLinkApp());
}

class BarcodeLinkApp extends StatelessWidget {
  const BarcodeLinkApp({super.key});

  @override
  Widget build(BuildContext context) {
    final isDesktop = switch (defaultTargetPlatform) {
      TargetPlatform.windows ||
      TargetPlatform.macOS ||
      TargetPlatform.linux => true,
      _ => false,
    };

    return MaterialApp(
      title: 'Barcode Link',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF176B87),
          surface: const Color(0xFFF7F9FC),
        ),
        useMaterial3: true,
      ),
      home: isDesktop ? const DesktopApp() : const PhoneApp(),
    );
  }
}
