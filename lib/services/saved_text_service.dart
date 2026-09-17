// lib/services/saved_text_service.dart
//
// Local storage for notes the child dictates with the "Speech to Text" tool.
//
// These are kept on the device rather than in Supabase on purpose: a child
// saving a sentence of homework shouldn't need a signed-in session or a
// working connection, and the note is theirs rather than assessment data the
// parent or teacher reports on.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One dictated note.
class SavedNote {
  final String id;
  final String text;
  final DateTime savedAt;

  const SavedNote({
    required this.id,
    required this.text,
    required this.savedAt,
  });

  /// First line, trimmed to something that fits a list row.
  String get title {
    final firstLine = text.trim().split('\n').first.trim();
    if (firstLine.isEmpty) return 'Untitled note';
    return firstLine.length <= 40
        ? firstLine
        : '${firstLine.substring(0, 40).trimRight()}…';
  }

  int get wordCount =>
      text.trim().isEmpty ? 0 : text.trim().split(RegExp(r'\s+')).length;

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'saved_at': savedAt.toIso8601String(),
  };

  static SavedNote? fromJson(Map<String, dynamic> json) {
    final text = json['text'];
    final id = json['id'];
    if (text is! String || id is! String) return null;
    return SavedNote(
      id: id,
      text: text,
      savedAt: DateTime.tryParse(json['saved_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class SavedTextService {
  static const _key = 'stt_saved_notes';

  /// Keeps the list from growing without bound on a shared device. Oldest
  /// notes fall off the end once this many are stored.
  static const _maxNotes = 50;

  /// All saved notes, newest first. Returns an empty list rather than
  /// throwing if storage is unreadable — a broken note list should never
  /// stop the child from dictating.
  static Future<List<SavedNote>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_key) ?? const [];

      final notes = <SavedNote>[];
      for (final entry in raw) {
        try {
          final decoded = jsonDecode(entry);
          if (decoded is! Map<String, dynamic>) continue;
          final note = SavedNote.fromJson(decoded);
          if (note != null) notes.add(note);
        } catch (_) {
          // Skip the one bad entry, keep the rest.
        }
      }

      notes.sort((a, b) => b.savedAt.compareTo(a.savedAt));
      return notes;
    } catch (e) {
      debugPrint('[SavedText] load failed: $e');
      return const [];
    }
  }

  /// Saves [text] as a new note and returns it, or null if it couldn't be
  /// written. Blank text is never saved.
  static Future<SavedNote?> save(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;

    final note = SavedNote(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      text: trimmed,
      savedAt: DateTime.now(),
    );

    try {
      final notes = await load()
        ..insert(0, note);
      await _write(notes);
      return note;
    } catch (e) {
      debugPrint('[SavedText] save failed: $e');
      return null;
    }
  }

  /// Removes the note with [id]. Returns true if storage was updated.
  static Future<bool> delete(String id) async {
    try {
      final notes = await load()
        ..removeWhere((n) => n.id == id);
      await _write(notes);
      return true;
    } catch (e) {
      debugPrint('[SavedText] delete failed: $e');
      return false;
    }
  }

  static Future<void> _write(List<SavedNote> notes) async {
    final prefs = await SharedPreferences.getInstance();
    final capped = notes.take(_maxNotes).toList();
    await prefs.setStringList(
      _key,
      capped.map((n) => jsonEncode(n.toJson())).toList(),
    );
  }
}
