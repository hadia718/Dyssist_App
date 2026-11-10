// lib/screens/assesment/quick_naming_screen.dart
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import '../../services/ran_api_service.dart';
import 'ran_results_widget.dart';
import '../../services/ran_storage_service.dart';
import '../../services/auth_service.dart';
import '../../services/supabase_client.dart';
import '../../services/notification_service.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';
import '../../theme/app_theme.dart' show AppNav;

enum _Phase { categorySelect, ready, recording, analyzing, results, timedDone }

class _Category {

  final String id, name, emoji;
  final List<String> items;
  final bool aiPowered;
  const _Category(this.id, this.name, this.emoji, this.items, {this.aiPowered = false});
}


class QuickNamingScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onComplete;
  const QuickNamingScreen({super.key, required this.onBack, required this.onComplete});
  @override
  State<QuickNamingScreen> createState() => _QuickNamingScreenState();
}

class _QuickNamingScreenState extends State<QuickNamingScreen> with TickerProviderStateMixin {
  static const _categories = [
    _Category('colors', 'Colors', '🎨',
        ['red','blue','green','yellow','orange','purple','pink','black','white','brown'],
        aiPowered: true),
    _Category('animals', 'Animals', '🦁',
        ['cat','dog','bird','fish','horse','cow','pig','lion','tiger','bear'],
        aiPowered: true),
    _Category('shapes',  'Shapes',  '⭐',
        ['circle','square','triangle','star','diamond','rectangle','oval','heart'],
        aiPowered: true),
  ];

  _Category? _cat;
  _Phase _phase = _Phase.categorySelect;
  List<String> _targetItems = [];
  RanResult? _result;
  String? _errorMsg;

  String? _childId;
  String? _childName;
  int _studentAge = 9;

  // Recordings
  final _recorder = AudioRecorder();
  String? _recordingPath;

  // Animations
  late AnimationController _progressCtrl;
  late Animation<double> _progressAnim;
  late AnimationController _lightCtrl;
  late Animation<double> _lightScale;
  late List<AnimationController> _waveCtrl;
  late List<Animation<double>> _waveScale;

  @override
  void initState() {
    super.initState();
    _progressCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _progressAnim = Tween<double>(begin: 0.15, end: 0.15).animate(_progressCtrl);
    _lightCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
    _lightScale = Tween<double>(begin: 1.0, end: 1.25).animate(CurvedAnimation(parent: _lightCtrl, curve: Curves.easeInOut));
    _waveCtrl = List.generate(5, (i) => AnimationController(vsync: this, duration: const Duration(milliseconds: 450))..repeat(reverse: true));
    _waveScale = _waveCtrl.asMap().entries.map((e) {
      Future.delayed(Duration(milliseconds: e.key * 90), () {
        if (mounted) { e.value.repeat(reverse: true); }
      });
      return Tween<double>(begin: 0.4, end: 1.6).animate(CurvedAnimation(parent: e.value, curve: Curves.easeInOut));
    }).toList();
    _loadChild();

  }
  Future<void> _loadChild() async {
    final user = authService.currentUser;
    if (user == null) return;
    final data = await supabase
        .from('children')
        .select('id, age, name')
        .eq('parent_id', user.id)
        .maybeSingle();
    if (data != null && mounted) {
      setState(() {
        _childId    = data['id'] as String?;
        _childName  = data['name'] as String?;
        _studentAge = (data['age'] as int?) ?? 9;
      });
    }
  }

  @override
  void dispose() {
    _progressCtrl.dispose();
    _lightCtrl.dispose();
    for (final c in _waveCtrl) { c.dispose(); }
    _recorder.dispose();
    super.dispose();
  }

  void _setProgress(double v) {
    final from = _progressAnim.value;
    _progressAnim = Tween<double>(begin: from, end: v).animate(CurvedAnimation(parent: _progressCtrl, curve: Curves.easeOut));
    _progressCtrl.forward(from: 0);
  }

  void _selectCategory(_Category c) {
    context.read<CompanionController>().updateScreenContext({
      'screen': 'quick_naming',
      'category': c.id,
    });
    setState(() { _cat = c; _phase = _Phase.ready; });
    _setProgress(0.4);
    if (c.aiPowered) {
      final rng = Random();
      // For colors: pick 5 random from the color pool (with repetition)
      // For animals/shapes: shuffle and pick up to 5 items from the category
      if (c.id == 'colors') {
        final pool = c.items;
        _targetItems = List.generate(5, (_) => pool[rng.nextInt(pool.length)]);
      } else {
        final shuffled = List<String>.from(c.items)..shuffle(rng);
        _targetItems = shuffled.take(5).toList();
      }
    }
  }

  Future<void> _startRecording() async {
    final hasPermission = await _recorder.hasPermission();
    if (!hasPermission) {
      if (mounted) _showError('Microphone permission denied. Please allow it in Settings.');
      return;
    }
    if (kIsWeb) {
      _recordingPath = ''; // record package handles blob URLs on web automatically
    } else {
      final dir = await getTemporaryDirectory();
      _recordingPath = '${dir.path}/ran_${DateTime.now().millisecondsSinceEpoch}.m4a';
    }

    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, sampleRate: 16000), path: _recordingPath!);
    setState(() { _phase = _Phase.recording; });
    _setProgress(0.75);
  }

  Future<void> _stopAndAnalyze() async {
    final path = await _recorder.stop();
    if (path == null) { _showError('Recording failed. Please try again.'); return; }
    setState(() { _phase = _Phase.analyzing; _errorMsg = null; });
    _setProgress(0.9);
    try {
      final result = await RanApiService.analyzeRan(
        audioPath: path,
        category: _cat?.id ?? 'colors',
        targetItems: _targetItems,
        studentAge: _studentAge,
      );

      // Fire notification immediately (tied to API success, not DB save)
      NotificationService.sendAssessmentNotification(
        childId:        _childId,
        assessmentType: 'Quick Naming',
        score:          result.ranScore,
        riskLevel:      result.riskLevel,
      );

      // Save to Supabase (fire-and-forget — don't block the UI)
      if (_childId != null) {
        RanStorageService.saveResult(
          childId: _childId!,
          result: result,
        ).catchError((e) {
          // Non-fatal: result still shows even if save fails
          debugPrint('RAN save failed: $e');
        });
      }

      if (mounted) {
        setState(() { _result = result; _phase = _Phase.results; });
        _setProgress(1.0);
      }
    } on RanApiException catch (e) {
      if (mounted) _showError('Analysis failed: ${e.message}');
    } catch (e) {
      if (mounted) _showError('Unexpected error. Check your connection.');
    }
  }

  void _showError(String msg) {
    setState(() { _errorMsg = msg; _phase = _Phase.ready; });
    _setProgress(0.4);
  }

  void _handleTimedStart() {
    setState(() { _phase = _Phase.recording; });
    _setProgress(0.75);
    Future.delayed(const Duration(seconds: 6), () {
      if (mounted && _phase == _Phase.recording) setState(() { _phase = _Phase.timedDone; _setProgress(1.0); });
    });
  }

  Future<void> _handleBack() async {
    final active =
        _phase == _Phase.recording || _phase == _Phase.analyzing;
    if (!active) {
      widget.onBack();
      return;
    }
    final leave = await AppNav.confirm(
      context,
      title: 'Leave activity?',
      message: 'You will need to start this activity again.',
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
      body: Column(children: [
        _header(),
        Expanded(child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          child: _body(),
        )),
      ]),
    );
  }

  Widget _header() {
    return SafeArea(
      bottom: false,
      child: Container(
        color: Colors.white,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(children: [
              GestureDetector(
                onTap: _handleBack,
                child: Container(padding: const EdgeInsets.all(8),
                  child: const Icon(Icons.arrow_back_ios_new_rounded, size: 22, color: Color(0xFF6366F1))),
              ),
              const Expanded(child: Text('Quick Naming ⚡',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF333333)))),
              const SizedBox(width: 40),
            ]),
          ),
          AnimatedBuilder(
            animation: _progressAnim,
            builder: (_, __) => LinearProgressIndicator(
              value: _progressAnim.value, minHeight: 4,
              backgroundColor: const Color(0xFFE5E7EB),
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFF59E0B)),
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE5E7EB)),
        ]),
      ),
    );
  }

  Widget _body() {
    switch (_phase) {
      case _Phase.categorySelect:
        return _CategorySelect(key: const ValueKey('sel'), categories: _categories, onSelect: _selectCategory);
      case _Phase.ready:
        return _ReadyView(key: const ValueKey('ready'), cat: _cat!,
          errorMsg: _errorMsg,
          onStart: _cat!.aiPowered ? _startRecording : _handleTimedStart);
      case _Phase.recording:
        if (!_cat!.aiPowered) {
          return _TimedView(key: const ValueKey('timed'), cat: _cat!,
              lightScale: _lightScale, waveScales: _waveScale);
        }
        if (_cat!.id == 'colors') {
          return _RecordingView(key: const ValueKey('rec'), colors: _targetItems,
              lightScale: _lightScale, waveScales: _waveScale, onStop: _stopAndAnalyze);
        }
        return _ItemRecordingView(key: const ValueKey('rec-items'), cat: _cat!, items: _targetItems,
            lightScale: _lightScale, waveScales: _waveScale, onStop: _stopAndAnalyze);
      case _Phase.analyzing:
        return const _AnalyzingView(key: ValueKey('analyzing'));
      case _Phase.results:
        return RanResultsWidget(
          key: const ValueKey('results'),
          result: _result!,
          childName: _childName,
          childAge: _studentAge,
          onComplete: widget.onComplete,
        );
      case _Phase.timedDone:
        return _TimedDoneView(key: const ValueKey('done'), onComplete: widget.onComplete);
    }
  }
}

// ── Category Selection ────────────────────────────────────────────────────────

class _CategorySelect extends StatelessWidget {
  final List<_Category> categories;
  final void Function(_Category) onSelect;
  const _CategorySelect({super.key, required this.categories, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
      child: Column(children: [
        const Text('Choose what to name! 🎯',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
        const SizedBox(height: 20),
        ...categories.map((c) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GestureDetector(
            onTap: () => onSelect(c),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
                boxShadow: const [BoxShadow(color: Color(0x12000000), blurRadius: 8, offset: Offset(0, 2))],
              ),
              child: Row(children: [
                Text(c.emoji, style: const TextStyle(fontSize: 36)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Color(0xFF333333))),
                  if (c.aiPowered)
                    const Text('✨ AI-powered analysis', style: TextStyle(fontSize: 12, color: Color(0xFF6366F1))),
                ])),
                const Icon(Icons.chevron_right_rounded, color: Color(0xFF9CA3AF)),
              ]),
            ),
          ),
        )),
      ]),
    );
  }
}

// ── Ready ─────────────────────────────────────────────────────────────────────

class _ReadyView extends StatelessWidget {
  final _Category cat;
  final String? errorMsg;
  final VoidCallback onStart;
  const _ReadyView({super.key, required this.cat, required this.errorMsg, required this.onStart});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 32),
      child: Column(children: [
        Text(cat.emoji, style: const TextStyle(fontSize: 72)),
        const SizedBox(height: 20),
        const Text('Get Ready!', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
        const SizedBox(height: 12),
        Text(
          cat.id == 'colors'
              ? 'Name each colored box as fast as you can when you see the green light!'
              : 'Name each ${cat.name.toLowerCase().endsWith('s') ? cat.name.toLowerCase().substring(0, cat.name.length - 1) : cat.name.toLowerCase()} as fast as you can when you see the green light!',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, color: Color(0xFF6B7280)),
        ),
        if (cat.aiPowered) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: const Color(0xFFEEF2FF), borderRadius: BorderRadius.circular(8)),
            child: const Text('🎙️ Your voice will be analyzed by AI', style: TextStyle(fontSize: 12, color: Color(0xFF6366F1))),
          ),
        ],
        if (errorMsg != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFFCA5A5))),
            child: Text(errorMsg!, style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13)),
          ),
        ],
        const SizedBox(height: 32),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: onStart,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981), foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: const Text("I'm Ready!", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
        ),
      ]),
    );
  }
}

// ── AI Recording (Colors) ─────────────────────────────────────────────────────

class _RecordingView extends StatelessWidget {
  final List<String> colors;
  final Animation<double> lightScale;
  final List<Animation<double>> waveScales;
  final VoidCallback onStop;

  static const _colorHex = {
    'red':    Color(0xFFE74C3C),
    'blue':   Color(0xFF2980B9),
    'green':  Color(0xFF27AE60),
    'yellow': Color(0xFFF1C40F),
    'orange': Color(0xFFE67E22),  // ← missing
    'purple': Color(0xFF8E44AD),  // ← missing
    'pink':   Color(0xFFE91E8C),  // ← missing
    'black':  Color(0xFF2C2C2C),  // ← missing
    'white':  Color(0xFFEEEEEE),  // ← missing (use light grey so it's visible)
    'brown':  Color(0xFF795548),  // ← missing
  };

  const _RecordingView({super.key, required this.colors, required this.lightScale,
    required this.waveScales, required this.onStop});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: Column(children: [
        AnimatedBuilder(
          animation: lightScale,
          builder: (_, __) => Transform.scale(
            scale: lightScale.value,
            child: Container(width: 72, height: 72,
              decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0xAA10B981), blurRadius: 36, spreadRadius: 4)]),
            ),
          ),
        ),
        const SizedBox(height: 10),
        const Text('GO! Name each color!',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF10B981))),
        const SizedBox(height: 20),
        // Color boxes
        Wrap(spacing: 10, runSpacing: 10,
          alignment: WrapAlignment.center,
          children: colors.asMap().entries.map((e) {
            final bg = _colorHex[e.value] ?? const Color(0xFF777777);
            final fg = (e.value == 'yellow' || e.value == 'white')
                ? Colors.black87
                : Colors.white;
            return Container(
              width: 80, height: 80,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14),
                boxShadow: [BoxShadow(color: bg.withValues(alpha: 0.4), blurRadius: 10)]),
              alignment: Alignment.center,
              child: Text('${e.key + 1}', style: TextStyle(color: fg, fontSize: 22, fontWeight: FontWeight.w700)),
            );
          }).toList(),
        ),
        const SizedBox(height: 24),
        const Icon(Icons.mic_rounded, size: 36, color: Color(0xFFEF4444)),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center,
          children: waveScales.map((a) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: AnimatedBuilder(
              animation: a,
              builder: (_, __) => Transform.scale(scaleY: a.value,
                child: Container(width: 6, height: 22,
                  decoration: BoxDecoration(color: const Color(0xFFEF4444), borderRadius: BorderRadius.circular(4))),
              ),
            ),
          )).toList(),
        ),
        const SizedBox(height: 8),
        const Text('Recording...', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
        const SizedBox(height: 24),
        ElevatedButton.icon(
          onPressed: onStop,
          icon: const Icon(Icons.stop_rounded),
          label: const Text('Stop & Analyze', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ]),
    );
  }
}

// ── AI Recording (Animals / Shapes) ──────────────────────────────────────────

class _ItemRecordingView extends StatelessWidget {
  final _Category cat;
  final List<String> items;
  final Animation<double> lightScale;
  final List<Animation<double>> waveScales;
  final VoidCallback onStop;

  // Emoji maps for each supported item
  static const _animalEmoji = {
    'cat': '🐱', 'dog': '🐶', 'bird': '🐦', 'fish': '🐟', 'horse': '🐴',
    'cow': '🐄', 'pig': '🐷', 'lion': '🦁', 'tiger': '🐯', 'bear': '🐻',
  };
  static const _shapeEmoji = {
    'circle': '⭕', 'square': '🟦', 'triangle': '🔺', 'star': '⭐',
    'diamond': '💎', 'rectangle': '▬', 'oval': '🥚', 'heart': '❤️',
  };

  const _ItemRecordingView({
    super.key,
    required this.cat,
    required this.items,
    required this.lightScale,
    required this.waveScales,
    required this.onStop,
  });

  String _emojiFor(String item) {
    if (cat.id == 'animals') return _animalEmoji[item] ?? '🐾';
    if (cat.id == 'shapes')  return _shapeEmoji[item]  ?? '🔷';
    return item;
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: Column(children: [
        AnimatedBuilder(
          animation: lightScale,
          builder: (_, __) => Transform.scale(
            scale: lightScale.value,
            child: Container(width: 72, height: 72,
              decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0xAA10B981), blurRadius: 36, spreadRadius: 4)]),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text('GO! Name each ${cat.name.toLowerCase().substring(0, cat.name.length - 1)}!',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF10B981))),
        const SizedBox(height: 20),
        // Item cards
        Wrap(
          spacing: 10, runSpacing: 10,
          alignment: WrapAlignment.center,
          children: items.asMap().entries.map((e) {
            return Container(
              width: 90, height: 90,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, 3))],
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(_emojiFor(e.value), style: const TextStyle(fontSize: 36)),
                const SizedBox(height: 4),
                Text('${e.key + 1}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
              ]),
            );
          }).toList(),
        ),
        const SizedBox(height: 24),
        const Icon(Icons.mic_rounded, size: 36, color: Color(0xFFEF4444)),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center,
          children: waveScales.map((a) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: AnimatedBuilder(
              animation: a,
              builder: (_, __) => Transform.scale(scaleY: a.value,
                child: Container(width: 6, height: 22,
                  decoration: BoxDecoration(color: const Color(0xFFEF4444), borderRadius: BorderRadius.circular(4))),
              ),
            ),
          )).toList(),
        ),
        const SizedBox(height: 8),
        const Text('Recording...', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
        const SizedBox(height: 24),
        ElevatedButton.icon(
          onPressed: onStop,
          icon: const Icon(Icons.stop_rounded),
          label: const Text('Stop & Analyze', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ]),
    );
  }
}

// ── Timed (Animals/Shapes) ────────────────────────────────────────────────────

class _TimedView extends StatelessWidget {
  final _Category cat;
  final Animation<double> lightScale;
  final List<Animation<double>> waveScales;
  const _TimedView({super.key, required this.cat, required this.lightScale, required this.waveScales});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: Column(children: [
        AnimatedBuilder(
          animation: lightScale,
          builder: (_, __) => Transform.scale(
            scale: lightScale.value,
            child: Container(width: 72, height: 72,
              decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0xAA10B981), blurRadius: 36, spreadRadius: 4)]),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text('GO! Name all the ${cat.name.toLowerCase()}!',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF10B981))),
        const SizedBox(height: 20),
        GridView.count(crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12, mainAxisSpacing: 12,
          children: cat.items.map((item) => Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
              boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, 3))]),
            child: Center(child: Text(item, style: const TextStyle(fontSize: 44))),
          )).toList(),
        ),
        const SizedBox(height: 24),
        Row(mainAxisAlignment: MainAxisAlignment.center,
          children: waveScales.map((a) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: AnimatedBuilder(
              animation: a,
              builder: (_, __) => Transform.scale(scaleY: a.value,
                child: Container(width: 6, height: 22,
                  decoration: BoxDecoration(color: const Color(0xFFEF4444), borderRadius: BorderRadius.circular(4))),
              ),
            ),
          )).toList(),
        ),
        const SizedBox(height: 8),
        const Text('Recording your voice...', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
      ]),
    );
  }
}

// ── Analyzing ────────────────────────────────────────────────────────────────

class _AnalyzingView extends StatelessWidget {
  const _AnalyzingView({super.key});
  @override
  Widget build(BuildContext context) {
    return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      const CircularProgressIndicator(color: Color(0xFF6366F1), strokeWidth: 3),
      const SizedBox(height: 20),
      const Text('Analyzing your response...', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF374151))),
      const SizedBox(height: 8),
      Text('Whisper AI is processing your audio', style: TextStyle(fontSize: 13, color: Colors.grey.shade500)),
      const SizedBox(height: 4),
      Text('This may take up to 30 seconds', style: TextStyle(fontSize: 12, color: Colors.grey.shade400)),
    ]));
  }
}

// ── Timed Done ────────────────────────────────────────────────────────────────

class _TimedDoneView extends StatelessWidget {
  final VoidCallback onComplete;
  const _TimedDoneView({super.key, required this.onComplete});
  @override
  Widget build(BuildContext context) {
    return Center(child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Text('🎉', style: TextStyle(fontSize: 72)),
        const SizedBox(height: 16),
        const Text('Great job!', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
        const SizedBox(height: 12),
        const Text('You completed the naming task.', textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: Color(0xFF6B7280))),
        const SizedBox(height: 32),
        SizedBox(width: double.infinity, child: ElevatedButton(
          onPressed: onComplete,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF6366F1), foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: const Text('Continue', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        )),
      ]),
    ));
  }
}