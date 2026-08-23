import 'package:flutter/material.dart';

import 'hockey_game.dart';

void main() {
  runApp(const AiHockeyApp());
}

class AiHockeyApp extends StatelessWidget {
  const AiHockeyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AIホッケー',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF1F6FD6),
      ),
      home: const HockeyGame(),
    );
  }
}
