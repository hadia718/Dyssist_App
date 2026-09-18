// lib/services/reading_time_storage_service.dart
//
// Storage service for "Reading Time" — the free-choice, non-assessment
// reading library (see Reading Time design doc v1).
//
// Schema note: the design doc's SQL adds reading_books / reading_pages /
// reading_page_words / reading_word_taps, and reasons (§6) that tap-for-help
// events don't belong in activity_attempts because that table is built
// around `was_correct`, which has no meaning here. The doc raises but does
// not resolve the mirror-image problem for *sessions*: activity_sessions has
// no column linking a session to a specific book, and forces unused
// score/accuracy_percent/passed columns onto a "session" that this activity
// deliberately has no score, accuracy, or pass/fail for. Reusing it would
// require either faking those values or confirming their nullability live —
// exactly the kind of guess the doc says (§6, re: reading_word_taps) not to
// make twice.
//
// So this service uses one small additional table, `reading_sessions`
// (id, child_id, book_id, started_at, completed_at) — the same
// dedicated-lightweight-table reasoning the doc already applied to
// reading_word_taps, just applied one level up. Its CREATE TABLE + RLS is in
// reading_time_sessions.sql alongside this service. Nothing else in the
// provided schema needed changing.
import 'package:flutter/foundation.dart';
import 'activity_progress_service.dart';
import 'supabase_client.dart';

/// One page/panel within a book, with its tappable words resolved.
class ReadingPage {
  final String id;
  final int pageNumber;
  final String? imageUrl;
  final List<ReadingPageWord> words;

  const ReadingPage({
    required this.id,
    required this.pageNumber,
    required this.imageUrl,
    required this.words,
  });
}

/// One word placed on a page — carries what tap-for-help needs.
class ReadingPageWord {
  final String wordId;
  final String wordText;
  final String? audioNormalUrl;
  final double? positionX; // normalized 0..1, null if not yet tagged
  final double? positionY;
  final int readingOrder;

  const ReadingPageWord({
    required this.wordId,
    required this.wordText,
    required this.audioNormalUrl,
    required this.positionX,
    required this.positionY,
    required this.readingOrder,
  });
}

class ReadingBook {
  final String id;
  final String title;
  final String genre;
  final int levelNumber;
  final String? coverImageUrl;

  const ReadingBook({
    required this.id,
    required this.title,
    required this.genre,
    required this.levelNumber,
    required this.coverImageUrl,
  });
}

class ReadingTimeStorageService {
  static const String activityCode = 'reading_time';

  static Future<String?> getActivityId() {
    return ActivityProgressService.getActivityId(activityCode);
  }

  /// The reading level to default the shelf to — content matching, not
  /// gating (design doc §4). There's no assessed level *for Reading Time
  /// itself* (it has no pass/fail, so activity_progress is never written
  /// for it). Sound Smash is the best available proxy for "whatever level
  /// the child is currently working at" already in this codebase; the shelf
  /// still lets the child freely pick any of the 3 levels regardless.
  static Future<int> getDefaultLevel({required String? childId}) async {
    final level = await ActivityProgressService.getUnlockedLevel(
      childId: childId,
      activityCode: 'sound_smash',
    );
    if (level < 1) return 1;
    if (level > 3) return 3;
    return level;
  }

  /// Fetches every book at a given level (optionally filtered to one
  /// genre). Genre chips on the shelf are derived from this list client-side
  /// rather than queried separately.
  static Future<List<ReadingBook>> fetchBooks({
    required int levelNumber,
    String? genre,
  }) async {
    try {
      var query = supabase
          .from('reading_books')
          .select('id, title, genre, level_number, cover_image_url')
          .eq('level_number', levelNumber);
      if (genre != null && genre.isNotEmpty && genre != 'All') {
        query = query.eq('genre', genre);
      }
      final response = await query.order('title');
      return (response as List)
          .cast<Map<String, dynamic>>()
          .map((b) => ReadingBook(
        id: b['id'].toString(),
        title: b['title']?.toString() ?? '',
        genre: b['genre']?.toString() ?? '',
        levelNumber: (b['level_number'] as num?)?.toInt() ?? levelNumber,
        coverImageUrl: b['cover_image_url']?.toString(),
      ))
          .toList();
    } catch (e) {
      debugPrint('Error fetching Reading Time books: $e');
      return [];
    }
  }

  /// Fetches every page of a book, in order, with each page's tappable
  /// words resolved (joined through reading_page_words -> words).
  static Future<List<ReadingPage>> fetchPages(String bookId) async {
    try {
      final response = await supabase
          .from('reading_pages')
          .select(
        'id, page_number, image_url, '
            'reading_page_words(word_id, position_x, position_y, reading_order, '
            'words(word_text, audio_normal_url))',
      )
          .eq('book_id', bookId)
          .order('page_number');

      final rows = (response as List).cast<Map<String, dynamic>>();
      final pages = rows.map((p) {
        final wordsRaw = (p['reading_page_words'] as List?) ?? [];
        final words = wordsRaw.map((w) {
          final word = (w['words'] as Map<String, dynamic>?) ?? {};
          return ReadingPageWord(
            wordId: w['word_id']?.toString() ?? '',
            wordText: word['word_text']?.toString() ?? '',
            audioNormalUrl: word['audio_normal_url']?.toString(),
            positionX: (w['position_x'] as num?)?.toDouble(),
            positionY: (w['position_y'] as num?)?.toDouble(),
            readingOrder: (w['reading_order'] as num?)?.toInt() ?? 0,
          );
        }).toList()
          ..sort((a, b) => a.readingOrder.compareTo(b.readingOrder));

        return ReadingPage(
          id: p['id'].toString(),
          pageNumber: (p['page_number'] as num?)?.toInt() ?? 0,
          imageUrl: p['image_url']?.toString(),
          words: words,
        );
      }).toList()
        ..sort((a, b) => a.pageNumber.compareTo(b.pageNumber));

      return pages;
    } catch (e) {
      debugPrint('Error fetching Reading Time pages for book $bookId: $e');
      return [];
    }
  }

  /// Starts a reading_sessions row when a child opens a book. Never blocks
  /// or fails the reading experience — a null sessionId just means tap
  /// logging and shelf "read" state are skipped for this sitting.
  static Future<String?> startSession({
    required String? childId,
    required String bookId,
  }) async {
    if (childId == null || childId.isEmpty) return null;
    try {
      final response = await supabase
          .from('reading_sessions')
          .insert({
        'child_id': childId,
        'book_id': bookId,
        'started_at': DateTime.now().toIso8601String(),
      })
          .select('id')
          .single();
      return response['id'] as String?;
    } catch (e) {
      debugPrint('Error starting Reading Time session: $e');
      return null;
    }
  }

  /// Marks a reading_sessions row complete — this, not a score, is what
  /// fills in the child's personal bookshelf.
  static Future<void> completeSession(String? sessionId) async {
    if (sessionId == null) return;
    try {
      await supabase.from('reading_sessions').update({
        'completed_at': DateTime.now().toIso8601String(),
      }).eq('id', sessionId);
    } catch (e) {
      debugPrint('Error completing Reading Time session: $e');
    }
  }

  /// Logs a tap-for-help event. Fire-and-forget by design (§6 of the design
  /// doc: this is a quiet backend signal, never shown to the child, so a
  /// failed log must never interrupt reading).
  static void logWordTap({
    required String? childId,
    required String wordId,
    required String bookId,
  }) {
    if (childId == null || childId.isEmpty) return;
    () async {
      try {
        await supabase.from('reading_word_taps').insert({
          'child_id': childId,
          'word_id': wordId,
          'book_id': bookId,
          'tapped_at': DateTime.now().toIso8601String(),
        });
      } catch (e) {
        debugPrint('Error logging Reading Time word tap: $e');
      }
    }();
  }

  /// Returns the set of book_ids the child has finished at least once —
  /// this is the entire "private bookshelf" data source (design doc §3).
  /// Deliberately no counts, dates, or streaks surfaced — just membership.
  static Future<Set<String>> fetchFinishedBookIds(String? childId) async {
    if (childId == null || childId.isEmpty) return {};
    try {
      final response = await supabase
          .from('reading_sessions')
          .select('book_id')
          .eq('child_id', childId)
          .not('completed_at', 'is', null);
      return (response as List)
          .map((r) => r['book_id']?.toString())
          .whereType<String>()
          .toSet();
    } catch (e) {
      debugPrint('Error fetching Reading Time finished books: $e');
      return {};
    }
  }
}