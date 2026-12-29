import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/note.dart';

/// Local, cross-platform note storage (JSON in shared_preferences).
/// Good enough for V1.1; can migrate to SQLite in V2.
class NoteStore {
  static const _key = 'notes_v1';

  static Future<List<Note>> all() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final notes = list
          .map((e) => Note.fromJson(e as Map<String, dynamic>))
          .toList();
      notes.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return notes;
    } catch (_) {
      return [];
    }
  }

  static Future<void> _write(List<Note> notes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(notes.map((n) => n.toJson()).toList()),
    );
  }

  static Future<void> upsert(Note note) async {
    final notes = await all();
    final index = notes.indexWhere((n) => n.id == note.id);
    note.updatedAt = DateTime.now();
    if (index == -1) {
      notes.add(note);
    } else {
      notes[index] = note;
    }
    await _write(notes);
  }

  static Future<void> delete(String id) async {
    final notes = await all();
    notes.removeWhere((n) => n.id == id);
    await _write(notes);
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
