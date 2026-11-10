// lib/screens/assistive/speech_to_text_screen.dart
//
// Use case 4.4 — "Use Speech to Text".
//
// The child taps the microphone, speaks, and watches their words land in an
// editable box. They can fix anything the recogniser misheard, then copy the
// text, save it to their notes, or send it straight into another tool.
//
// Two decisions shape the layout:
//
//  * The text box is the single source of truth and stays editable the whole
//    time, so the child never has to stop recording to fix a word. Words the
//    recogniser has committed are appended to it; the sentence it is still
//    working out is shown separately in a "listening" bubble, so an interim
//    guess can never overwrite an edit the child just made.
//
//  * A recogniser session is short — it ends every time the child pauses.
//    SttService renews it silently, so the mic stays red and the child keeps
//    talking; see the notes there.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_router.dart';
import '../../services/saved_text_service.dart';
import '../../services/stt_service.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';

import '../../theme/app_theme.dart' show AppNav;
import '../../theme/themed_colors.dart';
class SpeechToTextScreen extends StatefulWidget {
  const SpeechToTextScreen({super.key});

  @override
  State<SpeechToTextScreen> createState() => _SpeechToTextScreenState();
}

class _SpeechToTextScreenState extends State<SpeechToTextScreen>
    with SingleTickerProviderStateMixin {
  final _stt = SttService();
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _scrollController = ScrollController();

  bool _isRecording = false;
  bool _checkingMic = false;

  /// The sentence the recogniser is still working out. Never written into
  /// [_controller] until it comes back marked final.
  String _interim = '';

  /// Smoothed microphone level, 0..1, driving the ring around the mic.
  double _level = 0;

  /// Only Android reports sound levels. On web and desktop the ring would sit
  /// perfectly still and read as broken, so a gentle synthetic pulse stands in
  /// until (and unless) a real level event arrives.
  bool _sawRealLevel = false;
  Timer? _fallbackLevel;
  double _fallbackPhase = 0;

  /// A message shown under the microphone when the recogniser heard nothing
  /// or couldn't continue, so silence is never the only feedback the child
  /// gets. Null means there is nothing to report.
  String? _notice;

  /// True when [_notice] is a problem rather than a nudge to speak again.
  bool _noticeIsProblem = false;

  /// What kind of problem [_notice] describes, so the banner can badge a
  /// blocked microphone differently from a general fault.
  SttIssue? _noticeIssue;

  /// Fires if a whole listening spell goes by without a single word being
  /// recognised — the case where the recogniser reports no error at all and
  /// would otherwise just sit there looking live.
  Timer? _silenceWatchdog;
  static const _silenceGrace = Duration(seconds: 7);

  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;

  static const _accent = Color(0xFF8B5CF6);
  static const _recording = Color(0xFFDC2626);

  @override
  void initState() {
    super.initState();

    context.read<CompanionController>().updateScreenContext({
      'screen': 'speech_to_text',
    });

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 1.0, end: 1.08)
        .animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));

    _stt
      ..onSegment = _handleSegment
      ..onLevel = _handleLevel
      ..onListeningStarted = _handleStarted
      ..onListeningStopped = _handleStopped
      ..onNothingHeard = _handleNothingHeard
      ..onError = _handleError;

    // Warm the recogniser up so the first tap isn't the thing that waits for
    // the platform channel.
    _stt.init();

    // Keep the word count and the enabled/disabled buttons in step with
    // manual edits as well as dictated ones.
    _controller.addListener(_handleTextChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_handleTextChanged);
    _fallbackLevel?.cancel();
    _silenceWatchdog?.cancel();
    _stt.dispose();
    _pulseCtrl.dispose();
    _controller.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _handleTextChanged() {
    if (mounted) setState(() {});
  }

  String get _text => _controller.text;
  bool get _hasText => _text.trim().isNotEmpty;

  int get _wordCount =>
      _hasText ? _text.trim().split(RegExp(r'\s+')).length : 0;

  // ─────────────────────────────────────────
  // RECOGNISER EVENTS
  // ─────────────────────────────────────────

  /// Interim text is previewed; final text is appended to whatever the child
  /// currently has in the box, spaced and capitalised so it reads as prose.
  void _handleSegment(String text, bool isFinal) {
    if (!mounted) return;

    // Words are arriving, so whatever we were worried about is over.
    _armSilenceWatchdog();

    if (!isFinal) {
      setState(() {
        _interim = text;
        _notice = null;
      });
      return;
    }

    setState(() {
      _interim = '';
      _notice = null;
      _appendDictated(text);
    });
  }

  /// The recogniser listened and picked nothing up. Ask the child to go again
  /// rather than leaving them staring at an empty box.
  void _handleNothingHeard() {
    if (!mounted || !_isRecording) return;
    _armSilenceWatchdog();
    setState(() {
      _interim = '';
      _notice = "I didn't catch that — try speaking again, a bit louder. 🗣️";
      _noticeIsProblem = false;
      _noticeIssue = null;
    });
  }

  /// (Re)starts the quiet-spell timer. Called when listening begins and every
  /// time a word lands, so it only fires after a real stretch of nothing.
  void _armSilenceWatchdog() {
    _silenceWatchdog?.cancel();
    _silenceWatchdog = Timer(_silenceGrace, () {
      if (!mounted || !_isRecording) return;
      setState(() {
        _notice = "I can't hear anything yet. Check your microphone "
            "and try speaking again. 🗣️";
        _noticeIsProblem = false;
        _noticeIssue = null;
      });
    });
  }

  /// Appends a committed phrase at the end of the text, adding the spacing a
  /// child shouldn't have to think about.
  void _appendDictated(String phrase) {
    final addition = phrase.trim();
    if (addition.isEmpty) return;

    final existing = _controller.text;
    final trimmedEnd = existing.trimRight();

    final String joined;
    if (trimmedEnd.isEmpty) {
      joined = _capitalise(addition);
    } else {
      // Start a new sentence after terminal punctuation, otherwise continue
      // the current one.
      final endsSentence = RegExp(r'[.!?]$').hasMatch(trimmedEnd);
      final next = endsSentence ? _capitalise(addition) : addition;
      joined = '$trimmedEnd $next';
    }

    _controller.value = TextEditingValue(
      text: joined,
      selection: TextSelection.collapsed(offset: joined.length),
    );
    _scrollToEnd();
  }

  static String _capitalise(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  /// The raw level jumps around a lot; easing towards it keeps the ring from
  /// strobing while still tracking the child's voice.
  void _handleLevel(double level) {
    if (!mounted) return;
    _sawRealLevel = true;
    _fallbackLevel?.cancel();
    _fallbackLevel = null;
    setState(() => _level = _level + (level - _level) * 0.3);
  }

  /// Runs the stand-in pulse until a real level event takes over.
  void _startFallbackLevel() {
    _fallbackLevel?.cancel();
    _fallbackLevel = Timer.periodic(const Duration(milliseconds: 90), (_) {
      if (!mounted || !_isRecording || _sawRealLevel) return;
      _fallbackPhase += 0.25;
      setState(() => _level = 0.35 + 0.3 * math.sin(_fallbackPhase));
    });
  }

  void _handleStarted() {
    if (!mounted) return;
    setState(() {
      _isRecording = true;
      _checkingMic = false;
      _notice = null;
    });
    if (!_sawRealLevel) _startFallbackLevel();
    _armSilenceWatchdog();
  }

  void _handleStopped(SttStopReason reason) {
    if (!mounted) return;
    _fallbackLevel?.cancel();
    _fallbackLevel = null;
    _silenceWatchdog?.cancel();
    setState(() {
      _isRecording = false;
      _checkingMic = false;
      _level = 0;
      // Anything still in the preview has already been committed for us by
      // SttService.stop(), which flushes it as a final segment before this
      // runs — so clearing here drops the preview, not the child's words.
      _interim = '';
    });
  }

  /// A problem the recogniser can't recover from. It goes on the screen, not
  /// into a snackbar that disappears before the child has read it.
  void _handleError(String message, SttIssue issue) {
    if (!mounted) return;
    _fallbackLevel?.cancel();
    _fallbackLevel = null;
    _silenceWatchdog?.cancel();
    setState(() {
      _isRecording = false;
      _checkingMic = false;
      _interim = '';
      _level = 0;
      _notice = message;
      _noticeIsProblem = true;
      _noticeIssue = issue;
    });
  }

  // ─────────────────────────────────────────
  // ACTIONS
  // ─────────────────────────────────────────
  Future<void> _toggleRecording() async {
    if (_isRecording) {
      await _stt.stop();
      return;
    }

    // Typing and dictating at once fights over the cursor, and the keyboard
    // hides the mic button.
    _focusNode.unfocus();

    setState(() => _checkingMic = true);
    await _stt.start();
    if (mounted && !_stt.isListening) setState(() => _checkingMic = false);
  }

  Future<void> _handleCopy() async {
    if (!_hasText) return;
    await Clipboard.setData(ClipboardData(text: _text.trim()));
    _toast('Text copied to clipboard! 📋');
  }

  Future<void> _handleSave() async {
    if (!_hasText) return;

    final note = await SavedTextService.save(_text);
    if (!mounted) return;

    _toast(note == null
        ? "Couldn't save that. Try again! 😕"
        : 'Saved to your notes! 💾');
  }

  /// Step 6's "use the text" — hands the finished text to the tool that reads
  /// it back, so the child can check what they dictated actually sounds right.
  Future<void> _handleUse() async {
    if (!_hasText) return;
    await _stt.stop();
    if (!mounted) return;

    Navigator.pushNamed(
      context,
      AppRoutes.textToSpeech,
      arguments: {'text': _text.trim()},
    );
  }

  Future<void> _handleClear() async {
    if (!_hasText) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        title: const Text('Clear your text?'),
        content: const Text("This can't be undone."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: _recording),
            child: const Text('Clear'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() {
      _controller.clear();
      _interim = '';
    });
  }

  /// Saved notes, so a child can pick up homework they started earlier.
  Future<void> _showSavedNotes() async {
    final notes = await SavedTextService.load();
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _SavedNotesSheet(
        notes: notes,
        onOpen: (note) {
          Navigator.pop(ctx);
          setState(() {
            _controller.text = note.text;
            _interim = '';
          });
          _toast('Loaded your note 📖');
        },
      ),
    );
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ─────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────
  Future<void> _handleBack() async {
    if (!_hasText) {
      Navigator.of(context).pop();
      return;
    }
    final leave = await AppNav.confirm(
      context,
      title: 'Leave without saving?',
      message: 'Your text will be lost. You can tap Save first.',
      confirmLabel: 'Leave',
      cancelLabel: 'Stay',
    );
    if (leave && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBack();
      },
      child: _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              ThemedColors.bg(const Color(0xFFF3E8FF)),
              ThemedColors.bg(const Color(0xFFE8F4FD)),
              ThemedColors.bg(const Color(0xFFD6F8E8)),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildTextEditor(),
                      const SizedBox(height: 12),
                      _buildInterimBubble(),
                      const SizedBox(height: 20),
                      _buildMicButton(),
                      const SizedBox(height: 14),
                      _buildStatusLine(),
                      if (_notice != null) ...[
                        const SizedBox(height: 14),
                        _buildNotice(),
                      ],
                      const SizedBox(height: 24),
                      _buildActionButtons(),
                      const SizedBox(height: 16),
                      Center(
                        child: Text(
                          _isRecording
                              ? '💡 Keep talking — pauses are fine!'
                              : '💡 Tip: tap the text to fix any word.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: ThemedColors.fg(const Color(0xFF6B7280)),
                            height: 1.6,
                          ),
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
        color: ThemedColors.bg(Colors.white).withOpacity(0.95),
        border: Border(
          bottom:
          BorderSide(color: ThemedColors.line(const Color(0xFFE2E8F0)).withOpacity(0.6)),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, color: _accent, size: 26),
            onPressed: _handleBack,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              'Speech to Text 🎤',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: ThemedColors.fg(const Color(0xFF333333)),
              ),
            ),
          ),
          IconButton(
            tooltip: 'My saved notes',
            icon: const Icon(Icons.folder_outlined, color: _accent, size: 24),
            onPressed: _showSavedNotes,
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // EDITABLE TEXT
  // ─────────────────────────────────────────
  Widget _buildTextEditor() {
    return Container(
      constraints: const BoxConstraints(minHeight: 240),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _isRecording
              ? _recording.withOpacity(0.5)
              : ThemedColors.line(const Color(0xFFE5E7EB)),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: _accent.withOpacity(0.2),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: ThemedColors.bg(Colors.black).withOpacity(0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 260),
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              scrollController: _scrollController,
              maxLines: null,
              minLines: 6,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              // Dyslexia-friendly: generous size and line spacing.
              style: TextStyle(
                fontSize: 19,
                color: ThemedColors.fg(const Color(0xFF333333)),
                height: 1.8,
              ),
              decoration: InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
                hintText: 'Your words will appear here... ✨',
                hintStyle: TextStyle(
                  fontSize: 18,
                  color: ThemedColors.fg(const Color(0xFF9CA3AF)),
                  fontStyle: FontStyle.italic,
                  height: 1.8,
                ),
              ),
            ),
          ),
          Divider(height: 20, color: ThemedColors.line(const Color(0xFFF1F5F9))),
          Row(
            children: [
              Text(
                _wordCount == 1 ? '1 word' : '$_wordCount words',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(const Color(0xFF9CA3AF)),
                ),
              ),
              const Spacer(),
              if (_hasText)
                GestureDetector(
                  onTap: _handleClear,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.backspace_outlined,
                          size: 16, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                      const SizedBox(width: 6),
                      Text(
                        'Clear',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: ThemedColors.fg(const Color(0xFF9CA3AF)),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// What the recogniser thinks it is hearing right now. Kept visually
  /// distinct from the committed text so the child can tell the difference.
  Widget _buildInterimBubble() {
    if (_interim.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _accent.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _accent.withOpacity(0.25), width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('👂', style: TextStyle(fontSize: 18)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _interim,
              style: TextStyle(
                fontSize: 16,
                height: 1.5,
                fontStyle: FontStyle.italic,
                color: _accent.withOpacity(0.9),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // MIC BUTTON
  // ─────────────────────────────────────────
  Widget _buildMicButton() {
    // While recording, the ring tracks the child's voice so they can see the
    // mic is actually picking them up.
    final ringScale = _isRecording ? 1.0 + (_level * 0.35) : 1.0;

    return Center(
      child: SizedBox(
        width: 210,
        height: 210,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (_isRecording)
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 170 * ringScale,
                height: 170 * ringScale,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _recording.withOpacity(0.15),
                ),
              ),
            ScaleTransition(
              scale: _isRecording
                  ? _pulseAnim
                  : const AlwaysStoppedAnimation(1.0),
              child: GestureDetector(
                onTap: _checkingMic ? null : _toggleRecording,
                child: Container(
                  width: 160,
                  height: 160,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: _isRecording
                          ? [_recording, ThemedColors.bg(const Color(0xFFB91C1C))]
                          : [_accent, ThemedColors.bg(const Color(0xFF7C3AED))],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (_isRecording ? _recording : _accent)
                            .withOpacity(0.4),
                        blurRadius: 32,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: _checkingMic
                      ? Center(
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: CircularProgressIndicator(
                        color: ThemedColors.bg(Colors.white),
                        strokeWidth: 4,
                      ),
                    ),
                  )
                      : Icon(
                    _isRecording ? Icons.stop_rounded : Icons.mic,
                    color: ThemedColors.fg(Colors.white),
                    size: 80,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusLine() {
    final String label;
    final Color colour;

    if (_checkingMic) {
      label = 'Getting the microphone ready...';
      colour = _accent;
    } else if (_isRecording) {
      label = '🔴 Listening... tap to stop';
      colour = _recording;
    } else if (_hasText) {
      label = 'Tap to keep going';
      colour = _accent;
    } else {
      label = 'Tap to Start Recording';
      colour = _accent;
    }

    return Center(
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: colour,
        ),
      ),
    );
  }

  /// Says out loud what went wrong — nothing heard, or a real problem — so a
  /// silent microphone is never left for the child to interpret.
  Widget _buildNotice() {
    final problem = _noticeIsProblem;
    final accent = problem ? ThemedColors.bg(const Color(0xFFDC2626)) : ThemedColors.bg(const Color(0xFFD97706));
    final background =
    problem ? ThemedColors.bg(const Color(0xFFFEE2E2)) : ThemedColors.bg(const Color(0xFFFEF3C7));
    final text = problem ? ThemedColors.bg(const Color(0xFF991B1B)) : ThemedColors.bg(const Color(0xFF92400E));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withOpacity(0.35), width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            switch (_noticeIssue) {
              SttIssue.permission => '🔒',
              SttIssue.noMicrophone => '🎤',
              SttIssue.network => '🌐',
              _ => problem ? '⚠️' : '👂',
            },
            style: const TextStyle(fontSize: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _notice!,
              style: TextStyle(
                fontSize: 15,
                height: 1.5,
                fontWeight: FontWeight.w600,
                color: text,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // ACTION BUTTONS
  // ─────────────────────────────────────────
  Widget _buildActionButtons() {
    final enabled = _hasText;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _actionButton(
                icon: Icons.copy,
                label: '📋 Copy',
                colors: [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF4F46E5))],
                onTap: enabled ? _handleCopy : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _actionButton(
                icon: Icons.save_outlined,
                label: '💾 Save',
                colors: [ThemedColors.bg(const Color(0xFF10B981)), ThemedColors.bg(const Color(0xFF059669))],
                onTap: enabled ? _handleSave : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _actionButton(
          icon: Icons.volume_up_rounded,
          label: '🔊 Read it back to me',
          colors: [ThemedColors.bg(const Color(0xFFEC4899)), ThemedColors.bg(const Color(0xFFDB2777))],
          onTap: enabled ? _handleUse : null,
        ),
      ],
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required List<Color> colors,
    required VoidCallback? onTap,
  }) {
    final active = onTap != null;

    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: active ? 1 : 0.45,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: colors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(30),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: ThemedColors.fg(Colors.white), size: 20),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
// SAVED NOTES SHEET
// ─────────────────────────────────────────
class _SavedNotesSheet extends StatefulWidget {
  final List<SavedNote> notes;
  final void Function(SavedNote note) onOpen;

  const _SavedNotesSheet({required this.notes, required this.onOpen});

  @override
  State<_SavedNotesSheet> createState() => _SavedNotesSheetState();
}

class _SavedNotesSheetState extends State<_SavedNotesSheet> {
  late final List<SavedNote> _notes = List.of(widget.notes);

  Future<void> _delete(SavedNote note) async {
    await SavedTextService.delete(note.id);
    if (!mounted) return;
    setState(() => _notes.removeWhere((n) => n.id == note.id));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFFE5E7EB)),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '📖 My Saved Notes',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: ThemedColors.fg(const Color(0xFF333333)),
            ),
          ),
          const SizedBox(height: 16),
          if (_notes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Text(
                "Nothing saved yet.\nDictate something and tap Save! 💾",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.6,
                  color: ThemedColors.fg(const Color(0xFF9CA3AF)),
                ),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _notes.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final note = _notes[index];
                  return Container(
                    decoration: BoxDecoration(
                      color: ThemedColors.bg(const Color(0xFFF9FAFB)),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
                    ),
                    child: ListTile(
                      onTap: () => widget.onOpen(note),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      title: Text(
                        note.title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: ThemedColors.fg(const Color(0xFF333333)),
                        ),
                      ),
                      subtitle: Text(
                        '${note.wordCount} words · ${_formatDate(note.savedAt)}',
                        style: TextStyle(
                          fontSize: 13,
                          color: ThemedColors.fg(const Color(0xFF9CA3AF)),
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: 'Delete',
                        icon: Icon(Icons.delete_outline,
                            color: ThemedColors.fg(const Color(0xFFDC2626))),
                        onPressed: () => _delete(note),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  static String _formatDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    final difference = today.difference(day).inDays;

    if (difference == 0) {
      final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
      final minute = date.minute.toString().padLeft(2, '0');
      return '$hour:$minute ${date.hour < 12 ? 'am' : 'pm'}';
    }
    if (difference == 1) return 'Yesterday';
    if (difference < 7) return '$difference days ago';
    return '${date.day}/${date.month}/${date.year}';
  }
}
