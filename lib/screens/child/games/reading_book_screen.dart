// lib/screens/child/games/reading_book_screen.dart
//
// "Reading Time" — the reader itself.
//
// Interaction decisions made here (the design doc locks the philosophy but
// explicitly leaves the walkthrough open):
//
//  • Tap-for-help affordance: every word on the page renders as a soft
//    "word chip" with a dotted underline, so it reads as tappable without
//    looking like a button grid. On tap the chip lifts and tints warm amber
//    for ~900ms while the word's own audio plays — a brief acknowledgement,
//    never a tick/cross, never a count. Words are ALSO tappable directly on
//    the artwork wherever reading_page_words has normalized coordinates
//    (invisible hotspots), so the child can tap the word where they see it.
//    Both paths hit the same handler.
//
//  • Page navigation: swipe, or the two large arrows. Position is shown as
//    quiet dots — never "page 3 of 8 (37%)", which reads as a progress bar
//    on a task. Each new page fades and settles upward (the "satisfying
//    reveal" of design doc §3).
//
//  • Finishing: after the last page, one closing page — "The End", the
//    cover slotting onto the bookshelf with a gentle animation, and two
//    plain choices (read again / back to the shelf). No score, no stars, no
//    "well done, you got X right". The book appearing on the shelf is the
//    whole reward.
//
// Nothing on this screen is timed, graded, or compared.
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../../services/reading_time_storage_service.dart';
import '../../../theme/app_theme.dart';

const Color _paper = Color(0xFFFFF8EE);
const Color _paperDeep = Color(0xFFF6E7D2);
const Color _ink = Color(0xFF3E3226);
const Color _helpGlow = Color(0xFFFFD79A);

class ReadingBookScreen extends StatefulWidget {
  final String childId;
  final String bookId;
  final String bookTitle;
  final String genre;

  const ReadingBookScreen({
    super.key,
    required this.childId,
    required this.bookId,
    required this.bookTitle,
    this.genre = '',
  });

  @override
  State<ReadingBookScreen> createState() => _ReadingBookScreenState();
}

class _ReadingBookScreenState extends State<ReadingBookScreen> {
  final AudioPlayer _wordPlayer = AudioPlayer();
  final PageController _pageController = PageController();

  bool _loading = true;
  List<ReadingPage> _pages = [];
  int _index = 0;
  String? _sessionId;
  bool _sessionCompleted = false;

  /// wordId currently glowing from a tap — visual acknowledgement only.
  String? _activeWordId;
  Timer? _glowTimer;

  /// Total page count including the closing "The End" page.
  int get _totalViews => _pages.isEmpty ? 0 : _pages.length + 1;
  bool get _onClosingPage => _pages.isNotEmpty && _index == _pages.length;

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
    final pages = await ReadingTimeStorageService.fetchPages(widget.bookId);
    final sessionId = await ReadingTimeStorageService.startSession(
      childId: widget.childId,
      bookId: widget.bookId,
    );
    if (!mounted) return;
    setState(() {
      _pages = pages;
      _sessionId = sessionId;
      _loading = false;
    });
  }

  // ─── Tap-for-help ─────────────────────────────────────────────────────

  void _onWordTap(ReadingPageWord word) {
    _glowTimer?.cancel();
    setState(() => _activeWordId = word.wordId);

    _playWord(word.audioNormalUrl);
    ReadingTimeStorageService.logWordTap(
      childId: widget.childId,
      wordId: word.wordId,
      bookId: widget.bookId,
    );

    _glowTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _activeWordId = null);
    });
  }

  /// Fire-and-forget: a missing or broken audio URL must never freeze the
  /// reader or surface an error to the child — help is silently unavailable
  /// for that word, and reading carries on.
  void _playWord(String? url) {
    if (url == null || url.isEmpty) return;
    () async {
      try {
        await _wordPlayer.stop();
        await _wordPlayer.play(UrlSource(url));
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
    // Reaching the closing page is what marks the book finished — the only
    // completion signal this activity has, since there's nothing to score.
    if (index == _pages.length && !_sessionCompleted) {
      _sessionCompleted = true;
      ReadingTimeStorageService.completeSession(_sessionId);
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
            : _pages.isEmpty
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
                  if (i == _pages.length) {
                    return _ClosingPage(
                      title: widget.bookTitle,
                      onReadAgain: _readAgain,
                      onBackToShelf: () =>
                          Navigator.maybePop(context),
                    );
                  }
                  return _PageView(
                    key: ValueKey(_pages[i].id),
                    page: _pages[i],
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
          children: [
            const Text('📖', style: TextStyle(fontSize: 56)),
            const SizedBox(height: 12),
            Text(
              'This story is still being drawn.',
              style: AppTextStyles.body.copyWith(color: _ink),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => Navigator.maybePop(context),
              child: Text('Back to the shelf',
                  style: AppTextStyles.label
                      .copyWith(color: AppColors.primary)),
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

  /// Quiet position dots + arrows. No numbers, no percentage, no timer.
  Widget _buildPager() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Row(
        children: [
          _navButton(
            icon: Icons.chevron_left_rounded,
            enabled: _index > 0,
            onTap: () => _goTo(_index - 1),
          ),
          Expanded(
            child: Row(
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
                    borderRadius: BorderRadius.circular(AppRadius.full),
                  ),
                );
              }),
            ),
          ),
          _navButton(
            icon: Icons.chevron_right_rounded,
            enabled: _index < _totalViews - 1,
            onTap: () => _goTo(_index + 1),
          ),
        ],
      ),
    );
  }

  Widget _navButton({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return Opacity(
      opacity: enabled ? 1 : 0.3,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: const [
              BoxShadow(
                  color: Color(0x1A000000), blurRadius: 6, offset: Offset(0, 2)),
            ],
          ),
          child: Icon(icon, size: 30, color: _ink),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
// ONE PAGE
// ═══════════════════════════════════════════════════════════════════════

class _PageView extends StatefulWidget {
  final ReadingPage page;
  final String? activeWordId;
  final void Function(ReadingPageWord word) onWordTap;

  const _PageView({
    super.key,
    required this.page,
    required this.activeWordId,
    required this.onWordTap,
  });

  @override
  State<_PageView> createState() => _PageViewState();
}

class _PageViewState extends State<_PageView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _reveal;

  @override
  void initState() {
    super.initState();
    // The "satisfying reveal" as the panel art settles in (design doc §3).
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
              _buildArt(),
              const SizedBox(height: 16),
              _buildWordChips(),
            ],
          ),
        ),
      ),
    );
  }

  /// The panel art, with invisible tap hotspots wherever
  /// reading_page_words supplied normalized coordinates.
  Widget _buildArt() {
    final url = widget.page.imageUrl;
    final hotspots = widget.page.words
        .where((w) => w.positionX != null && w.positionY != null)
        .toList();

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: AspectRatio(
        aspectRatio: 3 / 4,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Stack(
              fit: StackFit.expand,
              children: [
                if ((url ?? '').isNotEmpty)
                  Image.network(
                    url!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _artFallback(),
                  )
                else
                  _artFallback(),
                ...hotspots.map((w) {
                  const double size = 56;
                  final left =
                      (w.positionX! * constraints.maxWidth) - (size / 2);
                  final top =
                      (w.positionY! * constraints.maxHeight) - (size / 2);
                  final active = w.wordId == widget.activeWordId;
                  return Positioned(
                    left: left.clamp(0.0, constraints.maxWidth - size),
                    top: top.clamp(0.0, constraints.maxHeight - size),
                    width: size,
                    height: size,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => widget.onWordTap(w),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: active
                              ? _helpGlow.withOpacity(0.45)
                              : Colors.transparent,
                        ),
                      ),
                    ),
                  );
                }),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _artFallback() {
    return Container(
      color: _paperDeep,
      alignment: Alignment.center,
      child: const Text('🖼️', style: TextStyle(fontSize: 48)),
    );
  }

  /// The page's words as tappable chips. Left-aligned, generously spaced,
  /// never justified, never capitalised or italicised (design doc §2).
  Widget _buildWordChips() {
    if (widget.page.words.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        alignment: WrapAlignment.start,
        spacing: 8,
        runSpacing: 10,
        children: widget.page.words
            .map((w) => _WordChip(
          word: w,
          active: w.wordId == widget.activeWordId,
          onTap: () => widget.onWordTap(w),
        ))
            .toList(),
      ),
    );
  }
}

// ─── One tappable word ──────────────────────────────────────────────────

class _WordChip extends StatelessWidget {
  final ReadingPageWord word;
  final bool active;
  final VoidCallback onTap;

  const _WordChip({
    required this.word,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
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
            word.wordText,
            textAlign: TextAlign.left,
            style: AppTextStyles.dyslexicFriendly.copyWith(
              color: _ink,
              fontSize: 20,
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
// CLOSING PAGE
// ═══════════════════════════════════════════════════════════════════════

class _ClosingPage extends StatefulWidget {
  final String title;
  final VoidCallback onReadAgain;
  final VoidCallback onBackToShelf;

  const _ClosingPage({
    required this.title,
    required this.onReadAgain,
    required this.onBackToShelf,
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

    return Center(
      child: Padding(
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
              child: Text(
                'The End',
                style: AppTextStyles.h2.copyWith(color: _ink),
              ),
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

            // The book settling onto the shelf — the only "reward", and it
            // is a visible change to the child's own collection, never a
            // score, star, or comparison (design doc §3 / §5).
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
                        color: const Color(0xFFC89B6A),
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
                            border: Border.all(
                                color: const Color(0xFFC89B6A), width: 3),
                          ),
                          alignment: Alignment.center,
                          child: const Text('📕',
                              style: TextStyle(fontSize: 30)),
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
                      child: Text('Read again',
                          style: AppTextStyles.label.copyWith(color: _ink)),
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
                      child: Text('My shelf',
                          style: AppTextStyles.button),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}