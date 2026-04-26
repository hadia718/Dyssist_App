import 'package:flutter/material.dart';

class TextToSpeechScreen extends StatefulWidget {
  const TextToSpeechScreen({super.key});

  @override
  State<TextToSpeechScreen> createState() => _TextToSpeechScreenState();
}

class _TextToSpeechScreenState extends State<TextToSpeechScreen> {
  final _controller = TextEditingController();
  bool _isPlaying = false;
  String _selectedVoice = 'friendly';
  String _selectedSpeed = 'normal';

  static const _voices = [
    ('friendly', '🤖 Friendly Robot'),
    ('calm', '👨‍🏫 Calm Teacher'),
    ('cheerful', '😊 Cheerful Friend'),
  ];

  static const _speeds = [
    ('slow', '🐢 Turtle (Slow)'),
    ('normal', '🚶 Normal'),
    ('fast', '🐇 Rabbit (Fast)'),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handlePlay() {
    if (_controller.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter some text first! 📝')),
      );
      return;
    }
    setState(() => _isPlaying = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Reading your text aloud! 🔊')),
    );
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _isPlaying = false);
    });
  }

  void _handlePause() {
    setState(() => _isPlaying = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Paused audio 🔇')),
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
              Color(0xFFFCE7F3),
              Color(0xFFE8F4FD),
              Color(0xFFF3E8FF),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTextInput(),
                      const SizedBox(height: 24),
                      _buildVoiceSection(),
                      const SizedBox(height: 16),
                      _buildSpeedSection(),
                      const SizedBox(height: 24),
                      _buildPlayButton(),
                      const SizedBox(height: 16),
                      const Center(
                        child: Text(
                          '💡 Tip: You can change the voice and speed anytime!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 14,
                              color: Color(0xFF6B7280),
                              height: 1.6),
                        ),
                      ),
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
                color: Color(0xFFEC4899), size: 26),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 4),
          const Text('Text to Speech 🔊',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF333333))),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // TEXT INPUT
  // ─────────────────────────────────────────
  Widget _buildTextInput() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFFEC4899).withOpacity(0.2),
              blurRadius: 24,
              offset: const Offset(0, 8)),
          BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 12,
              offset: const Offset(0, 4)),
        ],
      ),
      padding: const EdgeInsets.all(4),
      child: TextField(
        controller: _controller,
        maxLines: null,
        minLines: 8,
        style: const TextStyle(
            fontSize: 18,
            color: Color(0xFF333333),
            height: 1.8),
        decoration: const InputDecoration(
          hintText:
          'Type or paste text here to hear it read out loud! 📝',
          hintStyle:
          TextStyle(color: Color(0xFF9CA3AF), fontSize: 16),
          contentPadding: EdgeInsets.all(16),
          border: InputBorder.none,
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // VOICE SECTION
  // ─────────────────────────────────────────
  Widget _buildVoiceSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('🎭 Voice',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFF333333))),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _voices.map((v) {
              final isSelected = _selectedVoice == v.$1;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () =>
                      setState(() => _selectedVoice = v.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFFEC4899)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: isSelected
                          ? null
                          : Border.all(
                          color: const Color(0xFFE5E7EB),
                          width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: isSelected
                              ? const Color(0xFFEC4899)
                              .withOpacity(0.3)
                              : Colors.black.withOpacity(0.05),
                          blurRadius: isSelected ? 12 : 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Text(v.$2,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: isSelected
                                ? Colors.white
                                : const Color(0xFF333333))),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────
  // SPEED SECTION
  // ─────────────────────────────────────────
  Widget _buildSpeedSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('⚡ Speed',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFF333333))),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _speeds.map((s) {
              final isSelected = _selectedSpeed == s.$1;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () =>
                      setState(() => _selectedSpeed = s.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF6366F1)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: isSelected
                          ? null
                          : Border.all(
                          color: const Color(0xFFE5E7EB),
                          width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: isSelected
                              ? const Color(0xFF6366F1)
                              .withOpacity(0.3)
                              : Colors.black.withOpacity(0.05),
                          blurRadius: isSelected ? 12 : 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Text(s.$2,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: isSelected
                                ? Colors.white
                                : const Color(0xFF333333))),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────
  // PLAY BUTTON
  // ─────────────────────────────────────────
  Widget _buildPlayButton() {
    return GestureDetector(
      onTap: _isPlaying ? _handlePause : _handlePlay,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: _isPlaying
                ? [const Color(0xFFF59E0B), const Color(0xFFD97706)]
                : [
              const Color(0xFFEC4899),
              const Color(0xFFDB2777)
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: _isPlaying
                  ? const Color(0xFFF59E0B).withOpacity(0.4)
                  : const Color(0xFFEC4899).withOpacity(0.4),
              blurRadius: 32,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _isPlaying ? Icons.pause : Icons.play_arrow,
              color: Colors.white,
              size: 32,
            ),
            const SizedBox(width: 10),
            Text(
              _isPlaying ? '⏸️ PAUSE AUDIO' : '▶️ PLAY AUDIO',
              style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}