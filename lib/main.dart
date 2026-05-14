import 'package:flutter/material.dart';
import 'bowling_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RcBowlingApp());
}

class RcBowlingApp extends StatelessWidget {
  const RcBowlingApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RC Bowling',
      theme: ThemeData.dark(),
      home: const BowlingPage(),
      debugShowCheckedModeBanner: false,
    );
  }
}
