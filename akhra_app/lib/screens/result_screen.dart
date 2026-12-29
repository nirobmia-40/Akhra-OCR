// ignore_for_file: deprecated_member_use
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../models/note.dart';
import '../services/note_store.dart';
import '../services/pdf_service.dart';
import '../widgets/markdown_math.dart';

const List<String> kSubjects = [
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

const List<MapEntry<String, String>> _colors = [
  MapEntry('Red', '#E53935'),
  MapEntry('Blue', '#1E88E5'),
  MapEntry('Green', '#43A047'),
  MapEntry('Orange', '#FB8C00'),
  MapEntry('Purple', '#8E24AA'),
];

class ResultScreen extends StatefulWidget {
  final Note note;
  const ResultScreen({super.key, required this.note});

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  late Note _note;
  late TextEditingController _titleCtrl;
  late TextEditingController _textCtrl;
  final GlobalKey _previewKey = GlobalKey();
  bool _editing = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _note = widget.note;
    _titleCtrl = TextEditingController(text: _note.title);
    _textCtrl = TextEditingController(text: _note.text);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _save({bool leaveEditing = true}) async {
    _note.title = _titleCtrl.text.trim().isEmpty
        ? Note.create(text: _textCtrl.text).title
        : Note.cleanStoredTitle(_titleCtrl.text.trim());
    _note.text = _textCtrl.text;
    await NoteStore.upsert(_note);
    if (!mounted) return;
    if (leaveEditing) setState(() => _editing = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Saved')));
  }

  Future<void> _toggleBookmark() async {
    setState(() => _note.bookmarked = !_note.bookmarked);
    await NoteStore.upsert(_note);
  }

  void _insert(String left, String right) {
    final sel = _textCtrl.selection;
    final text = _textCtrl.text;
    if (!sel.isValid) {
      final pos = text.length;
      _textCtrl.value = TextEditingValue(
        text: '$text$left$right',
        selection: TextSelection.collapsed(offset: pos + left.length),
      );
      return;
    }
    final start = sel.start;
    final end = sel.end;
    final selected = text.substring(start, end);
    final newText = text.replaceRange(start, end, '$left$selected$right');
    _textCtrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: start + left.length + selected.length,
      ),
    );
  }

  void _prefixLines(String prefix) {
    final sel = _textCtrl.selection;
    final text = _textCtrl.text;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final lineStart = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
    var lineEnd = text.indexOf('\n', end);
    if (lineEnd == -1) lineEnd = text.length;
    final block = text.substring(lineStart, lineEnd);
    final prefixed = block.split('\n').map((l) => '$prefix$l').join('\n');
    final newText = text.replaceRange(lineStart, lineEnd, prefixed);
    _textCtrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: lineStart + prefixed.length),
    );
  }

  void _blockquoteSelection({String? header}) {
    final sel = _textCtrl.selection;
    final text = _textCtrl.text;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final lineStart = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
    var lineEnd = text.indexOf('\n', end);
    if (lineEnd == -1) lineEnd = text.length;
    final block = text.substring(lineStart, lineEnd);
    final quoted = block.split('\n').map((l) => '> $l').join('\n');
    final prefix = header == null ? '' : '$header\n';
    final replacement = '$prefix$quoted\n';
    final newText = text.replaceRange(lineStart, lineEnd, replacement);
    _textCtrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: lineStart + replacement.length,
      ),
    );
  }

  Future<void> _share() async {
    if (_editing) await _save(leaveEditing: false);
    final text = '${_note.title}\n\n${_note.bodyWithoutTitle}';
    await SharePlus.instance.share(
      ShareParams(text: text, subject: _note.title),
    );
  }

  Future<void> _exportPdf() async {
    if (_editing) await _save(leaveEditing: false);
    setState(() => _busy = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final safe = _note.title
          .replaceAll(RegExp(r'[^\w\u0980-\u09FF ]'), '')
          .trim();
      await PdfService.exportBoundary(
        _previewKey,
        filename: '${safe.isEmpty ? 'note' : safe}.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('PDF failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPdf() async {
    try {
      final result = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      final path = result?.path;
      if (path == null) return;
      await OpenFilex.open(path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not open PDF: $e')));
      }
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete note?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await NoteStore.delete(_note.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Edit note' : 'Note'),
        actions: [
          IconButton(
            tooltip: _note.bookmarked ? 'Remove bookmark' : 'Bookmark',
            icon: Icon(
              _note.bookmarked ? Icons.star : Icons.star_border,
              color: _note.bookmarked ? Colors.amber : null,
            ),
            onPressed: _toggleBookmark,
          ),
          IconButton(
            tooltip: _editing ? 'Preview' : 'Edit',
            icon: Icon(_editing ? Icons.visibility : Icons.edit_outlined),
            onPressed: () {
              if (_editing) {
                _save();
              } else {
                setState(() => _editing = true);
              }
            },
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              switch (value) {
                case 'share':
                  _share();
                  break;
                case 'pdf':
                  _exportPdf();
                  break;
                case 'open':
                  _openPdf();
                  break;
                case 'delete':
                  _delete();
                  break;
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'share', child: Text('Share text')),
              PopupMenuItem(value: 'pdf', child: Text('Export as PDF')),
              PopupMenuItem(value: 'open', child: Text('Open a PDF file')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'delete', child: Text('Delete note')),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          _editing ? _buildEditor(context) : _buildPreview(context),
          if (_busy) const LinearProgressIndicator(minHeight: 3),
        ],
      ),
    );
  }

  Widget _buildPreview(BuildContext context) {
    return Column(
      children: [
        _subjectBar(),
        Expanded(
          child: SingleChildScrollView(
            child: RepaintBoundary(
              key: _previewKey,
              child: Container(
                width: double.infinity,
                color: Colors.white,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _note.title,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    MarkdownMath(data: _note.bodyWithoutTitle),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _subjectBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          const Icon(Icons.label_outline, size: 18),
          const SizedBox(width: 8),
          DropdownButton<String>(
            value: kSubjects.contains(_note.subject) ? _note.subject : 'Other',
            underline: const SizedBox.shrink(),
            items: kSubjects
                .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                .toList(),
            onChanged: (v) async {
              if (v == null) return;
              setState(() => _note.subject = v);
              await NoteStore.upsert(_note);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildEditor(BuildContext context) {
    final mono = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(fontFamily: 'monospace', height: 1.5);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(
              labelText: 'Title',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextField(
              controller: _textCtrl,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              style: mono,
              decoration: const InputDecoration(
                labelText: 'Markdown + LaTeX',
                border: OutlineInputBorder(),
                hintText:
                    'Write notes. Use **bold**, *italic*, ++underline++, '
                    '<c:#E53935>color</c>, \$x^2\$, \$\$\\frac{a}{b}\$\$, > quote',
              ),
            ),
          ),
        ),
        _toolbar(context),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Save changes'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _toolbar(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        children: [
          _toolButton(Icons.format_bold, 'Bold', () => _insert('**', '**')),
          _toolButton(Icons.format_italic, 'Italic', () => _insert('*', '*')),
          _toolButton(
            Icons.format_underline,
            'Underline',
            () => _insert('++', '++'),
          ),
          _toolButton(
            Icons.functions,
            'Inline math',
            () => _insert(r'$', r'$'),
          ),
          _toolButton(
            Icons.data_object,
            'Display math',
            () => _insert('\n\$\$\n', '\n\$\$\n'),
          ),
          _toolButton(
            Icons.format_quote,
            'Quote',
            () => _blockquoteSelection(),
          ),
          _toolButton(
            Icons.sticky_note_2_outlined,
            'Callout box',
            () => _blockquoteSelection(header: '> **📌 Important:**'),
          ),
          _toolButton(Icons.title, 'Heading', () => _prefixLines('# ')),
          _toolButton(
            Icons.format_list_bulleted,
            'Bullet',
            () => _prefixLines('- '),
          ),
          PopupMenuButton<String>(
            tooltip: 'Text color',
            icon: const Icon(Icons.palette_outlined),
            onSelected: (hex) => _insert('<c:$hex>', '</c>'),
            itemBuilder: (_) => _colors
                .map(
                  (c) => PopupMenuItem(
                    value: c.value,
                    child: Row(
                      children: [
                        Container(
                          width: 18,
                          height: 18,
                          color: _hexColor(c.value),
                        ),
                        const SizedBox(width: 10),
                        Text(c.key),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _toolButton(IconData icon, String tooltip, VoidCallback onTap) {
    return IconButton(tooltip: tooltip, icon: Icon(icon), onPressed: onTap);
  }

  Color _hexColor(String hex) {
    final value = int.tryParse('FF${hex.replaceFirst('#', '')}', radix: 16);
    return value == null ? Colors.black : Color(value);
  }
}
