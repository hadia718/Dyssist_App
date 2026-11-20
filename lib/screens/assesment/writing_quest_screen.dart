// lib/screens/assesment/writing_quest_screen.dart
//
// Writing Quest assessment screen.
// Flow: grade-matched task (dictation / copying) → camera/gallery → preview
// → analyze → results

import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/writing_api_service.dart';
import '../../services/writing_assessment_service.dart';
import '../../services/notification_service.dart';
import '../../services/writing_passages.dart';
import '../../services/child_service.dart';
import '../../services/tts_service.dart';
import 'writing_results_screen.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';
import '../../theme/app_theme.dart' show AppNav;
import '../../app_router.dart';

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
  // ── State ─────────────────────────────────────────────────────
  Uint8List? _selectedImage; // bytes: works on mobile and web/desktop
  bool _isAnalyzing = false;
  String? _error;
  String? _qualityWarning; // non-null when backend flags image quality
  double _progress = 0;

  String? _childId;
  String? _childName;
  int? _childAge;

  // Grade-matched task. Dictation is the default; copying is the fallback
  // when the phone cannot speak.
  GradeBand _band = GradeBand.grade2;
  WritingTask _task = WritingTask.dictation;

  // Dictation playback
  final TtsService _tts = TtsService();
  int? _playingSentence;   // index of the sentence being read, null = idle
  int _playToken = 0;      // bumping this cancels a running playback
  bool _ttsFailed = false;

  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;

  final ImagePicker _picker = ImagePicker();

  void _reportWritingContext() {
    if (!mounted) return;
    String stage;
    if (_isAnalyzing) {
      stage = 'Child\'s writing photo is being analyzed. Please wait.';
    } else if (_error != null) {
      stage = 'Something went wrong analyzing the writing photo: $_error';
    } else if (_qualityWarning != null) {
      stage = 'Photo was accepted but flagged as low quality: $_qualityWarning';
    } else if (_selectedImage != null) {
      stage = 'Child took/picked a photo of their writing and can now submit it for analysis.';
    } else {
      stage = _task == WritingTask.dictation
          ? 'Child is doing a dictation: listening to sentences read aloud and '
              'writing them on paper, then taking a photo of what they wrote.'
          : 'Child is looking at the writing prompt and needs to copy it by hand, '
              'then take a photo of what they wrote.';
    }
    context.read<CompanionController>().updateScreenContext({
      'screen': 'writing_quest',
      'is_analyzing': _isAnalyzing,
      'has_photo': _selectedImage != null,
      'description': stage,
    });
  }

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 1.0, end: 1.07).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );
    _tts.onError = (_) {
      if (mounted) setState(() => _ttsFailed = true);
    };
    _tts.init();
    _reportWritingContext();
    _loadChild();
  }

  @override
  void dispose() {
    _playToken++;
    _tts.onComplete = null;
    _tts.onError = null;
    _tts.stop();
    _pulseCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadChild() async {
    try {
      // Prefer the child the app is already using (a parent may have several).
      final child = await childService.ensureCurrentChild() ??
          await writingAssessmentService.getCurrentChild();
      if (mounted && child != null) {
        setState(() {
          _childId   = child['id'] as String?;
          _childName = child['name'] as String?;
          _childAge  = (child['age'] as num?)?.toInt();
          _band      = WritingPassages.resolveGradeBand(child);
        });
        _reportWritingContext();
      }
    } catch (_) {
      // Keep the default band; the quest still works.
    }
  }

  // ── Dictation playback ────────────────────────────────────────

  /// Reads one sentence chunk by chunk, pausing after each chunk so the child
  /// has time to write. Tapping again while playing stops it.
  Future<void> _playSentence(int index) async {
    if (_playingSentence == index) {
      _stopPlayback();
      return;
    }
    final token = ++_playToken;
    await _tts.stop();
    final chunks = WritingPassages.dictationFor(_band)[index];

    setState(() { _playingSentence = index; _ttsFailed = false; });
    try {
      await _tts.configure(gender: TtsGender.female, rate: TtsRate.slow);
      for (var i = 0; i < chunks.length; i++) {
        if (!mounted || token != _playToken) return;
        await _speakAndWait(chunks[i]);
        if (!mounted || token != _playToken) return;
        // Writing time: a beat, plus a little per word just spoken.
        final words = chunks[i].split(' ').length;
        await Future.delayed(Duration(milliseconds: 1200 + 450 * words));
      }
    } catch (_) {
      if (mounted) setState(() => _ttsFailed = true);
    } finally {
      if (mounted && token == _playToken) {
        setState(() => _playingSentence = null);
      }
    }
  }

  /// Speaks [text] and returns when the engine reports completion
  /// (or after a safety timeout, since some engines never call back).
  Future<void> _speakAndWait(String text) async {
    final done = Completer<void>();
    _tts.onComplete = () { if (!done.isCompleted) done.complete(); };
    await _tts.speak(text);
    final safety = Duration(milliseconds: 3000 + 700 * text.split(' ').length);
    await done.future.timeout(safety, onTimeout: () {});
  }

  void _stopPlayback() {
    _playToken++;
    _tts.stop();
    if (mounted) setState(() => _playingSentence = null);
  }

  void _switchTask(WritingTask t) {
    if (t == _task) return;
    _stopPlayback();
    setState(() => _task = t);
    _reportWritingContext();
  }

  // ── Image picking ─────────────────────────────────────────────

  /// image_picker can open a camera on phones/tablets and in browsers, but
  /// not in native Windows/macOS/Linux builds - there, go straight to files.
  bool get _cameraSupported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  void _showImageSourceSheet() {
    if (!_cameraSupported) {
      _pickImage(ImageSource.gallery);
      return;
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _ImageSourceSheet(
        onCamera:  () { Navigator.pop(context); _pickImage(ImageSource.camera);  },
        onGallery: () { Navigator.pop(context); _pickImage(ImageSource.gallery); },
      ),
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final xfile = await _picker.pickImage(
        source: source,
        imageQuality: 90,
        preferredCameraDevice: CameraDevice.rear,
      );
      if (xfile == null) return;
      final bytes = await xfile.readAsBytes();
      if (!mounted) return;
      setState(() {
        _selectedImage = bytes;
        _progress = 50;
        _error = null;
      });
      _reportWritingContext();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not pick image: $e');
        _reportWritingContext();
      }
    }
  }

  // ── Analysis ──────────────────────────────────────────────────

  Future<void> _analyze() async {
    if (_selectedImage == null || _isAnalyzing) return;
    setState(() { _isAnalyzing = true; _error = null; _qualityWarning = null; });
    _reportWritingContext();

    try {
      final result = await WritingApiService.analyzeWriting(
        imageBytes: _selectedImage!,
      );

      if (!mounted) return;

      // ── Image quality gate ───────────────────────────────────
      final quality = result.imageQuality;

      if (quality == 'too_dark' || quality == 'blurry') {
        // Hard block — results would be unreliable
        final reason = quality == 'blurry'
            ? 'Image is too blurry'
            : 'Image is too dark';
        _showRetakeDialog(reason);
        return;
      }

      if (quality == 'too_light') {
        // Soft warning — allow proceeding but flag it
        setState(() => _qualityWarning =
        '⚠️ Image looks overexposed. Results may be less accurate.');
        _reportWritingContext();
      }

      // ── Proceed to results ───────────────────────────────────
      // Save to Supabase (non-blocking)
      writingAssessmentService.saveResult(result: result).ignore();

      // Notify parent + linked teachers (non-blocking)
      NotificationService.sendAssessmentNotification(
        childId:        _childId,
        assessmentType: 'Writing Quest',
        score:          (result.dyslexiaProbability * 100).round(),
        riskLevel:      result.riskLevel,
      );

      Navigator.of(context).push(MaterialPageRoute(
        settings: const RouteSettings(name: AppRoutes.writingResults),
        builder: (_) => WritingResultsScreen(
          result:    result,
          childName: _childName,
          childAge:  _childAge,
          onComplete: widget.onComplete,
        ),
      ));
    } on WritingApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Unexpected error: $e');
    } finally {
      if (mounted) setState(() => _isAnalyzing = false);
      _reportWritingContext();
    }
  }

  void _showRetakeDialog(String reason) {
    setState(() => _isAnalyzing = false);
    _reportWritingContext();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Text('📷', style: TextStyle(fontSize: 24)),
            SizedBox(width: 10),
            Expanded(
              child: Text('Retake Photo',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$reason — the AI cannot reliably analyze this image.',
              style: const TextStyle(fontSize: 14, color: Color(0xFF6B7280), height: 1.5),
            ),
            const SizedBox(height: 12),
            const Text('Tips:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 6),
            ...const [
              '• Use natural or bright indoor light',
              '• Hold the camera steady directly above the paper',
              '• Make sure all writing fits in the frame',
            ].map((t) => Padding(
              padding: EdgeInsets.only(bottom: 4),
              child: Text(t, style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
            )),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () { Navigator.pop(context); },
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              setState(() => _selectedImage = null);
              _showImageSourceSheet();
            },
            icon: const Icon(Icons.camera_alt_rounded, size: 18),
            label: const Text('Retake'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────

  Future<void> _handleBack() async {
    if (_selectedImage == null && !_isAnalyzing) {
      widget.onBack();
      return;
    }
    final leave = await AppNav.confirm(
      context,
      title: 'Leave activity?',
      message: 'Your photo has not been checked yet. You will need to start again.',
      confirmLabel: 'Leave',
      cancelLabel: 'Keep going',
    );
    if (leave && mounted) widget.onBack();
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
      backgroundColor: const Color(0xFFF8F9FC),
      body: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    children: [
                      _buildPromptCard(),
                      const SizedBox(height: 16),
                      _buildInstructions(),
                      const SizedBox(height: 16),
                      _selectedImage == null
                          ? _buildCameraButton()
                          : _buildPreview(),
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        _buildError(),
                      ],
                      if (_qualityWarning != null) ...[
                        const SizedBox(height: 12),
                        _buildQualityWarning(),
                      ],
                      const SizedBox(height: 16),
                      _buildTip(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────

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
                    onPressed: _handleBack,
                    icon: const Icon(Icons.arrow_back_ios_new_rounded,
                        color: Color(0xFF6366F1)),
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
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: _progress / 100),
              duration: const Duration(milliseconds: 500),
              builder: (_, v, __) => LinearProgressIndicator(
                value: v,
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

  // ── Task card (dictation / copying) ────────────────────────────

  Widget _buildPromptCard() =>
      _task == WritingTask.dictation ? _buildDictationCard() : _buildCopyCard();

  BoxDecoration get _taskCardDecoration => BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFF6B9D), Color(0xFFC06FD9)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFF6B9D).withValues(alpha: 0.3),
            blurRadius: 28,
            offset: const Offset(0, 8),
          ),
        ],
      );

  Widget _buildDictationCard() {
    final sentences = WritingPassages.dictationFor(_band);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: _taskCardDecoration,
      child: Column(
        children: [
          const Text('🎧', style: TextStyle(fontSize: 44)),
          const SizedBox(height: 10),
          const Text(
            'Listen and Write',
            style: TextStyle(
              fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${WritingPassages.bandLabel(_band)} • tap a sentence to hear it',
            style: const TextStyle(fontSize: 13, color: Colors.white70),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < sentences.length; i++) ...[
            _buildSentenceRow(i),
            if (i < sentences.length - 1) const SizedBox(height: 8),
          ],
          const SizedBox(height: 10),
          const Text(
            'Write each sentence on its own line — take your time!',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.white70),
          ),
          if (_ttsFailed) ...[
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => _switchTask(WritingTask.copying),
              child: const Text(
                "Can't hear the voice? Copy a sentence instead",
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSentenceRow(int i) {
    final playing = _playingSentence == i;
    return Material(
      color: Colors.white.withValues(alpha: playing ? 0.35 : 0.2),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _playSentence(i),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(
                playing ? Icons.stop_circle_rounded : Icons.play_circle_fill_rounded,
                color: Colors.white, size: 32,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  playing ? 'Listen… and write' : 'Sentence ${i + 1}',
                  style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white,
                  ),
                ),
              ),
              if (!playing)
                const Text('Tap to hear',
                    style: TextStyle(fontSize: 12, color: Colors.white70)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCopyCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: _taskCardDecoration,
      child: Column(
        children: [
          const Text('✏️', style: TextStyle(fontSize: 44)),
          const SizedBox(height: 10),
          const Text(
            'Copy This Passage',
            style: TextStyle(
              fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              WritingPassages.copyingFor(_band),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Write it on paper — take your time!',
            style: TextStyle(fontSize: 13, color: Colors.white70),
          ),
          TextButton(
            onPressed: () => _switchTask(WritingTask.dictation),
            child: const Text(
              'Switch to Listen and Write',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  // ── Instructions ──────────────────────────────────────────────

  Widget _buildInstructions() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // FIX: Added 0.06 for a soft, professional card shadow
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '📋 How it works:',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF333333),
            ),
          ),
          const SizedBox(height: 10),
          ...[
            _task == WritingTask.dictation
                ? ('🎧', 'Tap a sentence, listen, and write it on paper. Tap again to hear it once more')
                : ('✍️', 'Copy the passage above on a blank piece of paper'),
            ('📐', 'Write in your normal handwriting — no special effort'),
            ('📸', 'Take a clear photo of your writing when done'),
            ('🤖', 'Our AI will analyze your handwriting patterns'),
          ].map((step) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(step.$1, style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    step.$2,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFF6B7280),
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          )),
        ],
      ),
    );
  }

  // ── Camera button ─────────────────────────────────────────────

  Widget _buildCameraButton() {
    return ScaleTransition(
      scale: _pulseAnim,
      child: GestureDetector(
        onTap: _showImageSourceSheet,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 160),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                // FIX: Added 0.3 for a glowing button shadow
                color: const Color(0xFF6366F1).withValues(alpha: 0.3),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.camera_alt_rounded, color: Colors.white, size: 56),
              SizedBox(height: 12),
              Text(
                '📸 Take / Upload Photo',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Camera or Gallery',
                style: TextStyle(fontSize: 13, color: Colors.white70),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Preview ───────────────────────────────────────────────────

  Widget _buildPreview() {
    return Column(
      children: [
        // Image thumbnail
        Container(
          height: 240,
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                // FIX: Added 0.08 for image drop shadow
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.memory(
              _selectedImage!,
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Action row
        Row(
          children: [
            // Retake button
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isAnalyzing ? null : _showImageSourceSheet,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retake'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  side: const BorderSide(color: Color(0xFF6366F1), width: 2),
                  foregroundColor: const Color(0xFF6366F1),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),

            // Analyze button
            Expanded(
              flex: 2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: _isAnalyzing
                      ? const LinearGradient(
                    colors: [Color(0xFF9CA3AF), Color(0xFF6B7280)],
                  )
                      : const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFFF6B9D), Color(0xFFC06FD9)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: _isAnalyzing
                      ? []
                      : [
                    BoxShadow(
                      // FIX: Added 0.3 for a glowing button shadow
                      color: const Color(0xFFFF6B9D).withValues(alpha: 0.3),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ElevatedButton.icon(
                  onPressed: _isAnalyzing ? null : _analyze,
                  icon: _isAnalyzing
                      ? const SizedBox(
                    width: 18, height: 18,
                    child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2.5,
                    ),
                  )
                      : const Icon(Icons.auto_awesome_rounded,
                      color: Colors.white, size: 20),
                  label: Text(
                    _isAnalyzing ? 'Analyzing…' : 'Analyze Writing',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Error ─────────────────────────────────────────────────────

  Widget _buildError() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEA),
        borderRadius: BorderRadius.circular(12),
        // FIX: Added 0.4 for error border
        border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded,
              color: Color(0xFFEF4444), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _error!,
              style: const TextStyle(
                fontSize: 13, color: Color(0xFFEF4444), height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Quality warning ──────────────────────────────────────────

  Widget _buildQualityWarning() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Text('⚠️', style: TextStyle(fontSize: 20)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _qualityWarning!,
              style: const TextStyle(
                fontSize: 13, color: Color(0xFF92400E), height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Tip ───────────────────────────────────────────────────────

  Widget _buildTip() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD8B4FE), width: 1.5),
      ),
      child: const Row(
        children: [
          Text('💡', style: TextStyle(fontSize: 24)),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Tip: Place paper flat in good lighting. Make sure all writing is visible and in focus.',
              style: TextStyle(
                fontSize: 13, color: Color(0xFF6B7280), height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Image source bottom sheet ────────────────────────────────────────────────

class _ImageSourceSheet extends StatelessWidget {
  final VoidCallback onCamera;
  final VoidCallback onGallery;

  const _ImageSourceSheet({required this.onCamera, required this.onGallery});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40, height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFFE5E7EB),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Choose Photo Source',
            style: TextStyle(
              fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF333333),
            ),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                _SourceOption(
                  icon: Icons.camera_alt_rounded,
                  label: 'Camera',
                  color: const Color(0xFF6366F1),
                  onTap: onCamera,
                ),
                const SizedBox(width: 12),
                _SourceOption(
                  icon: Icons.photo_library_rounded,
                  label: 'Gallery',
                  color: const Color(0xFF10B981),
                  onTap: onGallery,
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
        ],
      ),
    );
  }
}

class _SourceOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _SourceOption({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 24),
          decoration: BoxDecoration(
            // FIX: Added 0.1 for tinted background
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(16),
            // FIX: Added 0.3 for a slightly darker tinted border
            border: Border.all(color: color.withValues(alpha: 0.3), width: 1.5),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 36),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w600, color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}