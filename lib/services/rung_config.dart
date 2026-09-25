// lib/services/rung_config.dart
//
// Single source of truth for the 5-rung ladder (0=below L1, 4=above L3).
// Kept in its own file so both activity_progress_service.dart and
// adaptive_difficulty_service.dart can import it without a circular import
// between those two.

class RungConfig {
  RungConfig._();

  static const int minRung = 0;
  static const int maxRung = 4;

  static const Map<int, double> baseDifficulty = {
    0: 800,
    1: 1000,
    2: 1200,
    3: 1400,
    4: 1600,
  };

  static double seedFor(int rung) =>
      baseDifficulty[rung.clamp(minRung, maxRung)]!;
}