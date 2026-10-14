import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/child_service.dart';
import '../services/child_preferences_service.dart';
import '../services/word_audio_service.dart';
import '../services/tts_service.dart';

class AudioSettingsSheet extends StatefulWidget {
  final VoidCallback onBack;

  const AudioSettingsSheet({super.key, required this.onBack});

  @override
  State<AudioSettingsSheet> createState() => _AudioSettingsSheetState();
}

class _AudioSettingsSheetState extends State<AudioSettingsSheet> {
  double backgroundMusic = 50;
  double soundEffects = 75;
  double readingSpeed = 50;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final childId = childService.currentChild?['id']?.toString() ?? '';
    final prefs = await ChildPreferencesService.load(childId);
    if (!mounted) return;
    setState(() {
      backgroundMusic = prefs.backgroundMusic;
      soundEffects = prefs.soundEffects;
      readingSpeed = prefs.readingSpeed;
      _loading = false;
    });
  }

  String get readingSpeedLabel {
    if (readingSpeed < 33) return 'Slow';
    if (readingSpeed < 66) return 'Normal';
    return 'Fast';
  }

  Future<void> handleSave() async {
    if (_saving) return;
    final childId = childService.currentChild?['id']?.toString() ?? '';
    setState(() => _saving = true);
    try {
      final prefs = await ChildPreferencesService.saveAudio(
        childId: childId,
        backgroundMusic: backgroundMusic,
        soundEffects: soundEffects,
        readingSpeed: readingSpeed,
      );
      await WordAudioService.setVolume(prefs.effectsVolume);
      TtsService.applyChildPreferences(
        rate: prefs.ttsRate,
        volume: prefs.effectsVolume,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🎵 Audio settings saved!'),
          duration: Duration(seconds: 2),
          backgroundColor: Color(0xFF8B5CF6),
        ),
      );
      Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save audio settings. Please try again.')),
      );
    }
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
                child: Icon(icon, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$title $emoji',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF333333),
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
                  ),
                ],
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
              inactiveTrackColor: const Color(0xFFE5E7EB),
              thumbColor: Colors.white,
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
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFE8F4FD),
              Color(0xFFF3E8FF),
              Color(0xFFFCE7F3),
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
                  color: Colors.white.withOpacity(0.95),
                  border: Border(
                    bottom: BorderSide(color: Colors.grey.shade200),
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_ios_new_rounded,
                          color: Color(0xFF8B5CF6)),
                      iconSize: 22,
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      '🔊 Audio Settings',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF333333),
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
                      const Text(
                        'Adjust sounds and reading speed to your liking! 🎧',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          color: Color(0xFF6B7280),
                          height: 1.6,
                        ),
                      ),
                      const SizedBox(height: 28),

                      // Sliders Card
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF8B5CF6).withOpacity(0.15),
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
                              color: const Color(0xFF8B5CF6),
                              icon: Icons.music_note_rounded,
                              value: backgroundMusic,
                              onChanged: (v) => setState(() => backgroundMusic = v),
                            ),
                            _buildSlider(
                              title: 'Sound Effects',
                              subtitle: '${soundEffects.round()}%',
                              emoji: '🔔',
                              color: const Color(0xFF10B981),
                              icon: Icons.notifications_rounded,
                              value: soundEffects,
                              onChanged: (v) => setState(() => soundEffects = v),
                            ),
                            _buildSlider(
                              title: 'Reading Speed',
                              subtitle: readingSpeedLabel,
                              emoji: '🐢➔🐇',
                              color: const Color(0xFFEC4899),
                              icon: Icons.volume_up_rounded,
                              value: readingSpeed,
                              onChanged: (v) => setState(() => readingSpeed = v),
                              belowRow: const Padding(
                                padding: EdgeInsets.only(top: 4),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('🐢 Slow',
                                        style: TextStyle(
                                            fontSize: 12, color: Color(0xFF6B7280))),
                                    Text('🐇 Fast',
                                        style: TextStyle(
                                            fontSize: 12, color: Color(0xFF6B7280))),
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
                            backgroundColor: const Color(0xFF4F46E5),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            elevation: 6,
                            shadowColor: const Color(0xFF6366F1).withOpacity(0.4),
                          ),
                          child: const Text(
                            '💾 SAVE SETTINGS',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Tip box
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          border: Border.all(color: const Color(0xFFBFDBFE)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          '💡 Tip: You can change these settings anytime from the menu!',
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xFF6B7280),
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