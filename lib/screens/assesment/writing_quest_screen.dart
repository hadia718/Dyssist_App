// lib/screens/assessment/writing_quest_screen.dart
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';

class WritingQuestScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onComplete;

  const WritingQuestScreen({
    super.key,
    required this.onBack,
    required this.onComplete,
  });

  @override
  State<WritingQuestScreen> createState() => _WritingQuestScreenState();
}

class _WritingQuestScreenState extends State<WritingQuestScreen>
    with SingleTickerProviderStateMixin {
  bool _imageCaptured = false;
  double _progress = 0;

  late final String _currentPrompt;
  late AnimationController _spinController;

  final List<String> _prompts = [
    'Write a story about a magical dragon! 🐉',
    'Describe your favorite day ever! ☀️',
    'What would you do if you had superpowers? 💪',
  ];

  @override
  void initState() {
    super.initState();
    _currentPrompt = _prompts[Random().nextInt(_prompts.length)];

    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
  }

  @override
  void dispose() {
    _spinController.dispose();
    super.dispose();
  }

  void _handleCameraClick() {
    setState(() {
      _imageCaptured = true;
      _progress = 100;
    });
    _spinController.repeat();
    Timer(const Duration(seconds: 2), widget.onComplete);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      body: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 672),
                  child: _imageCaptured ? _buildSuccessState() : _buildInputState(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return SafeArea(
      bottom: false,
      child: Container(
        color: Colors.white,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: widget.onBack,
                    icon: const Icon(Icons.arrow_back, color: Color(0xFF6366F1)),
                    style: IconButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      'Writing Quest ✏️',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF333333),
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            // Progress bar
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: _progress / 100),
              duration: const Duration(milliseconds: 500),
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 4,
                backgroundColor: const Color(0xFFE5E7EB),
                valueColor: const AlwaysStoppedAnimation(Color(0xFFFF6B9D)),
              ),
            ),
            const Divider(height: 1, color: Color(0xFFE5E7EB)),
          ],
        ),
      ),
    );
  }

  Widget _buildInputState() {
    return Column(
      children: [
        // Prompt card
        AnimatedOpacity(
          opacity: 1,
          duration: const Duration(milliseconds: 400),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFF6B9D), Color(0xFFC06FD9)],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF6B9D).withOpacity(0.3),
                  blurRadius: 32,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              children: [
                const Text('📝', style: TextStyle(fontSize: 48)),
                const SizedBox(height: 12),
                const Text(
                  'Your Writing Challenge',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _currentPrompt,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    color: Colors.white,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Instructions card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '📋 How it works:',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF333333),
                ),
              ),
              const SizedBox(height: 8),
              ..._buildSteps([
                'Write your story on paper',
                'Take your time and write as much as you can!',
                'When done, take a picture',
              ]),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Camera button
        GestureDetector(
          onTap: _handleCameraClick,
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 160),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF6366F1).withOpacity(0.4),
                  blurRadius: 32,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.camera_alt, color: Colors.white, size: 56),
                SizedBox(height: 12),
                Text(
                  '📸 Take Picture',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'of My Paper',
                  style: TextStyle(fontSize: 14, color: Colors.white70),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Tip box
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFF9FAFB),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFFD8B4FE),
              width: 2,
              style: BorderStyle.solid,
            ),
          ),
          child: const Column(
            children: [
              Text('🖼️', style: TextStyle(fontSize: 28)),
              SizedBox(height: 8),
              Text(
                'Tip: Make sure your paper is flat and the writing is clear!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Color(0xFF6B7280), height: 1.5),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildSteps(List<String> steps) {
    return steps.asMap().entries.map((e) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${e.key + 1}. ',
              style: const TextStyle(fontSize: 14, color: Color(0xFF6B7280)),
            ),
            Expanded(
              child: Text(
                e.value,
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF6B7280),
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      );
    }).toList();
  }

  Widget _buildSuccessState() {
    return Padding(
      padding: const EdgeInsets.only(top: 48),
      child: Column(
        children: [
          // Green check circle
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 500),
            curve: Curves.elasticOut,
            builder: (context, value, child) => Transform.scale(
              scale: value,
              child: child,
            ),
            child: Container(
              width: 100,
              height: 100,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF10B981), Color(0xFF059669)],
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_circle, color: Colors.white, size: 56),
            ),
          ),
          const SizedBox(height: 20),

          const Text(
            'Picture Captured! 📸',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: Color(0xFF333333),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            "Great job! We're analyzing your writing...",
            style: TextStyle(fontSize: 16, color: Color(0xFF6B7280)),
          ),
          const SizedBox(height: 24),

          // Spinning gear
          RotationTransition(
            turns: _spinController,
            child: const Text('⚙️', style: TextStyle(fontSize: 48)),
          ),
        ],
      ),
    );
  }
}