// lib/widgets/companion/companion_chat_sheet.dart
//
// The chat panel — visually the same idea as the old AIHelperChat
// bottom sheet, but now reads/writes through CompanionController
// instead of holding its own fake message list.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';
import '../../services/stt_service.dart';
import '../../theme/app_theme.dart';
import 'companion_character.dart';

class CompanionChatSheet extends StatefulWidget {
  final VoidCallback onClose;

  const CompanionChatSheet({super.key, required this.onClose});

  @override
  State<CompanionChatSheet> createState() => _CompanionChatSheetState();
}

class _CompanionChatSheetState extends State<CompanionChatSheet> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final SttService _stt = SttService();

  bool _isRecording = false;
  bool _checkingMic = false;
  String _interimVoiceText = '';

  /// Which language the mic listens for. Toggled by the small pill next to
  /// it — the recogniser can't tell Urdu from English before the child has
  /// said anything, so this is a deliberate choice rather than a guess.
  bool _voiceIsUrdu = false;

  bool _isUrduScript(String text) => RegExp(r'[\u0600-\u06FF]').hasMatch(text);
  TextStyle _bubbleTextStyle(String text, bool isCompanion) {
    // Both bubble types now sit on light pastel fills, so both use the
    // same dark, high-contrast text for maximum readability.
    const color = AppColors.foreground; // #1E293B — reads clearly on every pastel
    if (_isUrduScript(text)) {
      return const TextStyle(
        fontFamily: 'NotoNastaliqUrdu',
        fontSize: 16,
        color: color,
        height: 2.0,
      );
    }
    return const TextStyle(
      fontSize: 14,
      color: color,
      height: 1.6,
      fontWeight: FontWeight.w500,
    );
  }
  static const _quickSuggestions = [
    "I'm stuck on this word 🤔",
    'Can you read this to me? 🔊',
    'What does this mean?',
    'Give me a hint please',
  ];

  void _send(CompanionController companion) {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;
    _inputController.clear();
    companion.sendMessage(text);
    _scrollToBottom();
  }

  // ── Voice input ──────────────────────────────────────────────
  // Lets a child speak their message instead of typing it. Reuses the same
  // SttService the Speech-to-Text tool uses elsewhere in the app, so the
  // tricky behaviour (auto-restart on pauses, friendly error messages) is
  // already proven — this just wires its output into the chat's text field.

  Future<void> _toggleRecording() async {
    if (_isRecording) {
      await _stt.stop();
      return;
    }
    setState(() => _checkingMic = true);
    await _stt.start(localeId: _voiceIsUrdu ? 'ur-PK' : null);
    if (mounted && !_stt.isListening) setState(() => _checkingMic = false);
  }

  void _toggleVoiceLanguage() {
    // Switching language mid-recording would leave the session listening
    // in the old one, so stop first — the child can just tap the mic again.
    if (_isRecording) _stt.stop();
    setState(() => _voiceIsUrdu = !_voiceIsUrdu);
  }

  void _handleVoiceSegment(String text, bool isFinal) {
    if (!mounted) return;
    if (!isFinal) {
      setState(() => _interimVoiceText = text);
      return;
    }
    setState(() {
      _interimVoiceText = '';
      _appendDictated(text);
    });
  }

  /// Appends a committed phrase to whatever the child has already typed,
  /// adding the spacing and capitalisation a child shouldn't have to think
  /// about — same approach as the standalone Speech to Text tool.
  void _appendDictated(String phrase) {
    final addition = phrase.trim();
    if (addition.isEmpty) return;

    final existing = _inputController.text;
    final trimmedEnd = existing.trimRight();
    final String joined;
    if (trimmedEnd.isEmpty) {
      joined = _capitalise(addition);
    } else {
      final endsSentence = RegExp(r'[.!?]$').hasMatch(trimmedEnd);
      joined = '$trimmedEnd ${endsSentence ? _capitalise(addition) : addition}';
    }
    _inputController.value = TextEditingValue(
      text: joined,
      selection: TextSelection.collapsed(offset: joined.length),
    );
  }

  static String _capitalise(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

  void _handleVoiceStarted() {
    if (!mounted) return;
    setState(() {
      _isRecording = true;
      _checkingMic = false;
    });
  }

  void _handleVoiceStopped(SttStopReason reason) {
    if (!mounted) return;
    setState(() {
      _isRecording = false;
      _checkingMic = false;
      _interimVoiceText = '';
    });
  }

  void _handleVoiceNothingHeard() {
    if (!mounted) return;
    setState(() => _interimVoiceText = '');
  }

  void _handleVoiceError(String message, SttIssue issue) {
    if (!mounted) return;
    setState(() {
      _isRecording = false;
      _checkingMic = false;
      _interimVoiceText = '';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 150), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // A soft, blurred colour circle used purely as background decoration.
  // Opacity is capped low so it can never reduce text contrast.
  Widget _decorBlob(Color color, double size) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withOpacity(0.35),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _stt
      ..onSegment = _handleVoiceSegment
      ..onListeningStarted = _handleVoiceStarted
      ..onListeningStopped = _handleVoiceStopped
      ..onNothingHeard = _handleVoiceNothingHeard
      ..onError = _handleVoiceError;
    // Warm the recogniser up so the first tap doesn't wait on it.
    _stt.init();
  }

  @override
  void dispose() {
    _stt.dispose();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  @override
  Widget build(BuildContext context) {
    final companion = context.watch<CompanionController>();

    // Auto-scroll whenever a new message arrives.
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());

    // Full screen now — no dim backdrop, no bottom-sheet gap. This widget
    // already fills the whole overlay via Positioned.fill in
    // companion_overlay.dart, so a plain full-size Container is enough.
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF8ED), Color(0xFFF3F0FF)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(top: 300, right: -30, child: _decorBlob(const Color(0xFFFCE7F3), 140)),
          Positioned(top: 460, left: -40, child: _decorBlob(const Color(0xFFCCFBF1), 120)),
          Positioned(bottom: 110, right: -20, child: _decorBlob(const Color(0xFFFED7AA), 100)),
          Column(
            children: [
              _buildHeroHeader(companion),
              Expanded(child: _buildMessages(companion)),
              if (_isRecording) _buildVoicePreview(),
              _buildQuickSuggestions(companion),
              _buildInputBar(companion),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeroHeader(CompanionController companion) {
    final state = companion.animationState;
    final String subtitle;
    switch (state) {
      case CompanionAnimationState.talking:
        subtitle = 'Talking…';
        break;
      case CompanionAnimationState.thinking:
        subtitle = 'Reading your answer…';
        break;
      case CompanionAnimationState.celebrating:
        subtitle = 'Yay, great job!';
        break;
      default:
        subtitle = 'Always here to help!';
    }

    return Container(
      width: double.infinity,
      height: 260 + MediaQuery.of(context).padding.top,
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.of(context).padding.top + 8,
        16,
        16,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6), Color(0xFFEC4899)],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: Icon(
                  companion.speakRepliesAloud
                      ? Icons.volume_up
                      : Icons.volume_off,
                  color: Colors.white,
                ),
                onPressed: () => companion
                    .setSpeakRepliesAloud(!companion.speakRepliesAloud),
              ),
              GestureDetector(
                onTap: widget.onClose,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.close, color: Colors.white, size: 20),
                ),
              ),
            ],
          ),
          // Lexi herself — big, centered, plain artwork with no circle
          // badge behind her. Not tappable: the chat is already open.
          CompanionCharacter(
            state: state,
            onTap: () {},
            size: 140,
            interactive: false,
            showBackground: false,
          ),
          const SizedBox(height: 6),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(
              subtitle,
              key: ValueKey(subtitle),
              style: const TextStyle(fontSize: 13, color: Colors.white70),
            ),
          ),
        ],
      ),
    );
  }

  // Rotating pastel palettes for each side of the conversation. All are
  // light enough that the shared dark bubble text keeps strong contrast
  // (well above WCAG AA) no matter which one lands on a given message.
  static const List<Color> _companionFills = [
    Color(0xFFCCFBF1), // teal
    Color(0xFFDBEAFE), // blue
    Color(0xFFD1FAE5), // green
  ];
  static const List<Color> _companionBorders = [
    Color(0xFF5EEAD4),
    Color(0xFF93C5FD),
    Color(0xFF6EE7B7),
  ];
  static const List<Color> _childFills = [
    Color(0xFFFCE7F3), // pink
    Color(0xFFFED7AA), // orange
    Color(0xFFFEF3C7), // yellow
  ];
  static const List<Color> _childBorders = [
    Color(0xFFF9A8D4),
    Color(0xFFFDBA74),
    Color(0xFFFDE68A),
  ];

  Widget _buildMessages(CompanionController companion) {
    final messages = companion.messages;
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(16),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final msg = messages[index];
        final isCompanion = !msg.fromChild;
        final fills = isCompanion ? _companionFills : _childFills;
        final borders = isCompanion ? _companionBorders : _childBorders;
        final fill = fills[index % fills.length];
        final border = borders[index % borders.length];
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            mainAxisAlignment: isCompanion
                ? MainAxisAlignment.start
                : MainAxisAlignment.end,
            children: [
              Container(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.75,
                ),
                padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: fill,
                  border: Border.all(color: border, width: 1.5),
                  // A slightly flattened corner on the "speaker" side
                  // gives each bubble a gentle speech-bubble silhouette.
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(18),
                    topRight: const Radius.circular(18),
                    bottomLeft: Radius.circular(isCompanion ? 4 : 18),
                    bottomRight: Radius.circular(isCompanion ? 18 : 4),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: border.withOpacity(0.35),
                      blurRadius: 6,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Text(
                  msg.text,
                  style: _bubbleTextStyle(msg.text, isCompanion),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTypingIndicator() {
    return const Padding(
      padding: EdgeInsets.only(left: 16, bottom: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          'Thinking… 💭',
          style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
        ),
      ),
    );
  }

  Widget _buildVoicePreview() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFCE7F3),
        border: Border.all(color: const Color(0xFFF9A8D4)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Text('🎤', style: TextStyle(fontSize: 16)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _interimVoiceText.isEmpty
                  ? (_voiceIsUrdu ? 'سن رہا ہوں…' : "Listening…")
                  : _interimVoiceText,
              style: _bubbleTextStyle(_interimVoiceText, true)
                  .copyWith(fontStyle: FontStyle.italic),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickSuggestions(CompanionController companion) {
    const chipFills = [
      Color(0xFFDBEAFE), Color(0xFFFCE7F3), Color(0xFFD1FAE5),
      Color(0xFFFED7AA),
    ];
    const chipBorders = [
      Color(0xFF93C5FD), Color(0xFFF9A8D4), Color(0xFF6EE7B7),
      Color(0xFFFDBA74),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: _quickSuggestions.asMap().entries.map((entry) {
            final i = entry.key;
            final s = entry.value;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () => _inputController.text = s,
                child: Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: chipFills[i % chipFills.length],
                    border: Border.all(
                        color: chipBorders[i % chipBorders.length]),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    s,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.foreground,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildInputBar(CompanionController companion) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          16, 12, 16, 12 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
      ),
      child: Row(
        children: [
          // Tiny pill to pick which language the mic listens for. Speech
          // can't be auto-detected before the child has said anything, so
          // this is a quick, visible choice rather than a hidden setting.
          GestureDetector(
            onTap: _toggleVoiceLanguage,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              margin: const EdgeInsets.only(right: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFDBEAFE),
                border: Border.all(color: const Color(0xFF93C5FD)),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _voiceIsUrdu ? 'اردو' : 'EN',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.foreground,
                ),
              ),
            ),
          ),
          // Mic button — tap to start speaking, tap again to stop. Turns
          // red while recording so it's obvious at a glance.
          GestureDetector(
            onTap: _checkingMic ? null : _toggleRecording,
            child: Container(
              width: 44,
              height: 44,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: _isRecording
                    ? const Color(0xFFDC2626)
                    : const Color(0xFFD1FAE5),
                border: Border.all(
                  color: _isRecording
                      ? const Color(0xFFB91C1C)
                      : const Color(0xFF6EE7B7),
                  width: 1.5,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: _checkingMic
                  ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.foreground,
                ),
              )
                  : Icon(
                _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                color:
                _isRecording ? Colors.white : AppColors.foreground,
                size: 22,
              ),
            ),
          ),
          Expanded(
            child: TextField(
              controller: _inputController,
              onSubmitted: (_) => _send(companion),
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                hintText: _voiceIsUrdu
                    ? 'Type or tap the mic to speak...'
                    : 'Type your question...',
                hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
                contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF8B5CF6), width: 2),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => _send(companion),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: const Icon(Icons.send, color: Colors.white, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}