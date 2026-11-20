// lib/services/reading_time_storage_service.dart
//
// Storage service for "Reading Time" — the free-choice, unscored reading
// library.
//
// SCHEMA THIS IS WRITTEN AGAINST (the real one — no reading_* tables):
//
//   Book  = a `words` row, content_type = 'book'
//             image_url     -> cover art
//             word_sequence -> ordered page ids (comic) OR word ids (plain)
//             word_text     -> title (comic) OR the whole story text (plain)
//   Page  = a `words` row, content_type = 'page'   (comic books only)
//             word_text     -> the caption, with punctuation
//             image_url     -> that page's illustration
//             word_sequence -> the caption's individual word ids
//   Level + genre live on `activity_words`:
//             activity_id   -> the 'reading_time' activity
//             level_number  -> 1 | 2 | 3
//             skill_tag     -> genre
//
// Both book shapes are supported by the same code path: a book is "paged"
// if its word_sequence resolves to content_type='page' rows, and "single
// page" if it resolves to plain words. Nothing needs to declare which it is.
//
// Sessions reuse activity_sessions + activity_attempts (word_id = the
// book's own id, skill_tag = 'book_completed'). No dedicated table.
//
// There is no tap logging — reading_word_taps was cut, and tap-for-help
// works fully without it.
import 'package:flutter/foundation.dart';

import 'activity_progress_service.dart';
import 'supabase_client.dart';
import 'activity_run_log.dart';

/// A book as the shelf needs it. [id] is the `words` row id.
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

/// One token of displayed text. [display] keeps the caption's real
/// punctuation; [wordId] / [audioUrl] are null for tokens that couldn't be
/// matched to a word row, which simply renders them as plain, untappable
/// text rather than a broken tap target.
class ReadingToken {
  final String display;
  final String? wordId;
  final String? audioUrl;

  const ReadingToken({
    required this.display,
    this.wordId,
    this.audioUrl,
  });

  bool get isTappable => wordId != null;
}

/// One readable page. A plain-text book produces exactly one of these,
/// carrying the whole story and the cover as its image.
class ReadingPage {
  final String id;
  final String? imageUrl;
  final List<ReadingToken> tokens;

  const ReadingPage({
    required this.id,
    required this.imageUrl,
    required this.tokens,
  });
}

/// Everything the reader screen needs for one book.
class ReadingBookContent {
  final List<ReadingPage> pages;

  /// True when the book was built from `content_type='page'` rows, i.e. an
  /// illustrated comic. False for a single-page plain-text story — the
  /// reader uses this only to pick the right layout.
  final bool isComic;

  const ReadingBookContent({required this.pages, required this.isComic});

  bool get isEmpty => pages.isEmpty;
}

class ReadingTimeStorageService {
  static const String activityCode = 'reading_time';

  static Future<String?> getActivityId() =>
      ActivityProgressService.getActivityId(activityCode);

  // ───────────────────────────────────────────────────────────────────
  //  SHELF
  // ───────────────────────────────────────────────────────────────────

  /// The level the shelf opens at. Content matching, not gating — the shelf
  /// still lets the child pick any level freely. Reading Time never writes
  /// activity_progress (nothing to pass), so Sound Smash is used as the
  /// "level this child is currently working at" signal.
  static Future<int> getDefaultLevel({required String? childId}) async {
    final level = await ActivityProgressService.getUnlockedLevel(
      childId: childId,
      activityCode: 'sound_smash',
    );
    return level.clamp(1, 3);
  }

  /// Every book registered at [levelNumber], via activity_words.
  static Future<List<ReadingBook>> fetchBooks({required int levelNumber}) async {
    try {
      final activityId = await getActivityId();
      if (activityId == null) {
        debugPrint('Reading Time: no activities row with code=$activityCode');
        return [];
      }

      final response = await supabase
          .from('activity_words')
          .select(
        'level_number, skill_tag, position, '
            'words!inner(id, word_text, image_url, content_type)',
      )
          .eq('activity_id', activityId)
          .eq('level_number', levelNumber)
          .eq('words.content_type', 'book');

      final rows = (response as List).cast<Map<String, dynamic>>();

      final books = rows.map((row) {
        final w = (row['words'] as Map<String, dynamic>?) ?? {};
        return ReadingBook(
          id: w['id']?.toString() ?? '',
          title: _deriveTitle(w['word_text']?.toString() ?? ''),
          genre: _prettyGenre(row['skill_tag']?.toString() ?? ''),
          levelNumber: (row['level_number'] as num?)?.toInt() ?? levelNumber,
          coverImageUrl: _resolveImageUrl(w['image_url']?.toString()),
        );
      }).where((b) => b.id.isNotEmpty).toList();

      books.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      return books;
    } catch (e) {
      debugPrint('Error fetching Reading Time books: $e');
      return [];
    }
  }

  // ───────────────────────────────────────────────────────────────────
  //  BOOK CONTENT
  // ───────────────────────────────────────────────────────────────────

  /// Resolves a book into readable pages.
  ///
  /// One round-trip fetches the book row, a second fetches every row its
  /// word_sequence references (pages for a comic, words for a plain story),
  /// and a third — comics only — fetches the caption words for all pages at
  /// once. Three queries total regardless of book length; no per-page or
  /// per-word fetching.
  static Future<ReadingBookContent> fetchBookContent(String bookId) async {
    try {
      final bookRow = await supabase
          .from('words')
          .select('id, word_text, image_url, word_sequence, content_type')
          .eq('id', bookId)
          .maybeSingle();

      if (bookRow == null) {
        debugPrint('Reading Time: book $bookId not found');
        return const ReadingBookContent(pages: [], isComic: false);
      }

      final coverUrl = _resolveImageUrl(bookRow['image_url']?.toString());
      final sequence = _idList(bookRow['word_sequence']);
      if (sequence.isEmpty) {
        return const ReadingBookContent(pages: [], isComic: false);
      }

      // What the sequence points at decides the book's shape.
      final childRows = await supabase
          .from('words')
          .select('id, word_text, image_url, word_sequence, content_type, '
          'audio_normal_url')
          .inFilter('id', sequence.toSet().toList());

      final byId = {
        for (final r in (childRows as List).cast<Map<String, dynamic>>())
          r['id'].toString(): r,
      };

      // Reorder to the sequence — `in` does not preserve array order, and a
      // sequence may legitimately repeat an id (e.g. "the" twice).
      final ordered = sequence
          .map((id) => byId[id])
          .whereType<Map<String, dynamic>>()
          .toList();
      if (ordered.isEmpty) {
        return const ReadingBookContent(pages: [], isComic: false);
      }

      final isComic = ordered.first['content_type']?.toString() == 'page';

      if (!isComic) {
        // Plain-text book: the whole story is the book row's own text, and
        // the sequence is its individual words.
        final page = ReadingPage(
          id: bookId,
          imageUrl: coverUrl,
          tokens: _buildTokens(
            text: bookRow['word_text']?.toString() ?? '',
            wordRows: ordered,
          ),
        );
        return ReadingBookContent(pages: [page], isComic: false);
      }

      // Comic: fetch every caption word for every page in one query.
      final captionIds = <String>{};
      for (final p in ordered) {
        captionIds.addAll(_idList(p['word_sequence']));
      }

      Map<String, Map<String, dynamic>> captionById = {};
      if (captionIds.isNotEmpty) {
        final captionRows = await supabase
            .from('words')
            .select('id, word_text, audio_normal_url')
            .inFilter('id', captionIds.toList());
        captionById = {
          for (final r in (captionRows as List).cast<Map<String, dynamic>>())
            r['id'].toString(): r,
        };
      }

      final pages = ordered.map((p) {
        final pageWordIds = _idList(p['word_sequence']);
        final wordRows = pageWordIds
            .map((id) => captionById[id])
            .whereType<Map<String, dynamic>>()
            .toList();
        return ReadingPage(
          id: p['id'].toString(),
          imageUrl: _resolveImageUrl(p['image_url']?.toString()),
          tokens: _buildTokens(
            text: p['word_text']?.toString() ?? '',
            wordRows: wordRows,
          ),
        );
      }).toList();

      return ReadingBookContent(pages: pages, isComic: true);
    } catch (e) {
      debugPrint('Error fetching Reading Time book $bookId: $e');
      return const ReadingBookContent(pages: [], isComic: false);
    }
  }

  // ───────────────────────────────────────────────────────────────────
  //  SESSIONS  (activity_sessions + activity_attempts)
  // ───────────────────────────────────────────────────────────────────

  /// Opens an activity_sessions row when a child opens a book.
  ///
  /// score / accuracy_percent / passed nullability is still unverified, so
  /// this inserts lean first and, only if that is rejected, retries once
  /// with harmless placeholders. Reading Time never reads those columns
  /// back, so their values are meaningless either way — this just means the
  /// app works correctly whichever the constraint turns out to be, without
  /// writing placeholder data when it isn't needed.
  ///
  /// Never throws and never blocks reading: a null session id only means
  /// this sitting won't be recorded on the bookshelf.
  static Future<String?> startSession({
    required String? childId,
    required int levelNumber,
  }) async {
    if (childId == null || childId.isEmpty) return null;

    final activityId = await getActivityId();
    if (activityId == null) return null;

    final base = <String, dynamic>{
      'child_id': childId,
      'activity_id': activityId,
      'level_number': levelNumber,
      'started_at': DateTime.now().toUtc().toIso8601String(),
      'total_rounds': 1,
    };

    try {
      final response = await supabase
          .from('activity_sessions')
          .insert(base)
          .select('id')
          .single();
      final startedId = response['id']?.toString();
      ActivityRunLog.start(startedId);
      return startedId;
    } catch (e) {
      debugPrint('Reading Time: lean session insert failed ($e) — retrying '
          'with placeholders for NOT NULL score columns');
      try {
        final response = await supabase
            .from('activity_sessions')
            .insert({
          ...base,
          'correct_count': 1,
          'score': 0,
          'accuracy_percent': 100,
          'passed': true,
        })
            .select('id')
            .single();
        final startedId = response['id']?.toString();
        ActivityRunLog.start(startedId);
        return startedId;
      } catch (e2) {
        debugPrint('Error starting Reading Time session: $e2');
        return null;
      }
    }
  }

  /// Closes the session and records the completed book as a single attempt
  /// row — word_id is what the bookshelf reads back.
  static Future<void> completeSession({
    required String? sessionId,
    required String bookId,
    required String bookTitle,
  }) async {
    if (sessionId == null || sessionId.isEmpty) return;

    try {
      await supabase.from('activity_sessions').update({
        'completed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', sessionId);
    } catch (e) {
      debugPrint('Error completing Reading Time session: $e');
    }

    final attempt = <String, dynamic>{
      'session_id': sessionId,
      'word_id': bookId,
      'was_correct': true, // nothing to get wrong in free reading
      // Finishing a book is an event, not a teachable skill. Storing null
      // keeps it out of the Recommendation Engine's ranking, where it would
      // otherwise sit at a permanent 100% and crowd out real skills.
      'skill_tag': null,
      'target_text': bookTitle,
      'attempted_at': DateTime.now().toUtc().toIso8601String(),
    };

    ActivityRunLog.attempt(sessionId,
        target: bookTitle, answer: '', correct: true);
    try {
      await supabase.from('activity_attempts').insert(attempt);
    } catch (e) {
      debugPrint('Reading Time: lean attempt insert failed ($e) — retrying '
          'with placeholders');
      try {
        await supabase.from('activity_attempts').insert({
          ...attempt,
          'selected_answer': '',
          'response_time_ms': 0,
        });
      } catch (e2) {
        debugPrint('Error recording Reading Time completion: $e2');
      }
    }
  }

  /// Book ids this child has finished at least once — the whole data source
  /// for the personal bookshelf. Membership only: no counts, dates, or
  /// streaks, by design.
  ///
  /// Scoped by activity rather than by `skill_tag`: finishing a book is an
  /// event, not a teachable skill, so that column is now null here (see
  /// [completeSession]). Every attempt in a Reading Time session is a book
  /// completion, so the activity filter is exactly as selective.
  static Future<Set<String>> fetchFinishedBookIds(String? childId) async {
    if (childId == null || childId.isEmpty) return {};

    try {
      final activityId = await getActivityId();
      if (activityId == null) return {};

      final response = await supabase
          .from('activity_attempts')
          .select('word_id, activity_sessions!inner(child_id, activity_id)')
          .not('word_id', 'is', null)
          .eq('activity_sessions.child_id', childId)
          .eq('activity_sessions.activity_id', activityId);

      return (response as List)
          .map((r) => (r as Map<String, dynamic>)['word_id']?.toString())
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .toSet();
    } catch (e) {
      debugPrint('Error fetching Reading Time bookshelf: $e');
      return {};
    }
  }

  // ───────────────────────────────────────────────────────────────────
  //  HELPERS
  // ───────────────────────────────────────────────────────────────────

  /// Aligns display text with word rows so each token keeps its real
  /// punctuation while still carrying the right audio.
  ///
  /// Whitespace tokens are matched to [wordRows] positionally, which holds
  /// for correctly entered content. If the counts disagree (a caption with
  /// a hyphenated word, say), it falls back to matching each token to the
  /// first unused row whose word_text matches once punctuation and case are
  /// stripped. Anything still unmatched renders as plain text — visibly not
  /// tappable — rather than as a tap target that plays nothing.
  static List<ReadingToken> _buildTokens({
    required String text,
    required List<Map<String, dynamic>> wordRows,
  }) {
    final displayTokens = text
        .split(RegExp(r'\s+'))
        .where((t) => t.trim().isNotEmpty)
        .toList();

    // No text to show: fall back to the word rows themselves, so a book
    // with an empty caption still renders something readable.
    if (displayTokens.isEmpty) {
      return wordRows
          .map((r) => ReadingToken(
        display: r['word_text']?.toString() ?? '',
        wordId: r['id']?.toString(),
        audioUrl: _nullIfBlank(r['audio_normal_url']?.toString()),
      ))
          .where((t) => t.display.isNotEmpty)
          .toList();
    }

    final positional = displayTokens.length == wordRows.length;
    final used = List<bool>.filled(wordRows.length, false);

    return List<ReadingToken>.generate(displayTokens.length, (i) {
      final display = displayTokens[i];

      if (positional) {
        final row = wordRows[i];
        return ReadingToken(
          display: display,
          wordId: row['id']?.toString(),
          audioUrl: _nullIfBlank(row['audio_normal_url']?.toString()),
        );
      }

      final key = _normalize(display);
      for (var j = 0; j < wordRows.length; j++) {
        if (used[j]) continue;
        if (_normalize(wordRows[j]['word_text']?.toString() ?? '') == key) {
          used[j] = true;
          return ReadingToken(
            display: display,
            wordId: wordRows[j]['id']?.toString(),
            audioUrl:
            _nullIfBlank(wordRows[j]['audio_normal_url']?.toString()),
          );
        }
      }
      return ReadingToken(display: display);
    });
  }

  static String _normalize(String s) =>
      s.toLowerCase().replaceAll(RegExp(r"[^a-z0-9']"), '');

  /// Book rows carry a trailing "(book)" marker by convention; a plain-text
  /// book's word_text is the story itself, so its first few words stand in
  /// as a title. Flagged in the handoff notes as worth tidying in the data.
  static String _deriveTitle(String raw) {
    var text = raw.trim();
    text = text.replaceAll(RegExp(r'\s*\((book|story)\)\s*$', caseSensitive: false), '');
    if (text.length <= 48) return text;

    final firstLine = text.split('\n').first.trim();
    if (firstLine.isNotEmpty && firstLine.length <= 48) return firstLine;

    final words = text.split(RegExp(r'\s+')).take(5).join(' ');
    return '$words…';
  }

  /// 'hide-and-seek' -> 'Hide and seek', for display on the shelf chips.
  static String _prettyGenre(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[-_]+'), ' ').trim();
    if (cleaned.isEmpty) return '';
    return cleaned[0].toUpperCase() + cleaned.substring(1);
  }

  /// Accepts a Postgres array arriving as a List or as a '{a,b}' string.
  static List<String> _idList(dynamic raw) {
    if (raw == null) return [];
    if (raw is List) {
      return raw
          .map((e) => e?.toString().trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
    }
    final s = raw.toString().trim();
    if (s.isEmpty) return [];
    return s
        .replaceAll(RegExp(r'^[{\[]|[}\]]$'), '')
        .split(',')
        .map((e) => e.replaceAll('"', '').trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static String? _nullIfBlank(String? s) =>
      (s == null || s.trim().isEmpty) ? null : s;

  /// Storage bucket holding every cover and page illustration.
  static const String imageBucket = 'Reading Time Images';

  /// image_url may hold a full public URL or just a filename
  /// ('fox-hen-page1.png'), depending on how each row was entered. A bare
  /// filename is resolved against the bucket so both forms work.
  static String? _resolveImageUrl(String? raw) {
    final value = _nullIfBlank(raw);
    if (value == null) return null;
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }
    try {
      final path = value.startsWith('/') ? value.substring(1) : value;
      return supabase.storage.from(imageBucket).getPublicUrl(path);
    } catch (e) {
      debugPrint('Error resolving Reading Time image "$value": $e');
      return null;
    }
  }
}