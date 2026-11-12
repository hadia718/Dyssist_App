// lib/screens/child/games/reading_shelf_screen.dart
//
// "Reading Time" — the library shelf (entry screen).
//
// Session flow: the shelf opens at the level the child is currently
// working at (content matching, NOT gating — all three levels stay
// tappable, nothing is ever locked) -> the child picks a genre or leaves it
// on "All" -> taps a cover -> the reader. Returning from a finished book
// refreshes the shelf so its bookmark ribbon and the personal bookshelf
// strip update immediately; that visible change is the only reward this
// activity gives.
//
// Genre comes from activity_words.skill_tag, level from
// activity_words.level_number — the shelf derives its chips from whatever
// is actually registered, so adding books later needs no code change here.
//
// Hard constraints honoured: no score, no star rating, no timer, no
// "books read: N" counter, no comparison to other children.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app_router.dart';
import '../../../providers/companion_controller.dart';
import '../../../services/reading_time_storage_service.dart';
import '../../../theme/app_theme.dart';
const Color _paper = Color(0xFFFFF8EE); // light, never pure white
const Color _paperDeep = Color(0xFFF6E7D2);
const Color _ink = Color(0xFF3E3226);
const Color _shelfWood = Color(0xFFC89B6A);

class ReadingShelfScreen extends StatefulWidget {
  final String childId;

  const ReadingShelfScreen({super.key, required this.childId});

  @override
  State<ReadingShelfScreen> createState() => _ReadingShelfScreenState();
}

class _ReadingShelfScreenState extends State<ReadingShelfScreen> {
  bool _loading = true;
  int _level = 1;
  String _genre = 'All';

  List<ReadingBook> _books = [];
  List<String> _genres = ['All'];
  Set<String> _finishedIds = {};

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final level = await ReadingTimeStorageService.getDefaultLevel(
      childId: widget.childId,
    );
    if (!mounted) return;
    setState(() => _level = level);
    await _loadLevel(level);
  }

  Future<void> _loadLevel(int level) async {
    if (mounted) setState(() => _loading = true);

    final books = await ReadingTimeStorageService.fetchBooks(
      levelNumber: level,
    );
    final finished =
    await ReadingTimeStorageService.fetchFinishedBookIds(widget.childId);

    final genreSet = books
        .map((b) => b.genre)
        .where((g) => g.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    if (!mounted) return;
    setState(() {
      _books = books;
      _finishedIds = finished;
      _genres = ['All', ...genreSet];
      if (!_genres.contains(_genre)) _genre = 'All';
      _loading = false;
    });
    context.read<CompanionController>().updateScreenContext({
      'screen': 'reading_shelf',
      'level': _level,
      'genre': _genre,
      'description':
      'Child is browsing the reading shelf, picking a book to open.',
    });
  }

  List<ReadingBook> get _visibleBooks =>
      _genre == 'All' ? _books : _books.where((b) => b.genre == _genre).toList();

  List<ReadingBook> get _finishedBooks =>
      _books.where((b) => _finishedIds.contains(b.id)).toList();

  Future<void> _openBook(ReadingBook book) async {
    await Navigator.pushNamed(
      context,
      AppRoutes.readingBook,
      arguments: {
        'childId': widget.childId,
        'bookId': book.id,
        'bookTitle': book.title,
        'levelNumber': book.levelNumber,
      },
    );
    if (mounted) await _loadLevel(_level);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _paper,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildLevelRow(),
            if (_genres.length > 1) _buildGenreRow(),
            Expanded(
              child: _loading
                  ? const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              )
                  : _visibleBooks.isEmpty
                  ? _buildEmptyState()
                  : _buildGrid(),
            ),
            if (!_loading && _finishedBooks.isNotEmpty) _buildBookshelfStrip(),
          ],
        ),
      ),
    );
  }

  // ─── Header ───────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 16, 4),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.arrow_back_rounded, color: _ink),
            tooltip: 'Back',
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('📖 Reading Time',
                    style: AppTextStyles.h3.copyWith(color: _ink)),
                Text(
                  'Pick any story you like. Just read.',
                  textAlign: TextAlign.left,
                  style: AppTextStyles.caption.copyWith(
                    color: _ink.withOpacity(0.65),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Level chips — never locked ───────────────────────────────────────

  Widget _buildLevelRow() {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [1, 2, 3].map((lvl) {
          final active = lvl == _level;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () {
                if (lvl == _level) return;
                setState(() => _level = lvl);
                _loadLevel(lvl);
              },
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(
                  color: active ? AppColors.primary : Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                  border: Border.all(
                    color: active ? AppColors.primary : _paperDeep,
                    width: 2,
                  ),
                ),
                child: Text(
                  'Level $lvl',
                  style: AppTextStyles.caption.copyWith(
                    color: active ? Colors.white : _ink,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ─── Genre chips ──────────────────────────────────────────────────────

  Widget _buildGenreRow() {
    return SizedBox(
      height: 46,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        itemCount: _genres.length,
        itemBuilder: (context, i) {
          final g = _genres[i];
          final active = g == _genre;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () {
                setState(() => _genre = g);
                context.read<CompanionController>().updateScreenContext({
                  'screen': 'reading_shelf',
                  'level': _level,
                  'genre': _genre,
                  'description':
                  'Child is browsing the reading shelf, picking a book to open.',
                });
              },
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: active ? _paperDeep : Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                  border: Border.all(color: _paperDeep, width: 2),
                ),
                child: Text(
                  g == 'All' ? '🌟 All' : g,
                  style: AppTextStyles.caption.copyWith(color: _ink),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ─── Book grid ────────────────────────────────────────────────────────

  Widget _buildGrid() {
    final books = _visibleBooks;
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        childAspectRatio: 0.72,
      ),
      itemCount: books.length,
      itemBuilder: (context, i) => _BookCover(
        book: books[i],
        finished: _finishedIds.contains(books[i].id),
        onTap: () => _openBook(books[i]),
      ),
    );
  }

  Widget _buildEmptyState() {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('📚', style: TextStyle(fontSize: 56)),
                  const SizedBox(height: 12),
                  Text(
                    'No stories on this shelf yet.',
                    textAlign: TextAlign.left,
                    style: AppTextStyles.body.copyWith(color: _ink),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Try another level or another kind of story.',
                    textAlign: TextAlign.left,
                    style: AppTextStyles.caption.copyWith(
                      color: _ink.withOpacity(0.65),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── Personal bookshelf ───────────────────────────────────────────────

  Widget _buildBookshelfStrip() {
    final shelf = _finishedBooks;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        boxShadow: [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 10,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('My bookshelf',
              style: AppTextStyles.caption.copyWith(color: _ink)),
          const SizedBox(height: 8),
          SizedBox(
            height: 56,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: shelf.length,
              itemBuilder: (context, i) {
                final b = shelf[i];
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () => _openBook(b),
                    child: Container(
                      width: 40,
                      decoration: BoxDecoration(
                        color: _paperDeep,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(color: _shelfWood, width: 2),
                        image: b.coverImageUrl != null
                            ? DecorationImage(
                          image: NetworkImage(b.coverImageUrl!),
                          fit: BoxFit.cover,
                        )
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: b.coverImageUrl == null
                          ? const Text('📕', style: TextStyle(fontSize: 20))
                          : null,
                    ),
                  ),
                );
              },
            ),
          ),
          Container(height: 5, color: _shelfWood),
        ],
      ),
    );
  }
}

// ─── Cover tile ─────────────────────────────────────────────────────────

class _BookCover extends StatelessWidget {
  final ReadingBook book;
  final bool finished;
  final VoidCallback onTap;

  const _BookCover({
    required this.book,
    required this.finished,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A000000),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (book.coverImageUrl != null)
                    Image.network(
                      book.coverImageUrl!,
                      fit: BoxFit.cover,
                      loadingBuilder: (context, child, progress) {
                        if (progress == null) return child;
                        return Container(color: _paperDeep);
                      },
                      errorBuilder: (_, __, ___) => _coverFallback(),
                    )
                  else
                    _coverFallback(),
                  if (finished)
                    Positioned(
                      top: 0,
                      right: 12,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
                        decoration: const BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.vertical(
                            bottom: Radius.circular(6),
                          ),
                        ),
                        child: const Icon(
                          Icons.bookmark_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    textAlign: TextAlign.left,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      color: _ink,
                      fontSize: 14,
                    ),
                  ),
                  if (book.genre.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      book.genre,
                      textAlign: TextAlign.left,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: _ink.withOpacity(0.55),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _coverFallback() {
    return Container(
      color: _paperDeep,
      alignment: Alignment.center,
      child: const Text('📖', style: TextStyle(fontSize: 44)),
    );
  }
}