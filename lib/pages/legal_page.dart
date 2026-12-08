import 'package:flutter/material.dart';

class LegalPage extends StatelessWidget {
  final String title;
  final String content;
  const LegalPage({super.key, required this.title, required this.content});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
        child: SelectableText(
          content,
          style: TextStyle(fontSize: 13.5, height: 1.75, color: scheme.onSurface),
        ),
      ),
    );
  }
}
