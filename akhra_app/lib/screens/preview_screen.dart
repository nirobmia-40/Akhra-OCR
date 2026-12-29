// ignore_for_file: deprecated_member_use
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import '../models/note.dart';
import '../services/api_service.dart';
import '../services/note_store.dart';
import 'result_screen.dart';

const List<String> _subjects = [
  'General',
  'Math',
  'Physics',
  'Chemistry',
  'Biology',
  'English',
  'Bangla',
  'ICT',
  'Other',
];

class PreviewScreen extends StatefulWidget {
  final Uint8List imageBytes;
  final String filename;
  const PreviewScreen({
    super.key,
    required this.imageBytes,
    required this.filename,
  });

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  bool _loading = false;
  String _subject = 'General';

  Future<void> _extract() async {
    setState(() => _loading = true);
    try {
      final text = await ApiService.extractText(
        bytes: widget.imageBytes,
        filename: widget.filename,
      );
      final note = Note.create(text: text, subject: _subject);
      await NoteStore.upsert(note);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => ResultScreen(note: note)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Extraction failed'),
          content: SingleChildScrollView(child: Text(e.toString())),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Preview')),
      body: Column(
        children: [
          Expanded(
            child: InteractiveViewer(
              child: Center(child: Image.memory(widget.imageBytes)),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(Icons.label_outline, size: 20),
                      const SizedBox(width: 8),
                      const Text('Subject'),
                      const Spacer(),
                      DropdownButton<String>(
                        value: _subject,
                        underline: const SizedBox.shrink(),
                        items: _subjects
                            .map(
                              (s) => DropdownMenuItem(value: s, child: Text(s)),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _subject = v);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _loading ? null : _extract,
                    icon: _loading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.text_snippet_outlined),
                    label: Text(_loading ? 'Reading…' : 'Extract text'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
