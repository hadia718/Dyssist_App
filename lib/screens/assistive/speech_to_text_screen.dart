import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class SpeechToTextScreen extends StatefulWidget {
  const SpeechToTextScreen({super.key});

  @override
  State<SpeechToTextScreen> createState() => _SpeechToTextScreenState();
}

class _SpeechToTextScreenState extends State<SpeechToTextScreen>
    with SingleTickerProviderStateMixin {
  bool _isRecording = false;
  String _transcription = '';
  Timer? _timer;
  int _wordIndex = 0;
  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;

  static const _words = [
    'Hello,', 'my', 'name', 'is', 'Alex.',
    'I', 'love', 'learning', 'new', 'things',
    'every', 'day.', 'Reading', 'books', 'is',
    'fun', 'and', 'helps', 'me', 'grow.',
  ];

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1500))
      ..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 1.0, end: 1.1)
        .animate(CurvedAnimation(
        parent: _pulseCtrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulseCtrl.dispose();
    super.dispose();
  }

  void _toggleRecording() {
    if (_isRecording) {
      _stopRecording();
    } else {
      _startRecording();
    }
  }

  void _startRecording() {
    setState(() {
      _isRecording = true;
      _wordIndex = _transcription.isEmpty
          ? 0
          : _transcription.split(' ').length;
    });

    _timer = Timer.periodic(const Duration(milliseconds: 500), (t) {
      if (_wordIndex < _words.length) {
        setState(() {
          _transcription = _transcription.isEmpty
              ? _words[_wordIndex]
              : '$_transcription ${_words[_wordIndex]}';
          _wordIndex++;
        });
      } else {
        _stopRecording();
      }
    });
  }

  void _stopRecording() {
    _timer?.cancel();
    setState(() => _isRecording = false);
  }

  void _handleCopy() {
    if (_transcription.isEmpty) return;
    Clipboard.setData(ClipboardData(text: _transcription));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Text copied to clipboard! 📋')),
    );
  }

  void _handleSave() {
    if (_transcription.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Text saved successfully! 💾')),
    );
  }

  // ─────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFF3E8FF),
              Color(0xFFE8F4FD),
              Color(0xFFD6F8E8),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: SingleChildScrollView(
                  padding:
                  const EdgeInsets.fromLTRB(16, 24, 16, 40),
                  child: Column(
                    children: [
                      _buildTextDisplay(),
                      const SizedBox(height: 24),
                      _buildMicButton(),
                      const SizedBox(height: 12),
                      Text(
                        _isRecording
                            ? '🔴 Recording...'
                            : 'Tap to Start Recording',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: _isRecording
                                ? const Color(0xFFDC2626)
                                : const Color(0xFF8B5CF6)),
                      ),
                      if (_transcription.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        _buildActionButtons(),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // HEADER
  // ─────────────────────────────────────────
  Widget _buildHeader() {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.95),
        border: Border(
            bottom: BorderSide(
                color: const Color(0xFFE2E8F0).withOpacity(0.6))),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back,
                color: Color(0xFF8B5CF6), size: 26),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 4),
          const Text('Speech to Text 🎤',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF333333))),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // TEXT DISPLAY
  // ─────────────────────────────────────────
  Widget _buildTextDisplay() {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 280),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFF8B5CF6).withOpacity(0.2),
              blurRadius: 24,
              offset: const Offset(0, 8)),
          BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 12,
              offset: const Offset(0, 4)),
        ],
      ),
      child: _transcription.isEmpty
          ? const Center(
        child: Text(
          'Your words will appear here... ✨',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 18,
              color: Color(0xFF9CA3AF),
              fontStyle: FontStyle.italic,
              height: 1.8),
        ),
      )
          : RichText(
        text: TextSpan(
          style: const TextStyle(
              fontSize: 18,
              color: Color(0xFF333333),
              height: 1.8),
          children: [
            TextSpan(text: _transcription),
            if (_isRecording)
              const TextSpan(
                text: ' |',
                style: TextStyle(
                    color: Color(0xFF8B5CF6),
                    fontWeight: FontWeight.w300),
              ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // MIC BUTTON
  // ─────────────────────────────────────────
  Widget _buildMicButton() {
    return ScaleTransition(
      scale: _isRecording ? _pulseAnim : const AlwaysStoppedAnimation(1.0),
      child: GestureDetector(
        onTap: _toggleRecording,
        child: Container(
          width: 160,
          height: 160,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: _isRecording
                  ? [const Color(0xFFDC2626), const Color(0xFFB91C1C)]
                  : [const Color(0xFF8B5CF6), const Color(0xFF7C3AED)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: _isRecording
                    ? const Color(0xFFDC2626).withOpacity(0.4)
                    : const Color(0xFF8B5CF6).withOpacity(0.4),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: const Icon(Icons.mic,
              color: Colors.white, size: 80),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // ACTION BUTTONS
  // ─────────────────────────────────────────
  Widget _buildActionButtons() {
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: _handleCopy,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6366F1), Color(0xFF4F46E5)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(30),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.copy, color: Colors.white, size: 20),
                  SizedBox(width: 8),
                  Text('📋 Copy Text',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            onTap: _handleSave,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF10B981), Color(0xFF059669)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(30),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.save_outlined,
                      color: Colors.white, size: 20),
                  SizedBox(width: 8),
                  Text('💾 Save',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}