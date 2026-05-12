import 'dart:math';

class RanAnalyzer {
  static const List<String> colorPool = ["red", "blue", "green", "yellow"];
  static const List<String> animalPool = ["cat", "dog", "bird", "fish", "horse"];
  static const List<String> shapePool = ["circle", "square", "triangle", "star", "diamond"];

  static const Map<String, String?> itemAliases = {
    // Colors
    "blue": "blue", "blew": "blue", "bloo": "blue", "bluu": "blue", "blu": "blue",
    "red": "red", "reed": "red", "read": "red", "rad": "red",
    "green": "green", "gren": "green", "gween": "green",
    "yellow": "yellow", "yelo": "yellow", "yedow": "yellow", "yello": "yellow",
    // Animals
    "cat": "cat", "kat": "cat", "dog": "dog", "dawg": "dog",
    "bird": "bird", "burd": "bird", "fish": "fish", "fiss": "fish",
    "horse": "horse", "hourse": "horse",
    // Shapes
    "circle": "circle", "sircle": "circle", "square": "square", "sqare": "square",
    "triangle": "triangle", "trangle": "triangle", "star": "star", "diamond": "diamond",
    // Fillers
    "uh": null, "um": null, "ah": null, "er": null, "hmm": null,
  };

  static const Map<int, List<double>> ageNorms = {
    6: [12.0, 2.5],
    7: [10.5, 2.2],
    8: [9.0, 2.0],
    9: [8.0, 1.8],
    10: [7.5, 1.6],
    11: [7.0, 1.5],
    12: [6.5, 1.4],
    13: [6.0, 1.3],
    14: [5.8, 1.2],
  };

  static const double hesitationMultiplier = 2.0;
  static const double absoluteHesitationS = 1.5;

  static String? mapItem(String word, String category) {
    String w = word.toLowerCase().trim().replaceAll(RegExp(r'[.,!?\-\x27"]'), "");
    if (itemAliases.containsKey(w)) {
      return itemAliases[w];
    }

    List<String> pool = category == 'animals' ? animalPool : (category == 'shapes' ? shapePool : colorPool);
    for (var item in pool) {
      if (w.contains(item) || item.contains(w)) {
        return item;
      }
    }
    return null;
  }

  static List<double> getAgeNorm(int age) {
    List<int> keys = ageNorms.keys.toList()..sort();
    if (age < keys.first) return ageNorms[keys.first]!;
    if (age > keys.last) return ageNorms[keys.last]!;

    int closest = keys.first;
    double minDiff = (closest - age).abs().toDouble();
    for (var k in keys) {
      double diff = (k - age).abs().toDouble();
      if (diff < minDiff) {
        minDiff = diff;
        closest = k;
      }
    }
    return ageNorms[closest]!;
  }

  static Map<String, dynamic> analyze({
    required String rawText,
    required List<Map<String, dynamic>> allWords,
    required List<String> targetItems,
    required int studentAge,
    required String category,
  }) {
    List<Map<String, dynamic>> spokenItems = [];
    String? lastItem;

    for (var w in allWords) {
      String? c = mapItem(w['word'] ?? "", category);
      // Deduplication: prevent the same word detected twice in a row from counting as two items
      if (c != null && c != lastItem) {
        spokenItems.add({
          "item": c,
          "start": w["start"],
          "end": w["end"],
          "raw_word": w["word"],
        });
        lastItem = c;
      }
      if (spokenItems.length == 5) break;
    }

    // Fallback if no timestamps provided by STT
    if (spokenItems.isEmpty) {
      for (var word in rawText.split(RegExp(r'\s+'))) {
        String? c = mapItem(word, category);
        if (c != null && (spokenItems.isEmpty || spokenItems.last['item'] != c)) {
          spokenItems.add({
            "item": c,
            "start": null,
            "end": null,
            "raw_word": word,
          });
        }
        if (spokenItems.length == 5) break;
      }
    }

    List<String> spokenNames = spokenItems.map((e) => e["item"] as String).toList();

    double audioStart = (spokenItems.isNotEmpty && spokenItems[0]["start"] != null)
        ? (spokenItems[0]["start"] as num).toDouble()
        : 0.0;

    for (int i = 0; i < spokenItems.length; i++) {
      var item = spokenItems[i];
      if (item["start"] != null) {
        item["articulation_time"] = (item["end"] as num).toDouble() - (item["start"] as num).toDouble();
        if (i == 0) {
          item["pause_before"] = (item["start"] as num).toDouble() - audioStart;
        } else {
          double prevEnd = (spokenItems[i - 1]["end"] as num).toDouble();
          item["pause_before"] = (item["start"] as num).toDouble() - prevEnd;
        }
      }
    }

    double? namingTime = (spokenItems.length >= 2 && spokenItems[0]["start"] != null && spokenItems.last["end"] != null)
        ? (spokenItems.last["end"] as num).toDouble() - (spokenItems[0]["start"] as num).toDouble()
        : null;

    List<Map<String, dynamic>> itemResults = [];
    int accuracyCount = 0;

    for (int i = 0; i < 5; i++) {
      String expected = targetItems[i];
      String spoken = i < spokenNames.length ? spokenNames[i] : "nothing";
      var timing = i < spokenItems.length ? spokenItems[i] : {};
      bool correct = expected == spoken;
      if (correct) accuracyCount++;

      String errorType;
      if (correct) {
        errorType = "correct";
      } else if (spoken == "nothing") {
        errorType = "omission";
      } else {
        errorType = "substitution";
      }

      itemResults.add({
        "position": i + 1,
        "expected": expected,
        "spoken": spoken,
        "raw_word": timing["raw_word"] ?? "",
        "correct": correct,
        "error_type": errorType,
        "articulation_ms": timing["articulation_time"] != null ? (timing["articulation_time"] * 1000).round() : null,
        "pause_before_ms": timing["pause_before"] != null ? (timing["pause_before"] * 1000).round() : null,
      });
    }

    List<int> pauses = itemResults
        .where((r) => r["pause_before_ms"] != null)
        .map((r) => r["pause_before_ms"] as int)
        .toList();

    double? meanPauseMs;
    double hesitationThreshold;
    if (pauses.length >= 2) {
      meanPauseMs = pauses.reduce((a, b) => a + b) / pauses.length;
      hesitationThreshold = max(meanPauseMs * hesitationMultiplier, absoluteHesitationS * 1000);
    } else {
      meanPauseMs = null;
      hesitationThreshold = absoluteHesitationS * 1000;
    }

    int hesitationCount = 0;
    for (var r in itemResults) {
      bool flagged = r["pause_before_ms"] != null && r["pause_before_ms"] > hesitationThreshold;
      r["hesitation"] = flagged;
      if (flagged) hesitationCount++;
    }

    Map<String, int> errorTypes = {"substitution": 0, "omission": 0, "intrusion": 0, "perseveration": 0};
    for (var r in itemResults) {
      if (errorTypes.containsKey(r["error_type"])) {
        errorTypes[r["error_type"]] = errorTypes[r["error_type"]]! + 1;
      }
    }

    List<double> norm = getAgeNorm(studentAge);
    double normMean = norm[0];
    double normSd = norm[1];

    double? zScore;
    String normStatus;
    String normColor;

    if (namingTime != null) {
      zScore = (namingTime - normMean) / normSd;
      if (zScore <= 1.0) {
        normStatus = "Within normal range";
        normColor = "#27ae60";
      } else if (zScore <= 1.5) {
        normStatus = "Borderline — slightly slow";
        normColor = "#e67e22";
      } else {
        normStatus = "Below norm — flag for review";
        normColor = "#e74c3c";
      }
    } else {
      zScore = null;
      normStatus = "Timing unavailable";
      normColor = "#888888";
    }

    int accuracyPts = accuracyCount * 10;
    int speedPts = (zScore != null && zScore <= 1.0) ? 40 : (zScore != null && zScore <= 1.5 ? 20 : 0);
    int ranScore = accuracyPts + speedPts;

    String riskLevel = (ranScore >= 75) ? "Low Risk" : (ranScore >= 50 ? "Moderate Risk" : "High Risk");
    String riskColor = (ranScore >= 75) ? "#27ae60" : (ranScore >= 50 ? "#e67e22" : "#e74c3c");

    return {
      "raw_transcription": rawText,
      "category": category,
      "spoken_items": spokenNames,
      "target_items": targetItems,
      "naming_time_s": namingTime != null ? double.parse(namingTime.toStringAsFixed(2)) : null,
      "mean_pause_ms": meanPauseMs?.round(),
      "item_results": itemResults,
      "accuracy_count": accuracyCount,
      "hesitation_count": hesitationCount,
      "ran_score": ranScore,
      "risk_level": riskLevel,
      "risk_color": riskColor,
      "norm_status": normStatus,
    };
  }
}