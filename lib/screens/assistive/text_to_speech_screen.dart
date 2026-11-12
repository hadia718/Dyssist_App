// lib/screens/assistive/text_to_speech_screen.dart
//
// Use case 4.3 — "Use Text to Speech".
//
// The child types, pastes or uploads text, picks a voice (male/female) and a
// speed (slow/normal/fast), presses play, and follows along while each word is
// highlighted as it is spoken.
//
// Highlighting is driven by the engine's own word-progress events where those
// exist (Android 8+, iOS, web). Where they don't — Windows, older Androids,
// some third-party engines — an estimated ticker takes over so the highlight
// still tracks the reading instead of sitting frozen. The first real progress
// event cancels the estimate, so the two never fight over the highlight.

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../providers/accessibility_provider.dart';
import '../../services/document_text_service.dart';
import '../../services/tts_service.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';

import '../../theme/themed_colors.dart';
enum _Mode { idle, playing, paused }

/// One spoken word, with where it sits in the full text so engine progress
/// offsets can be mapped back onto it.
class _Word {
  final String text;
  final int start;
  final int end;
  const _Word(this.text, this.start, this.end);
}

class TextToSpeechScreen extends StatefulWidget {
  /// Text to open with, already filled in. Used when another tool hands its
  /// work over — the Speech to Text tool's "read it back to me", for example.
  final String? initialText;

  const TextToSpeechScreen({super.key, this.initialText});

  @override
  State<TextToSpeechScreen> createState() => _TextToSpeechScreenState();
}

class _TextToSpeechScreenState extends State<TextToSpeechScreen> {
  final _controller = TextEditingController();
  final _tts = TtsService();
  final _readerScroll = ScrollController();
  final _currentWordKey = GlobalKey();

  _Mode _mode = _Mode.idle;
  TtsGender _gender = TtsGender.female;
  /// Starts from the reading speed saved in Audio Settings.
  String _selectedSpeed = _speedFromPrefs();

  static String _speedFromPrefs() {
    final speed = AccessibilityProvider.instance.active.readingSpeed;
    if (speed < 0.33) return 'slow';
    if (speed > 0.66) return 'fast';
    return 'normal';
  }

  /// Words of [_sourceText], and the one being spoken right now (-1 = none).
  List<_Word> _words = const [];
  List<List<int>> _lines = const [];
  String _sourceText = '';
  int _currentWord = -1;

  /// Where in the full text the current utterance began — progress offsets
  /// are relative to what was handed to speak(), not to the whole passage.
  int _speakBase = 0;

  Timer? _estimator;
  bool _sawNativeProgress = false;

  static const _voices = [
    (TtsGender.female, '👩 Female'),
    (TtsGender.male, '👨 Male'),
  ];

  static const _speeds = [
    ('slow', '🐢 Turtle (Slow)'),
    ('normal', '🚶 Normal'),
    ('fast', '🐇 Rabbit (Fast)'),
  ];

  double get _rate => switch (_selectedSpeed) {
    'slow' => TtsRate.slow,
    'fast' => TtsRate.fast,
    _ => TtsRate.normal,
  };

  /// How much faster/slower than normal the chosen speed is, used to pace the
  /// estimated highlight when the engine reports no progress of its own.
  double get _paceFactor => switch (_selectedSpeed) {
    'slow' => 0.4,
    'fast' => 1.8,
    _ => 1.0,
  };

  @override
  void initState() {
    super.initState();

    context.read<CompanionController>().updateScreenContext({
      'screen': 'text_to_speech',
    });

    final handedOver = widget.initialText?.trim();
    if (handedOver != null && handedOver.isNotEmpty) {
      _controller.text = handedOver;
      _buildWords(handedOver);
    }

    _tts.onProgress = _handleProgress;
    _tts.onComplete = _handleComplete;
    _tts.onError = _handleError;
    // Warm the engine up so the first press of play isn't the thing that
    // waits for the platform channel.
    _tts.init();
  }

  @override
  void dispose() {
    _estimator?.cancel();
    _tts.stop();
    _controller.dispose();
    _readerScroll.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────
  // TEXT → WORDS
  // ─────────────────────────────────────────
  void _buildWords(String text) {
    final words = <_Word>[];
    final lines = <List<int>>[];
    var line = <int>[];

    for (final match in RegExp(r'\S+|\n').allMatches(text)) {
      if (match[0] == '\n') {
        lines.add(line);
        line = <int>[];
        continue;
      }
      line.add(words.length);
      words.add(_Word(match[0]!, match.start, match.end));
    }
    lines.add(line);

    _words = words;
    _lines = lines;
    _sourceText = text;
  }

  /// The word containing [offset], searching forward from the current one
  /// because progress only ever moves ahead within an utterance.
  int _wordAt(int offset) {
    if (_words.isEmpty) return -1;
    final from = _currentWord < 0 ? 0 : _currentWord;
    for (var i = from; i < _words.length; i++) {
      if (offset < _words[i].end) return i;
    }
    for (var i = 0; i < from; i++) {
      if (offset < _words[i].end) return i;
    }
    return _words.length - 1;
  }

  // ─────────────────────────────────────────
  // PLAYBACK
  // ─────────────────────────────────────────
  Future<void> _handlePlay() async {
    final text = _controller.text;
    if (text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter some text first! 📝')),
      );
      return;
    }
    FocusScope.of(context).unfocus();

    if (_sourceText != text || _words.isEmpty) {
      _buildWords(text);
      _currentWord = -1;
    }
    if (_words.isEmpty) return;

    // Resuming picks up at the word that was highlighted when paused.
    final startWord =
    (_mode == _Mode.paused && _currentWord >= 0) ? _currentWord : 0;
    final base = _words[startWord].start;

    setState(() {
      _mode = _Mode.playing;
      _currentWord = startWord;
      _speakBase = base;
    });
    _scrollToCurrent();

    await _tts.configure(gender: _gender, rate: _rate);
    if (!mounted || _mode != _Mode.playing) return;

    _sawNativeProgress = false;
    _startEstimator(startWord);
    await _tts.speak(text.substring(base));
  }

  Future<void> _handlePause() async {
    _estimator?.cancel();
    setState(() => _mode = _Mode.paused);
    await _tts.stop();
  }

  Future<void> _handleStop() async {
    _estimator?.cancel();
    setState(() {
      _mode = _Mode.idle;
      _currentWord = -1;
    });
    await _tts.stop();
  }

  void _handleProgress(int start, int end) {
    if (!mounted || _mode != _Mode.playing) return;
    _sawNativeProgress = true;
    _estimator?.cancel();

    final index = _wordAt(_speakBase + start);
    if (index < 0 || index == _currentWord) return;
    setState(() => _currentWord = index);
    _scrollToCurrent();
  }

  void _handleComplete() {
    // A deliberate pause/stop already moved us out of "playing", and on some
    // platforms it also fires this handler — ignore it in that case.
    if (!mounted || _mode != _Mode.playing) return;
    _estimator?.cancel();
    setState(() {
      _mode = _Mode.idle;
      _currentWord = -1;
    });
  }

  void _handleError(String message) {
    debugPrint('[TextToSpeech] engine error: $message');
    if (!mounted) return;
    _estimator?.cancel();
    setState(() {
      _mode = _Mode.idle;
      _currentWord = -1;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Sorry, the voice isn't working right now. 😕"),
      ),
    );
  }

  // ─── Estimated highlighting (fallback) ───
  void _startEstimator(int fromWord) {
    _estimator?.cancel();
    // Wait a beat first: if the engine reports real progress, that wins and
    // this never runs.
    _estimator = Timer(
      const Duration(milliseconds: 900),
          () => _estimateTick(fromWord),
    );
  }

  void _estimateTick(int index) {
    if (!mounted || _mode != _Mode.playing || _sawNativeProgress) return;
    if (index >= _words.length) {
      _handleComplete();
      return;
    }
    if (index != _currentWord) {
      setState(() => _currentWord = index);
      _scrollToCurrent();
    }
    _estimator = Timer(
      _estimatedDuration(_words[index].text),
          () => _estimateTick(index + 1),
    );
  }

  Duration _estimatedDuration(String word) {
    final ms = (90 + 62 * word.length) / _paceFactor;
    return Duration(milliseconds: ms.round());
  }

  void _scrollToCurrent() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _currentWordKey.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.4,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  // ─────────────────────────────────────────
  // UPLOAD
  // ─────────────────────────────────────────
  /// Accepts text files, documents (PDF, Word, PowerPoint, OpenDocument,
  /// EPUB…) and photos of text — see DocumentTextService.
  Future<void> _handleUpload() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: DocumentTextService.pickerType,
        allowedExtensions: DocumentTextService.pickerExtensions,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        _toast("That file looks empty — try another one. 📄");
        return;
      }

      _toast('Reading ${file.name}… 📖');
      final content = await DocumentTextService.extract(
        name: file.name,
        bytes: bytes,
        path: kIsWeb ? null : file.path,
      );
      if (!mounted) return;

      await _handleStop();
      setState(() {
        _controller.text = content;
        _buildWords(content);
      });
      _toast('Loaded ${file.name} 📄');
    } on DocumentReadException catch (e) {
      _toast(e.message);
    } catch (e) {
      debugPrint('[TextToSpeech] upload failed: $e');
      _toast("Couldn't open that file. 😕");
    }
  }

  Future<void> _handleClear() async {
    await _handleStop();
    setState(() {
      _controller.clear();
      _words = const [];
      _lines = const [];
      _sourceText = '';
    });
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
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              ThemedColors.bg(const Color(0xFFFCE7F3)),
              ThemedColors.bg(const Color(0xFFE8F4FD)),
              ThemedColors.bg(const Color(0xFFF3E8FF)),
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
                      _mode == _Mode.idle
                          ? _buildTextInput()
                          : _buildReadingPane(),
                      const SizedBox(height: 12),
                      _buildSourceButtons(),
                      const SizedBox(height: 24),
                      _buildVoiceSection(),
                      const SizedBox(height: 16),
                      _buildSpeedSection(),
                      const SizedBox(height: 24),
                      _buildPlayButton(),
                      if (_mode != _Mode.idle) ...[
                        const SizedBox(height: 12),
                        _buildStopButton(),
                      ],
                      const SizedBox(height: 16),
                      Center(
                        child: Text(
                          _mode == _Mode.idle
                              ? '💡 Tip: You can change the voice and speed anytime!'
                              : '💡 Follow the highlighted word as you listen!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 14,
                              color: ThemedColors.fg(const Color(0xFF6B7280)),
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
        color: ThemedColors.bg(Colors.white).withOpacity(0.95),
        border: Border(
            bottom: BorderSide(
                color: ThemedColors.line(const Color(0xFFE2E8F0)).withOpacity(0.6))),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back,
                color: ThemedColors.fg(const Color(0xFFEC4899)), size: 26),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text('Text to Speech 🔊',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFF333333)))),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // TEXT INPUT
  // ─────────────────────────────────────────
  BoxDecoration get _cardDecoration => BoxDecoration(
    color: ThemedColors.bg(Colors.white),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
    boxShadow: [
      BoxShadow(
          color: ThemedColors.bg(const Color(0xFFEC4899)).withOpacity(0.2),
          blurRadius: 24,
          offset: const Offset(0, 8)),
      BoxShadow(
          color: ThemedColors.bg(Colors.black).withOpacity(0.08),
          blurRadius: 12,
          offset: const Offset(0, 4)),
    ],
  );

  Widget _buildTextInput() {
    return Container(
      decoration: _cardDecoration,
      padding: const EdgeInsets.all(4),
      child: TextField(
        controller: _controller,
        maxLines: null,
        minLines: 8,
        style: TextStyle(
            fontSize: 18,
            color: ThemedColors.fg(const Color(0xFF333333)),
            height: 1.8),
        decoration: InputDecoration(
          hintText:
          'Type or paste text here to hear it read out loud! 📝',
          hintStyle:
          TextStyle(color: ThemedColors.fg(const Color(0xFF9CA3AF)), fontSize: 16),
          contentPadding: const EdgeInsets.all(16),
          border: InputBorder.none,
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // READING PANE (highlights the spoken word)
  // ─────────────────────────────────────────
  Widget _buildReadingPane() {
    return Container(
      height: 280,
      width: double.infinity,
      decoration: _cardDecoration,
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        controller: _readerScroll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _mode == _Mode.playing ? Icons.volume_up : Icons.pause_circle,
                  size: 18,
                  color: ThemedColors.fg(const Color(0xFFEC4899)),
                ),
                const SizedBox(width: 6),
                Text(
                  _mode == _Mode.playing ? 'Reading…' : 'Paused',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: ThemedColors.fg(const Color(0xFFEC4899))),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final line in _lines)
              if (line.isEmpty)
                const SizedBox(height: 12)
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Wrap(
                    spacing: 2,
                    runSpacing: 4,
                    children: [for (final i in line) _buildWordChip(i)],
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildWordChip(int index) {
    final isCurrent = index == _currentWord;
    final isRead = _currentWord >= 0 && index < _currentWord;

    return Container(
      key: isCurrent ? _currentWordKey : null,
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
      decoration: isCurrent
          ? BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFFDE047)),
        borderRadius: BorderRadius.circular(6),
      )
          : null,
      child: Text(
        _words[index].text,
        style: TextStyle(
          fontSize: 19,
          height: 1.5,
          fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
          color: isCurrent
              ? ThemedColors.fg(const Color(0xFF1F2937))
              : isRead
              ? ThemedColors.fg(const Color(0xFF9CA3AF))
              : ThemedColors.fg(const Color(0xFF333333)),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // UPLOAD / CLEAR
  // ─────────────────────────────────────────
  Widget _buildSourceButtons() {
    final enabled = _mode == _Mode.idle;
    return Row(
      children: [
        Expanded(
          child: _smallButton(
            icon: Icons.upload_file_outlined,
            label: 'Upload a file',
            color: ThemedColors.bg(const Color(0xFF6366F1)),
            onTap: enabled ? _handleUpload : null,
          ),
        ),
        const SizedBox(width: 12),
        _smallButton(
          icon: Icons.backspace_outlined,
          label: 'Clear',
          color: ThemedColors.fg(const Color(0xFF9CA3AF)),
          onTap: enabled ? _handleClear : null,
        ),
      ],
    );
  }

  Widget _smallButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback? onTap,
  }) {
    final active = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: ThemedColors.bg(Colors.white).withOpacity(active ? 1 : 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: active ? color.withOpacity(0.4) : ThemedColors.line(const Color(0xFFE5E7EB)),
              width: 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 20, color: active ? color : ThemedColors.fg(const Color(0xFFD1D5DB))),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color:
                    active ? ThemedColors.fg(const Color(0xFF333333)) : ThemedColors.fg(const Color(0xFF9CA3AF))),
              ),
            ),
          ],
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
        Text('🎭 Voice',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: ThemedColors.fg(const Color(0xFF333333)))),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _voices.map((v) {
              final isSelected = _gender == v.$1;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => _selectVoice(v.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? ThemedColors.bg(const Color(0xFFEC4899))
                          : ThemedColors.bg(Colors.white),
                      borderRadius: BorderRadius.circular(12),
                      border: isSelected
                          ? null
                          : Border.all(
                          color: ThemedColors.line(const Color(0xFFE5E7EB)),
                          width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: isSelected
                              ? ThemedColors.bg(const Color(0xFFEC4899))
                              .withOpacity(0.3)
                              : ThemedColors.bg(Colors.black).withOpacity(0.05),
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
                                ? ThemedColors.fg(Colors.white)
                                : ThemedColors.fg(const Color(0xFF333333)))),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  /// Changing voice or speed mid-sentence restarts the current sentence with
  /// the new setting, which is far less confusing than having it only take
  /// effect the next time play is pressed.
  Future<void> _selectVoice(TtsGender gender) async {
    if (_gender == gender) return;
    setState(() => _gender = gender);
    await _restartIfPlaying();
  }

  Future<void> _selectSpeed(String speed) async {
    if (_selectedSpeed == speed) return;
    setState(() => _selectedSpeed = speed);
    await _restartIfPlaying();
  }

  Future<void> _restartIfPlaying() async {
    if (_mode != _Mode.playing) return;
    _estimator?.cancel();
    // Keep the highlight where it is and carry on from that word.
    setState(() => _mode = _Mode.paused);
    await _tts.stop();
    if (!mounted) return;
    await _handlePlay();
  }

  // ─────────────────────────────────────────
  // SPEED SECTION
  // ─────────────────────────────────────────
  Widget _buildSpeedSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('⚡ Speed',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: ThemedColors.fg(const Color(0xFF333333)))),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _speeds.map((s) {
              final isSelected = _selectedSpeed == s.$1;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => _selectSpeed(s.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? ThemedColors.bg(const Color(0xFF6366F1))
                          : ThemedColors.bg(Colors.white),
                      borderRadius: BorderRadius.circular(12),
                      border: isSelected
                          ? null
                          : Border.all(
                          color: ThemedColors.line(const Color(0xFFE5E7EB)),
                          width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: isSelected
                              ? ThemedColors.bg(const Color(0xFF6366F1))
                              .withOpacity(0.3)
                              : ThemedColors.bg(Colors.black).withOpacity(0.05),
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
                                ? ThemedColors.fg(Colors.white)
                                : ThemedColors.fg(const Color(0xFF333333)))),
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
  // PLAY / STOP BUTTONS
  // ─────────────────────────────────────────
  Widget _buildPlayButton() {
    final isPlaying = _mode == _Mode.playing;
    return GestureDetector(
      onTap: isPlaying ? _handlePause : _handlePlay,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isPlaying
                ? [ThemedColors.bg(const Color(0xFFF59E0B)), ThemedColors.bg(const Color(0xFFD97706))]
                : [
              ThemedColors.bg(const Color(0xFFEC4899)),
              ThemedColors.bg(const Color(0xFFDB2777))
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: isPlaying
                  ? ThemedColors.bg(const Color(0xFFF59E0B)).withOpacity(0.4)
                  : ThemedColors.bg(const Color(0xFFEC4899)).withOpacity(0.4),
              blurRadius: 32,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isPlaying ? Icons.pause : Icons.play_arrow,
              color: ThemedColors.fg(Colors.white),
              size: 32,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                isPlaying
                    ? '⏸️ PAUSE AUDIO'
                    : _mode == _Mode.paused
                    ? '▶️ RESUME AUDIO'
                    : '▶️ PLAY AUDIO',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: ThemedColors.fg(Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStopButton() {
    return GestureDetector(
      onTap: _handleStop,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: ThemedColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.stop_circle_outlined,
                color: ThemedColors.fg(const Color(0xFF6B7280)), size: 22),
            const SizedBox(width: 8),
            Flexible(
              child: Text('STOP & EDIT TEXT',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: ThemedColors.fg(const Color(0xFF6B7280)))),
            ),
          ],
        ),
      ),
    );
  }
}
