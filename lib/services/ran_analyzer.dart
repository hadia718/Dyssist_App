import 'dart:math';

class RanAnalyzer {
  static const List<String> colorPool = ["red", "blue", "green", "yellow"];

  static const Map<String, String?> colorAliases = {
    "blue": "blue", "blew": "blue", "bloo": "blue", "bluu": "blue", "blu": "blue",
    "blou": "blue", "blo": "blue", "lu": "blue", "loo": "blue", "lue": "blue",
    "blooey": "blue", "blye": "blue",
    "red": "red", "reed": "red", "read": "red", "rad": "red", "rid": "red",
    "redd": "red", "ret": "red", "rred": "red",
    "green": "green", "gren": "green", "gween": "green", "grean": "green",
    "greeen": "green", "grene": "green", "grin": "green", "geen": "green",
    "reen": "green", "greet": "green", "grain": "green", "grn": "green",
    "greene": "green", "gree": "green",
    "yellow": "yellow", "yelo": "yellow", "yedow": "yellow", "yello": "yellow",
    "yelow": "yellow", "yelloo": "yellow", "yeloo": "yellow", "yeloe": "yellow",
    "yell": "yellow", "yallow": "yellow", "jello": "yellow", "yew": "yellow",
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

  static String? mapColor(String word) {
    String w = word.toLowerCase().trim().replaceAll(RegExp(r'[.,!?\-\x27"]'), "");
    if (colorAliases.containsKey(w)) {
      return colorAliases[w];
    }
    for (var color in colorPool) {
      if (w.contains(color) || color.contains(w)) {
        return color;
      }
    }
    return null;
  }

  static List<double> getAgeNorm(int age) {
    List<int> keys = ageNorms.keys.toList()..sort();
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
    required List<String> targetColors,
    required int studentAge,
  }) {
    List<Map<String, dynamic>> spokenItems = [];
    for (var w in allWords) {
      String? c = mapColor(w['word'] ?? "");
      if (c != null) {
        spokenItems.add({
          "color": c,
          "start": w["start"],
          "end": w["end"],
          "raw_word": w["word"],
        });
      }
      if (spokenItems.length == 5) break;
    }

    // Fallback if no timestamps
    if (spokenItems.isEmpty) {
      for (var word in rawText.split(RegExp(r'\s+'))) {
        String? c = mapColor(word);
        if (c != null) {
          spokenItems.add({
            "color": c,
            "start": null,
            "end": null,
            "raw_word": word,
          });
        }
        if (spokenItems.length == 5) break;
      }
    }

    List<String> spokenColors = spokenItems.map((e) => e["color"] as String).toList();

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
      } else {
        item["articulation_time"] = null;
        item["pause_before"] = null;
      }
    }

    double? namingTime = (spokenItems.isNotEmpty && spokenItems[0]["start"] != null && spokenItems.last["end"] != null)
        ? (spokenItems.last["end"] as num).toDouble() - (spokenItems[0]["start"] as num).toDouble()
        : null;

    List<Map<String, dynamic>> itemResults = [];
    int accuracyCount = 0;

    for (int i = 0; i < 5; i++) {
      String expected = targetColors[i];
      String spoken = i < spokenColors.length ? spokenColors[i] : "nothing";
      var timing = i < spokenItems.length ? spokenItems[i] : {};
      bool correct = expected == spoken;
      if (correct) accuracyCount++;

      String errorType;
      if (correct) {
        errorType = "correct";
      } else if (spoken == "nothing") {
        errorType = "omission";
      } else if (colorPool.contains(spoken)) {
        String? prevSpoken = i > 0 ? spokenColors[i - 1] : null;
        errorType = (spoken == prevSpoken) ? "perseveration" : "substitution";
      } else {
        errorType = "intrusion";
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
    double? normLower;
    double? normUpper;
    String normStatus;
    String normColor;

    if (namingTime != null) {
      zScore = (namingTime - normMean) / normSd;
      normLower = normMean - normSd;
      normUpper = normMean + normSd;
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
      normLower = null;
      normUpper = null;
      normStatus = "Timing unavailable";
      normColor = "#888888";
    }

    int accuracyPts = accuracyCount * 8;
    int speedPts = (zScore != null && zScore <= 1.0) ? 30 : (zScore != null && zScore <= 1.5 ? 15 : 0);
    int hesitPts = max(0, 15 - hesitationCount * 5);
    int severeErr = errorTypes["perseveration"]! + errorTypes["omission"]!;
    int errorPts = max(0, 15 - severeErr * 5);
    int ranScore = accuracyPts + speedPts + hesitPts + errorPts;

    String riskLevel;
    String riskColor;
    if (ranScore >= 75) {
      riskLevel = "Low Risk";
      riskColor = "#27ae60";
    } else if (ranScore >= 50) {
      riskLevel = "Moderate Risk";
      riskColor = "#e67e22";
    } else {
      riskLevel = "High Risk";
      riskColor = "#e74c3c";
    }

    List<int> articTimes = itemResults
        .where((r) => r["articulation_ms"] != null)
        .map((r) => r["articulation_ms"] as int)
        .toList();
    int? meanArticMs = articTimes.isNotEmpty ? (articTimes.reduce((a, b) => a + b) / articTimes.length).round() : null;

    return {
      "raw_transcription": rawText,
      "spoken_colors": spokenColors,
      "target_colors": targetColors,
      "naming_time_s": namingTime != null ? double.parse(namingTime.toStringAsFixed(2)) : null,
      "mean_pause_ms": meanPauseMs?.round(),
      "mean_artic_ms": meanArticMs,
      "hesitation_threshold_ms": hesitationThreshold.round(),
      "item_results": itemResults,
      "accuracy_count": accuracyCount,
      "hesitation_count": hesitationCount,
      "error_types": errorTypes,
      "student_age": studentAge,
      "norm_mean_s": normMean,
      "norm_lower_s": normLower != null ? double.parse(normLower.toStringAsFixed(1)) : null,
      "norm_upper_s": normUpper != null ? double.parse(normUpper.toStringAsFixed(1)) : null,
      "z_score": zScore != null ? double.parse(zScore.toStringAsFixed(2)) : null,
      "norm_status": normStatus,
      "norm_color": normColor,
      "accuracy_pts": accuracyPts,
      "speed_pts": speedPts,
      "hesit_pts": hesitPts,
      "error_pts": errorPts,
      "ran_score": ranScore,
      "risk_level": riskLevel,
      "risk_color": riskColor,
    };
  }
}
