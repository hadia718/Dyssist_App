import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../providers/accessibility_provider.dart';
import '../services/word_audio_service.dart';
import '../services/tts_service.dart';

import '../theme/themed_colors.dart';
class AudioSettingsSheet extends StatefulWidget {
  final VoidCallback onBack;

  const AudioSettingsSheet({super.key, required this.onBack});

  @override
  State<AudioSettingsSheet> createState() => _AudioSettingsSheetState();
}

class _AudioSettingsSheetState extends State<AudioSettingsSheet> {
  late double backgroundMusic;
  late double soundEffects;
  late double readingSpeed;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final prefs = AccessibilityProvider.instance.childPrefs;
backgroundMusic = prefs.musicVolume * 100;
soundEffects = prefs.sfxVolume * 100;
readingSpeed = prefs.readingSpeed * 100;
  }

  String get readingSpeedLabel {
    if (readingSpeed < 33) return 'Slow';
    if (readingSpeed < 66) return 'Normal';
    return 'Fast';
  }

  Future<void> handleSave() async {
    if (_saving) return;
    setState(() => _saving = true);
    final saved = await AccessibilityProvider.instance.saveChildAudio(
    AccessibilityPrefs(
    musicVolume: backgroundMusic / 100,
    sfxVolume: soundEffects / 100,
    readingSpeed: readingSpeed / 100,
    ),
    );

    // Apply to the live audio engines so the change is heard immediately.
    final effectsVolume = soundEffects / 100;
    final ttsRate = readingSpeed < 33 ? 0.30 : (readingSpeed < 66 ? 0.50 : 0.75);
    await WordAudioService.setVolume(effectsVolume);
    TtsService.applyChildPreferences(rate: ttsRate, volume: effectsVolume);

    if (!mounted) return;
setState(() => _saving = false);
ScaffoldMessenger.of(context).showSnackBar(
SnackBar(
content: Text(saved
? '🎵 Audio settings saved!'
    : 'Applied for now, but could not save. Check your connection.'),
duration: const Duration(seconds: 2),
backgroundColor: ThemedColors.bg(const Color(0xFF8B5CF6)),
),
);
Navigator.pop(context);
  }

  Widget _buildSlider({
    required String title,
    required String subtitle,
    required String emoji,
    required Color color,
    required IconData icon,
    required double value,
    required ValueChanged<double> onChanged,
    Widget? belowRow,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [color, color.withOpacity(0.75)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: ThemedColors.fg(Colors.white), size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$title $emoji',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: ThemedColors.fg(const Color(0xFF333333)),
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280))),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 10,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 13),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
              activeTrackColor: color,
              inactiveTrackColor: ThemedColors.bg(const Color(0xFFE5E7EB)),
              thumbColor: ThemedColors.bg(Colors.white),
              overlayColor: color.withOpacity(0.15),
            ),
            child: Slider(
              min: 0,
              max: 100,
              value: value,
              onChanged: onChanged,
            ),
          ),
          if (belowRow != null) belowRow,
        ],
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
                  border: Border(
                    bottom: BorderSide(color: ThemedColors.line(Colors.grey.shade200)),
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.arrow_back_ios_new_rounded,
                          color: ThemedColors.fg(const Color(0xFF8B5CF6))),
                      iconSize: 22,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '🔊 Audio Settings',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: ThemedColors.fg(const Color(0xFF333333)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Body
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
                  child: Column(
                    children: [
                      Text(
                        'Adjust sounds and reading speed to your liking! 🎧',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          color: ThemedColors.fg(const Color(0xFF6B7280)),
                          height: 1.6,
                        ),
                      ),
                      const SizedBox(height: 28),

                      // Sliders Card
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(Colors.white),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: ThemedColors.bg(const Color(0xFF8B5CF6)).withOpacity(0.15),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            _buildSlider(
                              title: 'Background Music',
                              subtitle: '${backgroundMusic.round()}%',
                              emoji: '🎵',
                              color: ThemedColors.bg(const Color(0xFF8B5CF6)),
                              icon: Icons.music_note_rounded,
                              value: backgroundMusic,
                              onChanged: (v) => setState(() => backgroundMusic = v),
                            ),
                            _buildSlider(
                              title: 'Sound Effects',
                              subtitle: '${soundEffects.round()}%',
                              emoji: '🔔',
                              color: ThemedColors.bg(const Color(0xFF10B981)),
                              icon: Icons.notifications_rounded,
                              value: soundEffects,
                              onChanged: (v) => setState(() => soundEffects = v),
                            ),
                            _buildSlider(
                              title: 'Reading Speed',
                              subtitle: readingSpeedLabel,
                              emoji: '🐢➔🐇',
                              color: ThemedColors.bg(const Color(0xFFEC4899)),
                              icon: Icons.volume_up_rounded,
                              value: readingSpeed,
                              onChanged: (v) => setState(() => readingSpeed = v),
                              belowRow: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('🐢 Slow',
                                        style: TextStyle(
                                            fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                                    Text('🐇 Fast',
                                        style: TextStyle(
                                            fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Save Button
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _saving ? null : handleSave,
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            backgroundColor: ThemedColors.bg(const Color(0xFF4F46E5)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            elevation: 6,
                            shadowColor: ThemedColors.bg(const Color(0xFF6366F1)).withOpacity(0.4),
                          ),
                          child: Text(
                            '💾 SAVE SETTINGS',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: ThemedColors.fg(Colors.white),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Tip box
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(const Color(0xFFEFF6FF)),
                          border: Border.all(color: ThemedColors.line(const Color(0xFFBFDBFE))),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '💡 Tip: You can change these settings anytime from the menu!',
                          style: TextStyle(
                            fontSize: 13,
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
}