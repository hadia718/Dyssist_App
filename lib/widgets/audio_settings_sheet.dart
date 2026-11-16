import 'package:flutter/material.dart';
import '../providers/accessibility_provider.dart';
import '../services/tts_service.dart';

import '../theme/themed_colors.dart';

/// The child's read-aloud settings: the same voice and speed choices as the
/// Text to Speech tool, saved with the child's settings.
class AudioSettingsSheet extends StatefulWidget {
  final VoidCallback onBack;

  const AudioSettingsSheet({super.key, required this.onBack});

  @override
  State<AudioSettingsSheet> createState() => _AudioSettingsSheetState();
}

class _AudioSettingsSheetState extends State<AudioSettingsSheet> {
  late TtsGender _gender;
  late String _speed;
  bool _saving = false;

  // (value, icon, label, caption)
  static const _voices = [
    (TtsGender.female, Icons.woman_rounded, 'Female', 'Soft voice'),
    (TtsGender.male, Icons.man_rounded, 'Male', 'Deep voice'),
  ];

  static const _speeds = [
    ('slow', Icons.hourglass_bottom_rounded, 'Slow', 'Easy to follow'),
    ('normal', Icons.directions_walk_rounded, 'Normal', 'Everyday pace'),
    ('fast', Icons.directions_run_rounded, 'Fast', 'Quick reading'),
  ];

  static const _speedValue = {'slow': 0.0, 'normal': 0.5, 'fast': 1.0};

  static const _purple = Color(0xFF8B5CF6);
  static const _pink = Color(0xFFEC4899);
  static const _indigo = Color(0xFF6366F1);

  final _preview = TtsService();

  @override
  void initState() {
    super.initState();
    final prefs = AccessibilityProvider.instance.childPrefs;
    _gender = prefs.voiceGender == 'male' ? TtsGender.male : TtsGender.female;
    _speed = prefs.speedStep;
  }

  @override
  void dispose() {
    _preview.stop();
    super.dispose();
  }

  double get _rate => switch (_speed) {
        'slow' => TtsRate.slow,
        'fast' => TtsRate.fast,
        _ => TtsRate.normal,
      };

  /// Lets the child hear the choice straight away.
  Future<void> _sample() async {
    try {
      await _preview.stop();
      await _preview.configure(gender: _gender, rate: _rate);
      await _preview.speak('Hello! This is how I will read to you.');
    } catch (e) {
      debugPrint('[AudioSettings] preview failed: $e');
    }
  }

  Future<void> handleSave() async {
    if (_saving) return;
    setState(() => _saving = true);
    final current = AccessibilityProvider.instance.childPrefs;
    final saved = await AccessibilityProvider.instance.saveChildAudio(
      current.copyWith(
        readingSpeed: _speedValue[_speed],
        voiceGender: _gender == TtsGender.male ? 'male' : 'female',
      ),
    );

    // Apply straight away so the next read-aloud uses it.
    TtsService.applyChildPreferences(rate: _rate, volume: current.sfxVolume);

    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved
            ? 'Audio settings saved'
            : 'Applied for now, but could not save. Check your connection.'),
        duration: const Duration(seconds: 2),
        backgroundColor: ThemedColors.bg(_purple),
      ),
    );
    Navigator.pop(context);
  }

  // ── Pieces ──────────────────────────────────────────────────────────

  Widget _card({required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: ThemedColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: ThemedColors.bg(_purple).withOpacity(0.12),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: child,
      );

  Widget _sectionHeader(IconData icon, Color color, String title, String subtitle) {
    final c = ThemedColors.bg(color);
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [c, c.withOpacity(0.7)],
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: ThemedColors.fg(Colors.white), size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFF1F2937)))),
              const SizedBox(height: 2),
              Text(subtitle,
                  style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
            ],
          ),
        ),
      ],
    );
  }

  /// A row of equal-width choice tiles.
  Widget _choices<T>({
    required List<(T, IconData, String, String)> options,
    required T selected,
    required Color color,
    required ValueChanged<T> onTap,
  }) {
    return Row(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: _tile<T>(options[i], options[i].$1 == selected, color, onTap)),
        ],
      ],
    );
  }

  Widget _tile<T>(
      (T, IconData, String, String) o, bool isSelected, Color color, ValueChanged<T> onTap) {
    final c = ThemedColors.bg(color);
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${o.$3}, ${o.$4}',
      child: GestureDetector(
        onTap: () => onTap(o.$1),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          decoration: BoxDecoration(
            color: isSelected ? c.withOpacity(0.10) : ThemedColors.bg(const Color(0xFFF9FAFB)),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected ? c : ThemedColors.line(const Color(0xFFE5E7EB)),
              width: isSelected ? 2.5 : 1.5,
            ),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              SizedBox(
                width: double.infinity,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(o.$3,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: isSelected ? c : ThemedColors.fg(const Color(0xFF1F2937)))),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(o.$4,
                          style: TextStyle(
                              fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                Positioned(
                  top: -8,
                  right: -2,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                    child: Icon(Icons.check_rounded, size: 15, color: ThemedColors.fg(Colors.white)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              ThemedColors.bg(const Color(0xFFE8F4FD)),
              ThemedColors.bg(const Color(0xFFF3E8FF)),
              ThemedColors.bg(const Color(0xFFFCE7F3)),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Header
              Container(
                height: 60,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: ThemedColors.bg(Colors.white).withOpacity(0.95),
                  border: Border(bottom: BorderSide(color: ThemedColors.line(Colors.grey.shade200))),
                ),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.arrow_back_ios_new_rounded, color: ThemedColors.fg(_purple)),
                      iconSize: 22,
                      tooltip: 'Back',
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text('Audio Settings',
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: ThemedColors.fg(const Color(0xFF333333)))),
                    ),
                  ],
                ),
              ),

              // Body
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 28, 16, 32),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        children: [
                          // Intro
                          Container(
                            width: 76,
                            height: 76,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [ThemedColors.bg(_purple), ThemedColors.bg(_pink)],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: ThemedColors.bg(_purple).withOpacity(0.3),
                                  blurRadius: 18,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Icon(Icons.headphones_rounded,
                                size: 36, color: ThemedColors.fg(Colors.white)),
                          ),
                          const SizedBox(height: 14),
                          Text('How should I read to you?',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: ThemedColors.fg(const Color(0xFF1F2937)))),
                          const SizedBox(height: 6),
                          Text('Tap a choice to hear it.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                          const SizedBox(height: 24),

                          // Voice
                          _card(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _sectionHeader(Icons.record_voice_over_rounded, _pink, 'Voice',
                                    'Who reads to you'),
                                const SizedBox(height: 18),
                                _choices<TtsGender>(
                                  options: _voices,
                                  selected: _gender,
                                  color: _pink,
                                  onTap: (g) {
                                    setState(() => _gender = g);
                                    _sample();
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Speed
                          _card(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _sectionHeader(Icons.speed_rounded, _indigo, 'Speed',
                                    'How fast the words are read'),
                                const SizedBox(height: 18),
                                _choices<String>(
                                  options: _speeds,
                                  selected: _speed,
                                  color: _indigo,
                                  onTap: (sp) {
                                    setState(() => _speed = sp);
                                    _sample();
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),

                          // Listen again
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _sample,
                              icon: Icon(Icons.play_circle_fill_rounded,
                                  color: ThemedColors.fg(_purple)),
                              label: Text('Listen',
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: ThemedColors.fg(_purple))),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                side: BorderSide(color: ThemedColors.line(_purple), width: 2),
                                backgroundColor: ThemedColors.bg(Colors.white),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Save
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _saving ? null : handleSave,
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 18),
                                backgroundColor: ThemedColors.bg(const Color(0xFF4F46E5)),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16)),
                                elevation: 6,
                                shadowColor: ThemedColors.bg(_indigo).withOpacity(0.4),
                              ),
                              child: _saving
                                  ? SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2.5, color: ThemedColors.fg(Colors.white)),
                                    )
                                  : Text('Save',
                                      style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w700,
                                          color: ThemedColors.fg(Colors.white))),
                            ),
                          ),
                        ],
                      ),
                    ),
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
