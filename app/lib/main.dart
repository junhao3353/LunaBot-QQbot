import 'package:flutter/material.dart';

import 'pages/config_page.dart';

void main() {
  runApp(const DdzApp());
}

class DdzApp extends StatelessWidget {
  const DdzApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lunabot',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D32)),
        useMaterial3: true,
      ),
      home: const ConfigPage(),
    );
  }
}
