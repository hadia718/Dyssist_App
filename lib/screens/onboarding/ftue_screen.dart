import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';
import 'package:dyssist/app_router.dart';
import 'package:dyssist/theme/app_theme.dart';

// ============================================================
//  FtueScreen — First Time User Experience
//  Mirrors FTUE.tsx:
//    Step 1: Splash screen (auto-advances after 2 seconds)
//    Step 2: 3-slide welcome carousel → navigates to MasterEntry
// ============================================================

class FtueScreen extends StatefulWidget {
  const FtueScreen({super.key});

  @override
  State<FtueScreen> createState() => _FtueScreenState();
}

class _FtueScreenState extends State<FtueScreen> {
  bool _showSplash = true;
  final PageController _pageController = PageController();
  int _currentPage = 0;

  // Mirror of carouselSlides in FTUE.tsx
  final List<Map<String, dynamic>> _slides = [
    {
      'title': 'Welcome to Dyssist!',
      'description':
      'A friendly learning companion designed to help children with dyslexia thrive.',
      'emoji': '🌟',
      'color': Color(0xFFE8D6F8),
    },
    {
      'title': 'Personalized Learning',
      'description':
      'AI-powered activities that adapt to your child\'s unique learning pace and style.',
      'emoji': '🎯',
      'color': Color(0xFFD6E9F8),
    },
    {
      'title': 'Track Progress Together',
      'description':
      'Monitor achievements, celebrate milestones, and support every step of the journey.',
      'emoji': '📊',
      'color': Color(0xFFD6F8E8),
    },
  ];

  @override
  void initState() {
    super.initState();
    // Auto-advance splash → carousel after 2 seconds (mirrors React useEffect)
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _showSplash = false);
      }
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onComplete() {
    Navigator.pushReplacementNamed(context, AppRoutes.masterEntry);
  }

  void _nextPage() {
    _pageController.nextPage(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 400),
        child: _showSplash ? _buildSplash() : _buildCarousel(),
      ),
    );
  }

  // ── Splash Screen ────────────────────────────────────────────
  // Mirrors: gradient background + logo + "Dyssist" text + pulsing dot
  Widget _buildSplash() {
    return Container(
      key: const ValueKey('splash'),
      width: double.infinity,
      height: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFA78BFA), Color(0xFF93C5FD)], // purple → blue
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Logo placeholder (replace with Image.asset when logo is added)
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(50),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Icon(Icons.auto_stories, size: 56, color: Colors.white),
          )
              .animate()
              .scale(
            begin: const Offset(0.5, 0.5),
            duration: 600.ms,
            curve: Curves.elasticOut,
            delay: 300.ms,
          )
              .fadeIn(duration: 400.ms, delay: 300.ms),

          const SizedBox(height: 24),

          // "Dyssist" title
          const Text(
            'Dyssist',
            style: TextStyle(
              fontSize: 48,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.02 * 48,
              fontFamily: 'Nunito',
            ),
          )
              .animate()
              .fadeIn(duration: 400.ms, delay: 500.ms)
              .slideY(begin: 0.2, duration: 400.ms, delay: 500.ms),

          const SizedBox(height: 24),

          // Pulsing loading dot
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(180),
              shape: BoxShape.circle,
            ),
          )
              .animate(onPlay: (c) => c.repeat())
              .scaleXY(
            begin: 1,
            end: 1.2,
            duration: 750.ms,
            curve: Curves.easeInOut,
          )
              .then()
              .scaleXY(begin: 1.2, end: 1, duration: 750.ms),
        ],
      ),
    );
  }

  // ── Welcome Carousel ─────────────────────────────────────────
  // Mirrors: PageView with 3 slides + dots indicator + Next/Get Started button
  Widget _buildCarousel() {
    return Container(
      key: const ValueKey('carousel'),
      color: const Color(0xFFF8F9FC),
      child: Column(
        children: [
          // Slides
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: _slides.length,
              onPageChanged: (i) => setState(() => _currentPage = i),
              itemBuilder: (context, index) => _buildSlide(index),
            ),
          ),

          // Bottom controls: dots + button
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 48),
            child: Column(
              children: [
                // Dots indicator
                AnimatedSmoothIndicator(
                  activeIndex: _currentPage,
                  count: _slides.length,
                  effect: ExpandingDotsEffect(
                    activeDotColor: AppColors.primary,
                    dotColor: const Color(0xFFD1D5DB),
                    dotHeight: 8,
                    dotWidth: 8,
                    expansionFactor: 4,
                  ),
                ),

                const SizedBox(height: 32),

                // Next / Get Started button
                SizedBox(
                  width: double.infinity,
                  child: _buildButton(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Single carousel slide
  Widget _buildSlide(int index) {
    final slide = _slides[index];
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 64, 24, 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Emoji circle (mirrors the colored circle with big emoji)
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 192,
            height: 192,
            decoration: BoxDecoration(
              color: slide['color'] as Color,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                slide['emoji'] as String,
                style: const TextStyle(fontSize: 80),
              ),
            ),
          )
              .animate(key: ValueKey('emoji-$index'))
              .fadeIn(duration: 400.ms)
              .slideY(begin: 0.2, duration: 400.ms, curve: Curves.easeOut),

          const SizedBox(height: 32),

          // Title
          Text(
            slide['title'] as String,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Nunito',
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: Color(0xFF333333),
              height: 1.2,
            ),
          )
              .animate(key: ValueKey('title-$index'))
              .fadeIn(duration: 400.ms, delay: 100.ms),

          const SizedBox(height: 16),

          // Description
          Text(
            slide['description'] as String,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Nunito',
              fontSize: 16,
              color: Color(0xFF6B7280),
              height: 1.6,
            ),
          )
              .animate(key: ValueKey('desc-$index'))
              .fadeIn(duration: 400.ms, delay: 150.ms),
        ],
      ),
    );
  }

  // Next or Get Started button
  Widget _buildButton() {
    final isLast = _currentPage == _slides.length - 1;
    return GestureDetector(
      onTap: isLast ? _onComplete : _nextPage,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF6366F1).withAlpha(100),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              isLast ? 'Get Started' : 'Next',
              style: const TextStyle(
                fontFamily: 'Nunito',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 8),
            const Icon(LucideIcons.arrowRight, color: Colors.white, size: 20),
          ],
        ),
      ),
    )
        .animate(key: ValueKey('btn-$isLast'))
        .fadeIn(duration: 300.ms)
        .slideY(begin: 0.3, duration: 300.ms);
  }
}