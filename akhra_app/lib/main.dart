// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'screens/home_screen.dart';

void main() => runApp(const AkhraApp());

class AkhraApp extends StatelessWidget {
  const AkhraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Akhra OCR',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Kalpurush',
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1565C0)),
      ),
      home: const HomeScreen(),
    );
  }
}
