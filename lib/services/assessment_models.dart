class AssessmentQuestion {
  final int id;
  final int level;
  final String type;
  final String taskCategory;
  final String instructionText;
  final String correctAnswer;
  final List<String> options;
  final String? audioFilename;
  final String? difficulty;

  AssessmentQuestion({
    required this.id,
    required this.level,
    required this.type,
    required this.taskCategory,
    required this.instructionText,
    required this.correctAnswer,
    required this.options,
    this.audioFilename,
    this.difficulty,
  });

  factory AssessmentQuestion.fromMap(Map<String, dynamic> m) {
    return AssessmentQuestion(
      id: (m['id'] as num).toInt(),
      level: (m['level'] as num).toInt(),
      type: m['type'] as String,
      taskCategory: m['task_category'] as String,
      instructionText: m['instruction_text'] as String,
      correctAnswer: m['correct_answer'] as String,
      options: List<String>.from(m['options'] ?? []),
      audioFilename: m['audio_filename'] as String?,
      difficulty: m['difficulty'] as String?,
    );
  }

  String? get audioUrl {
    if (audioFilename == null) return null;
    // Import supabase_client in the file that uses this
    return null; // resolved in service
  }
}

class AssessmentResult {
  final int questionId;
  final String taskCategory;
  final bool isCorrect;
  final int responseTimeMs;
  final String childAnswer;

  AssessmentResult({
    required this.questionId,
    required this.taskCategory,
    required this.isCorrect,
    required this.responseTimeMs,
    required this.childAnswer,
  });
}

class ScoreResult {
  final double totalScore;
  final String riskLevel;
  final String riskLabel;
  final String riskEmoji;
  final String interpretation;
  final Map<String, dynamic> scoreBreakdown;

  ScoreResult({
    required this.totalScore,
    required this.riskLevel,
    required this.riskLabel,
    required this.riskEmoji,
    required this.interpretation,
    required this.scoreBreakdown,
  });
}