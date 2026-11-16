// lib/screens/child/games/reading_book_screen.dart
//
// "Reading Time" — the reader.
//
// Two layouts, one code path:
//   Comic book  -> illustration on top, caption as tappable word chips
//                  beneath it, one page per swipe.
//   Plain book  -> cover image once at the top, then the whole story as
//                  tappable word chips, scrolling. One page.
//
// Captions are always real app text, never baked into the artwork, so the
// dyslexia-friendly font and spacing rules apply to every word a child
// reads. There are no coordinate hotspots on the images — none exist in
// the data, and text-as-text is the decision this activity committed to.
//
// Interaction decisions:
//  • Tap-for-help affordance: each word is a soft chip with a dotted
//    underline — clearly tappable without looking like a button grid. On
//    tap it lifts and tints warm amber for ~900ms while the word's audio
//    plays. No tick, no cross, no count, ever.
//  • A word with no audio yet renders as plain text, not a chip, so a
//    child never taps something that stays silent.
//  • Page position is quiet dots, never "3 of 8" or a percentage — a
//    number reads as a task to finish.
//  • Finishing shows one closing page: "The End", the book settling onto
//    the shelf, and two plain choices. No score, no stars, no praise for
//    performance.
import '../../../services/word_audio_service.dart';
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/companion_controller.dart';
import '../../../services/reading_time_storage_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/activity_result_report.dart';

const Color _paper = Color(0xFFFFF8EE); // light, never pure white
const Color _paperDeep = Color(0xFFF6E7D2);
const Color _ink = Color(0xFF3E3226);
const Color _helpGlow = Color(0xFFFFD79A);
const Color _shelfWood = Color(0xFFC89B6A);

class ReadingBookScreen extends StatefulWidget {
  final String childId;
  final String bookId;
  final String bookTitle;
  final int levelNumber;

  const ReadingBookScreen({
    super.key,
    required this.childId,
    required this.bookId,
    required this.bookTitle,
    this.levelNumber = 1,
  });

  @override
  State<ReadingBookScreen> createState() => _ReadingBookScreenState();
}

class _ReadingBookScreenState extends State<ReadingBookScreen> {
  final AudioPlayer _wordPlayer = AudioPlayer();
  final PageController _pageController = PageController();

  bool _loading = true;
  ReadingBookContent _content =
  const ReadingBookContent(pages: [], isComic: false);

  int _index = 0;
  String? _sessionId;
  DateTime? _levelStartedAt;
  bool _completionRecorded = false;

  /// The word currently glowing from a tap — acknowledgement only.
  String? _activeWordId;
  Timer? _glowTimer;

  List<ReadingPage> get _pages => _content.pages;

  /// Page count including the closing page.
  int get _totalViews => _pages.isEmpty ? 0 : _pages.length + 1;

  bool get _onClosingPage => _pages.isNotEmpty && _index >= _pages.length;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _glowTimer?.cancel();
    _wordPlayer.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _levelStartedAt = DateTime.now();
    final content =
    await ReadingTimeStorageService.fetchBookContent(widget.bookId);
    final sessionId = await ReadingTimeStorageService.startSession(
      childId: widget.childId,
      levelNumber: widget.levelNumber,
    );
    if (!mounted) return;
    setState(() {
      _content = content;
      _sessionId = sessionId;
      _loading = false;
    });
    context.read<CompanionController>().updateScreenContext({
      'screen': 'reading_book',
      'bookTitle': widget.bookTitle,
      'level': widget.levelNumber,
      'pageNumber': _index + 1,
      'totalPages': _pages.length,
      'description': 'Child is reading "${widget.bookTitle}", tapping words '
          'to hear them read aloud.',
    });

    // A plain-text book is a single page, so opening it means the child is
    // already on its last page. Finishing is still their choice — it's
    // recorded when they reach the closing page, same as a comic.
  }

  // ─── Tap-for-help ─────────────────────────────────────────────────────

  void _onWordTap(ReadingToken token) {
    if (!token.isTappable) return;

    _glowTimer?.cancel();
    setState(() => _activeWordId = token.wordId);
    _playWord(token.audioUrl);

    _glowTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _activeWordId = null);
    });
  }

  /// Fire-and-forget: missing or broken audio must never freeze the reader
  /// or surface an error to a child. The word simply stays quiet.
  void _playWord(String? url) {
    if (url == null || url.isEmpty) return;
    () async {
      try {
        await _wordPlayer.stop();
        await WordAudioService.applySpeed(_wordPlayer);
        await _wordPlayer.play(UrlSource(url));
        await WordAudioService.applySpeed(_wordPlayer);
      } catch (e) {
        debugPrint('Reading Time word audio error: $e');
      }
    }();
  }

  // ─── Navigation ───────────────────────────────────────────────────────

  void _goTo(int index) {
    if (index < 0 || index >= _totalViews) return;
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _onPageChanged(int index) {
    setState(() {
      _index = index;
      _activeWordId = null;
    });

    final onClosingPage = index >= _pages.length;
    context.read<CompanionController>().updateScreenContext({
      'screen': onClosingPage ? 'reading_book_finished' : 'reading_book',
      'bookTitle': widget.bookTitle,
      'level': widget.levelNumber,
      'pageNumber': onClosingPage ? _pages.length : index + 1,
      'totalPages': _pages.length,
      'description': onClosingPage
          ? 'Child just finished reading "${widget.bookTitle}".'
          : 'Child is reading "${widget.bookTitle}", tapping words to hear '
          'them read aloud.',
    });

    // Reaching the closing page is the only completion signal this activity
    // has — there is nothing to score.
    if (index >= _pages.length && !_completionRecorded) {
      _completionRecorded = true;
      ReadingTimeStorageService.completeSession(
        sessionId: _sessionId,
        bookId: widget.bookId,
        bookTitle: widget.bookTitle,
      );
    }
  }

  void _readAgain() {
    setState(() => _activeWordId = null);
    _pageController.jumpToPage(0);
  }

  // ─── Build ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _paper,
      body: SafeArea(
        child: _loading
            ? const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        )
            : _content.isEmpty
            ? _buildEmpty()
            : Column(
          children: [
            _buildTopBar(),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                onPageChanged: _onPageChanged,
                itemCount: _totalViews,
                itemBuilder: (context, i) {
                  if (i >= _pages.length) {
                    return _ClosingPage(
                      title: widget.bookTitle,
                      onReadAgain: _readAgain,
                      onBackToShelf: () =>
                          Navigator.maybePop(context),
                      // Reading isn't marked, so the report only gives the
                      // date, time and how long the book took.
                      report: ActivityResultReport(
                        key: ValueKey(_sessionId),
                        sessionId: _sessionId,
                        activityName: 'Reading Time',
                        levelNumber: widget.levelNumber,
                        startedAt: _levelStartedAt,
                        scored: false,
                      ),
                    );
                  }
                  return _PageContent(
                    key: ValueKey(_pages[i].id),
                    page: _pages[i],
                    isComic: _content.isComic,
                    activeWordId: _activeWordId,
                    onWordTap: _onWordTap,
                  );
                },
              ),
            ),
            if (!_onClosingPage) _buildPager(),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('📖', style: TextStyle(fontSize: 56)),
            const SizedBox(height: 12),
            Text(
              'This story is still being drawn.',
              textAlign: TextAlign.left,
              style: AppTextStyles.body.copyWith(color: _ink),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => Navigator.maybePop(context),
              child: Text(
                'Back to the shelf',
                style: AppTextStyles.label.copyWith(color: AppColors.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.close_rounded, color: _ink),
            tooltip: 'Close book',
          ),
          Expanded(
            child: Text(
              widget.bookTitle,
              textAlign: TextAlign.left,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.h4.copyWith(color: _ink),
            ),
          ),
        ],
      ),
    );
  }

  /// Quiet dots + arrows. A single-page book gets the arrow to its closing
  /// page and no dots, since there is no sequence to show.
  Widget _buildPager() {
    final showDots = _pages.length > 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Row(
        children: [
          _navButton(
            icon: Icons.chevron_left_rounded,
            enabled: _index > 0,
            onTap: () => _goTo(_index - 1),
            tooltip: 'Previous page',
          ),
          Expanded(
            child: showDots
                ? Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_pages.length, (i) {
                final active = i == _index;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 18 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: active ? AppColors.primary : _paperDeep,
                    borderRadius:
                    BorderRadius.circular(AppRadius.full),
                  ),
                );
              }),
            )
                : const SizedBox.shrink(),
          ),
          _navButton(
            icon: Icons.chevron_right_rounded,
            enabled: _index < _totalViews - 1,
            onTap: () => _goTo(_index + 1),
            tooltip: 'Next page',
          ),
        ],
      ),
    );
  }

  Widget _navButton({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
    required String tooltip,
  }) {
    return Opacity(
      opacity: enabled ? 1 : 0.3,
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          onTap: enabled ? onTap : null,
          child: Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x1A000000),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Icon(icon, size: 30, color: _ink),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
//  ONE PAGE
// ═══════════════════════════════════════════════════════════════════════

class _PageContent extends StatefulWidget {
  final ReadingPage page;
  final bool isComic;
  final String? activeWordId;
  final void Function(ReadingToken token) onWordTap;

  const _PageContent({
    super.key,
    required this.page,
    required this.isComic,
    required this.activeWordId,
    required this.onWordTap,
  });

  @override
  State<_PageContent> createState() => _PageContentState();
}

class _PageContentState extends State<_PageContent>
    with SingleTickerProviderStateMixin {
  late final AnimationController _reveal;

  @override
  void initState() {
    super.initState();
    // The art settling in after a page turn — progress that feels earned
    // rather than mechanical.
    _reveal = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    )..forward();
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(parent: _reveal, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.035),
          end: Offset.zero,
        ).animate(curved),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.page.imageUrl != null) ...[
                _buildArt(),
                const SizedBox(height: 18),
              ],
              _buildText(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildArt() {
    // A comic page is the page; a plain book's cover is a smaller header
    // above its text.
    final aspect = widget.isComic ? 3 / 4 : 16 / 10;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: AspectRatio(
        aspectRatio: aspect,
        child: Image.network(
          widget.page.imageUrl!,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return Container(
              color: _paperDeep,
              alignment: Alignment.center,
              child: const CircularProgressIndicator(
                color: AppColors.primary,
                strokeWidth: 2,
              ),
            );
          },
          errorBuilder: (_, __, ___) => Container(
            color: _paperDeep,
            alignment: Alignment.center,
            child: const Text('🖼️', style: TextStyle(fontSize: 48)),
          ),
        ),
      ),
    );
  }

  /// Left-aligned, never justified, generously spaced, no capitals or
  /// italics — the caption or story as tappable chips.
  Widget _buildText() {
    if (widget.page.tokens.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        alignment: WrapAlignment.start,
        spacing: 8,
        runSpacing: 12,
        children: widget.page.tokens
            .map((t) => _WordChip(
          token: t,
          active: t.isTappable && t.wordId == widget.activeWordId,
          onTap: () => widget.onWordTap(t),
        ))
            .toList(),
      ),
    );
  }
}

// ─── One word ───────────────────────────────────────────────────────────

class _WordChip extends StatelessWidget {
  final ReadingToken token;
  final bool active;
  final VoidCallback onTap;

  const _WordChip({
    required this.token,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textStyle = AppTextStyles.dyslexicFriendly.copyWith(
      color: _ink,
      fontSize: 20,
      height: 1.4,
    );

    // A word with no audio isn't dressed up as tappable — it reads as plain
    // text so no tap ever goes unanswered.
    if (!token.isTappable) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        child: Text(token.display, textAlign: TextAlign.left, style: textStyle),
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: AnimatedScale(
        scale: active ? 1.08 : 1.0,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: active ? _helpGlow : Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: active ? const Color(0xFFE0A24B) : _paperDeep,
              width: 2,
            ),
          ),
          child: Text(
            token.display,
            textAlign: TextAlign.left,
            style: textStyle.copyWith(
              decoration: TextDecoration.underline,
              decorationStyle: TextDecorationStyle.dotted,
              decorationColor: _ink.withOpacity(0.35),
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
//  CLOSING PAGE
// ═══════════════════════════════════════════════════════════════════════

class _ClosingPage extends StatefulWidget {
  final String title;
  final VoidCallback onReadAgain;
  final VoidCallback onBackToShelf;
  final Widget? report;

  const _ClosingPage({
    required this.title,
    required this.onReadAgain,
    required this.onBackToShelf,
    this.report,
  });

  @override
  State<_ClosingPage> createState() => _ClosingPageState();
}

class _ClosingPageState extends State<_ClosingPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settle = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.25, 1.0, curve: Curves.easeOutBack),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FadeTransition(
            opacity: CurvedAnimation(
              parent: _c,
              curve: const Interval(0.0, 0.5),
            ),
            child: Text('The End', style: AppTextStyles.h2.copyWith(color: _ink)),
          ),
          const SizedBox(height: 6),
          Text(
            widget.title,
            textAlign: TextAlign.left,
            style: AppTextStyles.bodySmall.copyWith(
              color: _ink.withOpacity(0.65),
            ),
          ),
          const SizedBox(height: 28),

          // The book settling onto the shelf — the only closure this
          // activity gives, and it is a change to the child's own
          // collection, not a score or a rating.
          SizedBox(
            height: 110,
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: [
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: _shelfWood,
                      borderRadius: BorderRadius.circular(AppRadius.full),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 8,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, -0.9),
                      end: Offset.zero,
                    ).animate(settle),
                    child: FadeTransition(
                      opacity: settle,
                      child: Container(
                        width: 62,
                        height: 82,
                        decoration: BoxDecoration(
                          color: _paperDeep,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: Border.all(color: _shelfWood, width: 3),
                        ),
                        alignment: Alignment.center,
                        child: const Text('📕', style: TextStyle(fontSize: 30)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'This story is on your bookshelf now.',
            textAlign: TextAlign.left,
            style: AppTextStyles.body.copyWith(color: _ink),
          ),
          const SizedBox(height: 24),

          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: widget.onReadAgain,
                  child: Container(
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: _paperDeep, width: 2),
                    ),
                    child: Text(
                      'Read again',
                      style: AppTextStyles.label.copyWith(color: _ink),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: widget.onBackToShelf,
                  child: Container(
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: Text('My shelf', style: AppTextStyles.button),
                  ),
                ),
              ),
            ],
          ),
          if (widget.report != null) ...[
            const SizedBox(height: 24),
            widget.report!,
          ],
        ],
      ),
    );
  }
}