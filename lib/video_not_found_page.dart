import 'package:flutter/material.dart';

class VideoNotFoundPage extends StatelessWidget {
  const VideoNotFoundPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Center(child: Text("Diese Aufzeichnung ist nicht verfügbar", style: TextStyle(fontSize: 28))),
        ),
      ),
    );
  }
}
