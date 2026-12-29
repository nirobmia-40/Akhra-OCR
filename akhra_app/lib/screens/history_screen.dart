// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/note.dart';
import '../services/note_store.dart';
import 'result_screen.dart';

class HistoryScreen extends StatefulWidget {
  final bool onlyBookmarked;
  const HistoryScreen({super.key, this.onlyBookmarked = false});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<Note> _notes = [];
  bool _loading = true;
  String _query = '';
  late bool _onlyBookmarked;

  @override
  void initState() {
    super.initState();
    _onlyBookmarked = widget.onlyBookmarked;
    _load();
  }

  Future<void> _load() async {
    final notes = await NoteStore.all();
    if (!mounted) return;
    setState(() {
      _notes = notes;
      _loading = false;
    });
  }

  List<Note> get _filtered {
    final q = _query.toLowerCase();
    return _notes.where((n) {
      if (_onlyBookmarked && !n.bookmarked) return false;
      if (q.isEmpty) return true;
      return n.title.toLowerCase().contains(q) ||
          n.text.toLowerCase().contains(q) ||
          n.subject.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _open(Note note) async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => ResultScreen(note: note)));
    await _load();
  }

  Future<void> _delete(Note note) async {
    await NoteStore.delete(note.id);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Note deleted')));
  }

  String _date(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year}  ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final notes = _filtered;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Note library'),
        actions: [
          IconButton(
            tooltip: _onlyBookmarked ? 'Show all notes' : 'Show bookmarked',
            icon: Icon(_onlyBookmarked ? Icons.star : Icons.star_border),
            onPressed: () => setState(() => _onlyBookmarked = !_onlyBookmarked),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'Search notes…',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : notes.isEmpty
                ? _empty()
                : ListView.separated(
                    itemCount: notes.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) => _tile(notes[i]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _empty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.menu_book_outlined, size: 64, color: Colors.grey),
          const SizedBox(height: 12),
          Text(
            _query.isEmpty && !_onlyBookmarked
                ? 'No notes yet.\nScan a page to create your first note.'
                : 'No matching notes.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _tile(Note note) {
    return Dismissible(
      key: ValueKey(note.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        return await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Delete note?'),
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
            ) ??
            false;
      },
      onDismissed: (_) => _delete(note),
      background: Container(
        color: Colors.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      child: ListTile(
        onTap: () => _open(note),
        leading: CircleAvatar(
          child: Text(
            note.subject.isEmpty ? '?' : note.subject[0].toUpperCase(),
          ),
        ),
        title: Text(
          note.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${note.subject} • ${_date(note.updatedAt)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: note.bookmarked
            ? const Icon(Icons.star, color: Colors.amber)
            : null,
      ),
    );
  }
}
