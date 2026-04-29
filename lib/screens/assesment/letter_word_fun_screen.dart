// lib/screens/assesment/letter_word_fun_screen.dart
//
// ─── Cross-platform (Web + Android/iOS) ───────────────────────────────────────
// speech_to_text ^6.x works on web, Android, iOS without any code changes,
// BUT on web you must add the microphone permission to your web/index.html:
//
//   <script>
//     navigator.mediaDevices.getUserMedia({ audio: true });
//   </script>
//
// Supabase credentials live in lib/config/app_config.dart  ← create that file
// and add it to your .gitignore / load from --dart-define at build time.
// ──────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/report_service.dart';
import '../../services/assessment_models.dart';

// ─── App Config  ──────────────────────────────────────────────────────────────
// Create  lib/config/app_config.dart  with the content below and load these
// values from --dart-define flags or a secrets manager.  NEVER commit real keys.
//
//   class AppConfig {
//     // dart-define: SUPABASE_URL=https://xxx.supabase.co
//     static const supabaseUrl  = String.fromEnvironment('SUPABASE_URL');
//     // dart-define: SUPABASE_ANON_KEY=eyJ...
//     static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
//   }
//
// Then in main.dart:
//   await Supabase.initialize(
//     url:    AppConfig.supabaseUrl,
//     anonKey: AppConfig.supabaseAnonKey,
//   );

// ─── STT locale ───────────────────────────────────────────────────────────────
// On web, Chrome only passes locale hints; on mobile the OS honours them fully.
// 'en_US' works everywhere; change to 'en_GB' if you prefer British English.
const _kSttLocale = 'en_US';

// ─── Phonics results table name in Supabase ───────────────────────────────────
const _kResultsTable = 'phonics_assessment_results';

// ─── Quiz Mode ────────────────────────────────────────────────────────────────

enum QuizMode {
  letterRecognition,
  letterSound,
  simpleWord,
  nonsenseWord,
}

extension QuizModeExt on QuizMode {
  String get label {
    switch (this) {
      case QuizMode.letterRecognition:
        return 'Letter Recognition';
      case QuizMode.letterSound:
        return 'Letter–Sound';
      case QuizMode.simpleWord:
        return 'Simple Word Reading';
      case QuizMode.nonsenseWord:
        return 'Nonsense Words';
    }
  }

  String get instruction {
    switch (this) {
      case QuizMode.letterRecognition:
        return 'Say the letter name 🔡';
      case QuizMode.letterSound:
        return 'Say the letter sound 🔊';
      case QuizMode.simpleWord:
        return 'Read the word aloud 📖';
      case QuizMode.nonsenseWord:
        return 'Decode the nonsense word 🌀';
    }
  }

  String get emoji {
    switch (this) {
      case QuizMode.letterRecognition:
        return '🔡';
      case QuizMode.letterSound:
        return '🔊';
      case QuizMode.simpleWord:
        return '📖';
      case QuizMode.nonsenseWord:
        return '🌀';
    }
  }

  String get description {
    switch (this) {
      case QuizMode.letterRecognition:
        return 'See a letter, say its name — A to Z';
      case QuizMode.letterSound:
        return 'Say the sound each letter makes';
      case QuizMode.simpleWord:
        return 'Read short dyslexia-targeted words';
      case QuizMode.nonsenseWord:
        return 'Decode made-up words using phonics';
    }
  }
}

// ─── Question Model ───────────────────────────────────────────────────────────

class QuizQuestion {
  final String prompt;
  final String answer;
  final String display;
  final String hint;
  final bool isDyslexiaFocus;

  const QuizQuestion({
    required this.prompt,
    required this.answer,
    required this.display,
    required this.hint,
    this.isDyslexiaFocus = false,
  });
}

// ─── Question Banks ───────────────────────────────────────────────────────────

class QuestionBank {
  static const List<QuizQuestion> letterRecognition = [
    QuizQuestion(prompt: 'A', answer: 'a', display: 'A', hint: 'Letter A'),
    QuizQuestion(prompt: 'B', answer: 'b', display: 'B', hint: 'Letter B'),
    QuizQuestion(prompt: 'C', answer: 'c', display: 'C', hint: 'Letter C'),
    QuizQuestion(prompt: 'D', answer: 'd', display: 'D', hint: 'Letter D'),
    QuizQuestion(prompt: 'E', answer: 'e', display: 'E', hint: 'Letter E'),
    QuizQuestion(prompt: 'F', answer: 'f', display: 'F', hint: 'Letter F'),
    QuizQuestion(prompt: 'G', answer: 'g', display: 'G', hint: 'Letter G'),
    QuizQuestion(prompt: 'H', answer: 'h', display: 'H', hint: 'Letter H'),
    QuizQuestion(prompt: 'I', answer: 'i', display: 'I', hint: 'Letter I'),
    QuizQuestion(prompt: 'J', answer: 'j', display: 'J', hint: 'Letter J'),
    QuizQuestion(prompt: 'K', answer: 'k', display: 'K', hint: 'Letter K'),
    QuizQuestion(prompt: 'L', answer: 'l', display: 'L', hint: 'Letter L'),
    QuizQuestion(prompt: 'M', answer: 'm', display: 'M', hint: 'Letter M'),
    QuizQuestion(prompt: 'N', answer: 'n', display: 'N', hint: 'Letter N'),
    QuizQuestion(prompt: 'O', answer: 'o', display: 'O', hint: 'Letter O'),
    QuizQuestion(prompt: 'P', answer: 'p', display: 'P', hint: 'Letter P'),
    QuizQuestion(prompt: 'Q', answer: 'q', display: 'Q', hint: 'Letter Q'),
    QuizQuestion(prompt: 'R', answer: 'r', display: 'R', hint: 'Letter R'),
    QuizQuestion(prompt: 'S', answer: 's', display: 'S', hint: 'Letter S'),
    QuizQuestion(prompt: 'T', answer: 't', display: 'T', hint: 'Letter T'),
    QuizQuestion(prompt: 'U', answer: 'u', display: 'U', hint: 'Letter U'),
    QuizQuestion(prompt: 'V', answer: 'v', display: 'V', hint: 'Letter V'),
    QuizQuestion(prompt: 'W', answer: 'w', display: 'W', hint: 'Letter W'),
    QuizQuestion(prompt: 'X', answer: 'x', display: 'X', hint: 'Letter X'),
    QuizQuestion(prompt: 'Y', answer: 'y', display: 'Y', hint: 'Letter Y'),
    QuizQuestion(prompt: 'Z', answer: 'z', display: 'Z', hint: 'Letter Z'),
  ];

  static const List<QuizQuestion> letterSound = [
    QuizQuestion(
        prompt: 'A',
        answer: 'a',
        display: 'A',
        hint: '"ah" sound like in "apple"'),
    QuizQuestion(
        prompt: 'B',
        answer: 'b',
        display: 'B',
        hint: '"buh" sound like in "ball"'),
    QuizQuestion(
        prompt: 'C',
        answer: 'c',
        display: 'C',
        hint: '"kuh" sound like in "cat"'),
    QuizQuestion(
        prompt: 'D',
        answer: 'd',
        display: 'D',
        hint: '"duh" sound like in "dog"'),
    QuizQuestion(
        prompt: 'E',
        answer: 'e',
        display: 'E',
        hint: '"eh" sound like in "egg"'),
    QuizQuestion(
        prompt: 'F',
        answer: 'f',
        display: 'F',
        hint: '"fuh" sound like in "fish"'),
    QuizQuestion(
        prompt: 'G',
        answer: 'g',
        display: 'G',
        hint: '"guh" sound like in "go"'),
    QuizQuestion(
        prompt: 'H',
        answer: 'h',
        display: 'H',
        hint: '"huh" sound like in "hat"'),
    QuizQuestion(
        prompt: 'I',
        answer: 'i',
        display: 'I',
        hint: '"ih" sound like in "it"'),
    QuizQuestion(
        prompt: 'J',
        answer: 'j',
        display: 'J',
        hint: '"juh" sound like in "jump"'),
    QuizQuestion(
        prompt: 'K',
        answer: 'k',
        display: 'K',
        hint: '"kuh" sound like in "kite"'),
    QuizQuestion(
        prompt: 'L',
        answer: 'l',
        display: 'L',
        hint: '"luh" sound like in "lamp"'),
    QuizQuestion(
        prompt: 'M',
        answer: 'm',
        display: 'M',
        hint: '"muh" sound like in "map"'),
    QuizQuestion(
        prompt: 'N',
        answer: 'n',
        display: 'N',
        hint: '"nuh" sound like in "net"'),
    QuizQuestion(
        prompt: 'O',
        answer: 'o',
        display: 'O',
        hint: '"oh" sound like in "on"'),
    QuizQuestion(
        prompt: 'P',
        answer: 'p',
        display: 'P',
        hint: '"puh" sound like in "pen"'),
    QuizQuestion(
        prompt: 'Q',
        answer: 'q',
        display: 'Q',
        hint: '"kwuh" sound like in "queen"'),
    QuizQuestion(
        prompt: 'R',
        answer: 'r',
        display: 'R',
        hint: '"ruh" sound like in "run"'),
    QuizQuestion(
        prompt: 'S',
        answer: 's',
        display: 'S',
        hint: '"sss" sound like in "sun"'),
    QuizQuestion(
        prompt: 'T',
        answer: 't',
        display: 'T',
        hint: '"tuh" sound like in "tap"'),
    QuizQuestion(
        prompt: 'U',
        answer: 'u',
        display: 'U',
        hint: '"uh" sound like in "up"'),
    QuizQuestion(
        prompt: 'V',
        answer: 'v',
        display: 'V',
        hint: '"vuh" sound like in "van"'),
    QuizQuestion(
        prompt: 'W',
        answer: 'w',
        display: 'W',
        hint: '"wuh" sound like in "wet"'),
    QuizQuestion(
        prompt: 'X',
        answer: 'x',
        display: 'X',
        hint: '"ks" sound like in "fox"'),
    QuizQuestion(
        prompt: 'Y',
        answer: 'y',
        display: 'Y',
        hint: '"yuh" sound like in "yes"'),
    QuizQuestion(
        prompt: 'Z',
        answer: 'z',
        display: 'Z',
        hint: '"zzz" sound like in "zip"'),
  ];

  static const List<QuizQuestion> simpleWord = [
    QuizQuestion(
        prompt: 'bad',
        answer: 'bad',
        display: 'bad',
        hint: 'Not good — opposite of good',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'dad',
        answer: 'dad',
        display: 'dad',
        hint: 'Your father',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'bed',
        answer: 'bed',
        display: 'bed',
        hint: 'Where you sleep',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'big',
        answer: 'big',
        display: 'big',
        hint: 'Large in size',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'dig',
        answer: 'dig',
        display: 'dig',
        hint: 'To move dirt with a shovel',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'pig',
        answer: 'pig',
        display: 'pig',
        hint: 'A pink farm animal that oinks',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'dog',
        answer: 'dog',
        display: 'dog',
        hint: 'A loyal pet that barks',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'bog',
        answer: 'bog',
        display: 'bog',
        hint: 'Wet, muddy ground',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'pod',
        answer: 'pod',
        display: 'pod',
        hint: 'A pea lives in this',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'was',
        answer: 'was',
        display: 'was',
        hint: 'Past tense of "is"',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'saw',
        answer: 'saw',
        display: 'saw',
        hint: 'Past tense of "see"',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'on',
        answer: 'on',
        display: 'on',
        hint: 'On top of something',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'no',
        answer: 'no',
        display: 'no',
        hint: 'The opposite of yes',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'bat',
        answer: 'bat',
        display: 'bat',
        hint: 'Used to hit a ball',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'tab',
        answer: 'tab',
        display: 'tab',
        hint: 'A small tag or flap',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'pot',
        answer: 'pot',
        display: 'pot',
        hint: 'Used to cook soup',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'top',
        answer: 'top',
        display: 'top',
        hint: 'The highest part',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'bit',
        answer: 'bit',
        display: 'bit',
        hint: 'A tiny piece',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'but',
        answer: 'but',
        display: 'but',
        hint: 'Used to show contrast',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'pat',
        answer: 'pat',
        display: 'pat',
        hint: 'To gently tap something',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'pit',
        answer: 'pit',
        display: 'pit',
        hint: 'A deep hole in the ground',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'put',
        answer: 'put',
        display: 'put',
        hint: 'To place something somewhere',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'net',
        answer: 'net',
        display: 'net',
        hint: 'Used to catch fish or butterflies',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'not',
        answer: 'not',
        display: 'not',
        hint: 'Used for negation',
        isDyslexiaFocus: true),
    QuizQuestion(
        prompt: 'nit',
        answer: 'nit',
        display: 'nit',
        hint: 'A tiny louse egg found in hair',
        isDyslexiaFocus: true),
  ];

  static const List<QuizQuestion> nonsenseWord = [
    QuizQuestion(
        prompt: 'zat',
        answer: 'zat',
        display: 'zat',
        hint: 'Sound it out: z-a-t'),
    QuizQuestion(
        prompt: 'pog',
        answer: 'pog',
        display: 'pog',
        hint: 'Sound it out: p-o-g'),
    QuizQuestion(
        prompt: 'bix',
        answer: 'bix',
        display: 'bix',
        hint: 'Sound it out: b-i-x'),
    QuizQuestion(
        prompt: 'fum',
        answer: 'fum',
        display: 'fum',
        hint: 'Sound it out: f-u-m'),
    QuizQuestion(
        prompt: 'vep',
        answer: 'vep',
        display: 'vep',
        hint: 'Sound it out: v-e-p'),
    QuizQuestion(
        prompt: 'dul',
        answer: 'dul',
        display: 'dul',
        hint: 'Sound it out: d-u-l'),
    QuizQuestion(
        prompt: 'nek',
        answer: 'nek',
        display: 'nek',
        hint: 'Sound it out: n-e-k'),
    QuizQuestion(
        prompt: 'wog',
        answer: 'wog',
        display: 'wog',
        hint: 'Sound it out: w-o-g'),
    QuizQuestion(
        prompt: 'jib',
        answer: 'jib',
        display: 'jib',
        hint: 'Sound it out: j-i-b'),
    QuizQuestion(
        prompt: 'rop',
        answer: 'rop',
        display: 'rop',
        hint: 'Sound it out: r-o-p'),
    QuizQuestion(
        prompt: 'tuv',
        answer: 'tuv',
        display: 'tuv',
        hint: 'Sound it out: t-u-v'),
    QuizQuestion(
        prompt: 'maz',
        answer: 'maz',
        display: 'maz',
        hint: 'Sound it out: m-a-z'),
    QuizQuestion(
        prompt: 'lef',
        answer: 'lef',
        display: 'lef',
        hint: 'Sound it out: l-e-f'),
    QuizQuestion(
        prompt: 'hib',
        answer: 'hib',
        display: 'hib',
        hint: 'Sound it out: h-i-b'),
    QuizQuestion(
        prompt: 'kud',
        answer: 'kud',
        display: 'kud',
        hint: 'Sound it out: k-u-d'),
    QuizQuestion(
        prompt: 'sov',
        answer: 'sov',
        display: 'sov',
        hint: 'Sound it out: s-o-v'),
    QuizQuestion(
        prompt: 'gat',
        answer: 'gat',
        display: 'gat',
        hint: 'Sound it out: g-a-t'),
    QuizQuestion(
        prompt: 'piv',
        answer: 'piv',
        display: 'piv',
        hint: 'Sound it out: p-i-v'),
    QuizQuestion(
        prompt: 'dox',
        answer: 'dox',
        display: 'dox',
        hint: 'Sound it out: d-o-x'),
    QuizQuestion(
        prompt: 'feg',
        answer: 'feg',
        display: 'feg',
        hint: 'Sound it out: f-e-g'),
    QuizQuestion(
        prompt: 'bup',
        answer: 'bup',
        display: 'bup',
        hint: 'Sound it out: b-u-p'),
    QuizQuestion(
        prompt: 'niz',
        answer: 'niz',
        display: 'niz',
        hint: 'Sound it out: n-i-z'),
    QuizQuestion(
        prompt: 'cag',
        answer: 'cag',
        display: 'cag',
        hint: 'Sound it out: c-a-g'),
    QuizQuestion(
        prompt: 'tep',
        answer: 'tep',
        display: 'tep',
        hint: 'Sound it out: t-e-p'),
    QuizQuestion(
        prompt: 'wux',
        answer: 'wux',
        display: 'wux',
        hint: 'Sound it out: w-u-x'),
    QuizQuestion(
        prompt: 'zig',
        answer: 'zig',
        display: 'zig',
        hint: 'Sound it out: z-i-g'),
  ];

  static List<QuizQuestion> forMode(QuizMode mode) {
    List<QuizQuestion> bank;
    switch (mode) {
      case QuizMode.letterRecognition:
        bank = letterRecognition;
        break;
      case QuizMode.letterSound:
        bank = letterSound;
        break;
      case QuizMode.simpleWord:
        bank = simpleWord;
        break;
      case QuizMode.nonsenseWord:
        bank = nonsenseWord;
        break;
    }
    final shuffled = [...bank]..shuffle(Random());
    return shuffled.take(26).toList();
  }
}

// ─── Answer Checking ──────────────────────────────────────────────────────────

class AnswerChecker {
  static const Map<String, List<String>> _letterNameMap = {
    'a': [
      'a',
      'ay',
      'eh',
      'hey',
      'ae',
      'eight',
      'aye',
      'alphabet a',
      'ah',
      'i',
      'and',
      'an'
    ],
    'b': [
      'b',
      'be',
      'bee',
      'pea',
      'bee',
      'me',
      'bead',
      'beat',
      'alphabet b',
      'bee'
    ],
    'c': ['c', 'see', 'sea', 'si', 'she', 'seen', 'scene', 'alphabet c', 'sea'],
    'd': [
      'd',
      'de',
      'dee',
      'the',
      'di',
      'do',
      'day',
      'deep',
      'alphabet d',
      'dee'
    ],
    'e': ['e', 'ee', 'he', 'the', 'she', 'eat', 'each', 'alphabet e', 'ea'],
    'f': ['f', 'ef', 'eff', 'if', 'off', 'after', 'half', 'alphabet f', 'eff'],
    'g': ['g', 'gee', 'ji', 'jee', 'jay', 'jeep', 'gym', 'alphabet g', 'jee'],
    'h': [
      'h',
      'aitch',
      'haitch',
      'age',
      'each',
      'edge',
      'h',
      'alphabet h',
      'aitch'
    ],
    'i': [
      'i',
      'eye',
      'ai',
      'aye',
      'hi',
      'high',
      'eye',
      'i',
      'alphabet i',
      'ai'
    ],
    'j': ['j', 'jay', 'je', 'jae', 'gee', 'joke', 'joy', 'alphabet j', 'jay'],
    'k': [
      'k',
      'kay',
      'ca',
      'ke',
      'okay',
      'can',
      'key',
      'cake',
      'alphabet k',
      'kay'
    ],
    'l': ['l', 'el', 'ell', 'all', 'hell', 'well', 'alphabet l', 'ell'],
    'm': ['m', 'em', 'emma', 'am', 'and', 'my', 'me', 'alphabet m', 'emm'],
    'n': ['n', 'en', 'inn', 'an', 'and', 'in', 'on', 'no', 'alphabet n', 'enn'],
    'o': ['o', 'oh', 'owe', 'a', 'all', 'old', 'over', 'alphabet o', 'ohh'],
    'p': [
      'p',
      'pe',
      'pee',
      'pi',
      'b',
      'pea',
      'pie',
      'pay',
      'alphabet p',
      'pee'
    ],
    'q': [
      'q',
      'queue',
      'cue',
      'kyun',
      'ku',
      'kyu',
      'que',
      'u',
      'you',
      'cute',
      'alphabet q',
      'cue'
    ],
    'r': ['r', 'are', 'ar', 'our', 'or', 'art', 'car', 'alphabet r', 'are'],
    's': [
      's',
      'es',
      'ess',
      'is',
      'as',
      'has',
      'yes',
      'us',
      'alphabet s',
      'ess'
    ],
    't': [
      't',
      'te',
      'tee',
      'ti',
      'to',
      'too',
      'two',
      'tea',
      'tie',
      'alphabet t',
      'tee'
    ],
    'u': ['u', 'you', 'yew', 'view', 'to', 'do', 'who', 'alphabet u', 'yew'],
    'v': [
      'v',
      've',
      'vee',
      'vi',
      'we',
      'the',
      'view',
      'very',
      'alphabet v',
      'vee'
    ],
    'w': [
      'w',
      'double u',
      'doubleu',
      'doubleyou',
      'double you',
      'you',
      'we',
      'way',
      'alphabet w',
      'double u'
    ],
    'x': [
      'x',
      'ex',
      'eks',
      'acts',
      'axe',
      'eggs',
      'extra',
      'alphabet x',
      'eks'
    ],
    'y': [
      'y',
      'why',
      'wi',
      'wye',
      'white',
      'way',
      'weigh',
      'my',
      'eye',
      'i',
      'alphabet y',
      'why'
    ],
    'z': ['z', 'zed', 'zee', 'ze', 'the', 'zoo', 'alphabet z', 'zee'],
  };

  static const Map<String, List<String>> _letterSoundMap = {
    'a': ['a', 'ah', 'aa', 'uh', 'ay', 'aye'],
    'b': ['b', 'buh', 'bah', 'ba', 'be', 'bu', 'bub', 'bee'],
    'c': ['c', 'k', 'kuh', 'cuh', 'ca', 'kah', 'cah', 'see'],
    'd': ['d', 'duh', 'dah', 'da', 'de', 'do', 'dee'],
    'e': ['e', 'eh', 'ee', 'he', 'the'],
    'f': ['f', 'fuh', 'ff', 'fff', 'eff', 'if'],
    'g': ['g', 'guh', 'gah', 'ga', 'gee'],
    'h': ['h', 'huh', 'hah', 'ha', 'aitch'],
    'i': ['i', 'ih', 'ee', 'eye'],
    'j': ['j', 'juh', 'jah', 'ja', 'jay'],
    'k': ['k', 'kuh', 'kah', 'ka', 'kay'],
    'l': ['l', 'luh', 'lah', 'la', 'el', 'ell'],
    'm': ['m', 'muh', 'mah', 'ma', 'mm', 'mmm', 'mmmm', 'em', 'am'],
    'n': ['n', 'nuh', 'nah', 'na', 'nn', 'nnn', 'en', 'an', 'in'],
    'o': ['o', 'oh', 'ah', 'aw', 'ow'],
    'p': ['p', 'puh', 'pah', 'pa', 'pee'],
    'q': ['q', 'kw', 'kuh', 'qu', 'cue'],
    'r': ['r', 'ruh', 'rah', 'ra', 'rr', 'rrr', 'are', 'ar'],
    's': ['s', 'ss', 'sss', 'ssss', 'sh', 'sa', 'ess', 'is', 'as'],
    't': ['t', 'tuh', 'tah', 'ta', 'tee'],
    'u': ['u', 'uh', 'yew', 'you'],
    'v': ['v', 'vuh', 'vah', 'va', 'vv', 'vee'],
    'w': ['w', 'wuh', 'wah', 'wa', 'waa', 'double u'],
    'x': ['x', 'ks', 'z', 'ex', 'eks'],
    'y': ['y', 'yuh', 'yah', 'ya', 'why'],
    'z': ['z', 'zuh', 'zah', 'za', 'zz', 'zzz', 'zee', 'zed'],
  };

  static const Map<String, List<String>> _nonsenseWordMap = {
    'zat': [
      'that',
      'sat',
      'zap',
      'zag',
      'zad',
      'zac',
      'z a t',
      'z-a-t',
      'fat',
      'hat',
      'vat',
      'zat'
    ],
    'pog': [
      'pop',
      'pod',
      'peg',
      'pug',
      'hog',
      'bog',
      'poker',
      'polar',
      'pool',
      'page',
      'pong',
      'pog',
      'paw'
    ],
    'bix': [
      'bits',
      'big',
      'fix',
      'mix',
      'six',
      'bike',
      'back',
      'box',
      'pics',
      'picks',
      'pix',
      'bix'
    ],
    'fum': [
      'from',
      'fun',
      'farm',
      'firm',
      'some',
      'thumb',
      'form',
      'foam',
      'phone',
      'fine',
      'film',
      'fum'
    ],
    'vep': [
      'step',
      'vet',
      'web',
      'very',
      'vip',
      'map',
      'vape',
      'veep',
      'beep',
      'bet',
      'wet',
      'vop',
      'vep'
    ],
    'dul': [
      'dual',
      'dull',
      'doll',
      'dell',
      'bull',
      'do',
      'due',
      'duly',
      'door',
      'dale',
      'dul'
    ],
    'nek': ['neck', 'next', 'net', 'nick', 'knick', 'neck'],
    'wog': [
      'walk',
      'work',
      'vog',
      'vob',
      'log',
      'fog',
      'wag',
      'wig',
      'woke',
      'log',
      'walk',
      'wog'
    ],
    'jib': [
      'job',
      'gym',
      'jet',
      'bib',
      'jibe',
      'chip',
      'cheap',
      'jump',
      'jab',
      'gem',
      'jib',
      'jip',
      'gyp',
      'chip',
      'skip'
    ],
    'rop': [
      'rope',
      'rock',
      'rob',
      'rap',
      'rip',
      'rub',
      'rod',
      'road',
      'wrote',
      'roll',
      'rop',
      'wrap',
      'up',
      'hope',
      'help',
      'off',
      'raw',
      'top',
      'hop'
    ],
    'tuv': [
      'tough',
      'tv',
      'tub',
      'top',
      'dove',
      'two',
      'tube',
      'to',
      'too',
      'tab',
      'tuv',
      'move',
      'of',
      'off',
      'above',
      'have'
    ],
    'maz': [
      'mass',
      'max',
      'mad',
      'maze',
      'may',
      'map',
      'mouse',
      'mess',
      'maz',
      'math',
      'mace',
      'match'
    ],
    'lef': [
      'left',
      'leaf',
      'life',
      'laugh',
      'lift',
      'led',
      'let',
      'leafy',
      'laughing',
      'lef',
      'less',
      'level',
      'if',
      'off',
      'f',
      'ef'
    ],
    'hib': [
      'hip',
      'hit',
      'hide',
      'him',
      'hub',
      'herb',
      'hib',
      'head',
      'hip hop',
      'his',
      'hip'
    ],
    'kud': [
      'could',
      'good',
      'kid',
      'cod',
      'card',
      'could',
      'kind',
      'cold',
      'kud'
    ],
    'sov': [
      'soft',
      'solve',
      'save',
      'so',
      'soave',
      'serve',
      'soap',
      'soup',
      'salt',
      'self',
      'sov',
      'saw',
      'solve',
      'south'
    ],
    'gat': ['get', 'got', 'gate', 'gap', 'gas', 'gat'],
    'piv': [
      'pivot',
      'pin',
      'pig',
      'pav',
      'pave',
      'peave',
      'five',
      'give',
      'if',
      'live',
      'leave',
      'beef',
      'peep',
      'brief',
      'pipe',
      'bit',
      'piv',
      'it',
      'of',
      'with',
      'be',
      'peev',
      'piff',
      'iv'
    ],
    'dox': [
      'dogs',
      'box',
      'ducks',
      'dock',
      'dots',
      'dark',
      'box',
      'duck',
      'dot',
      'dox'
    ],
    'feg': [
      'fig',
      'fog',
      'flag',
      'fake',
      'fed',
      'fey',
      'face',
      'fog',
      'bag',
      'fag',
      'feg'
    ],
    'bup': [
      'pup',
      'bus',
      'but',
      'bob',
      'bub',
      'beep',
      'up',
      'cup',
      'pop',
      'pup',
      'book',
      'buck',
      'bup',
      'butt',
      'tub',
      'sub'
    ],
    'niz': [
      'nice',
      'knees',
      'near',
      'noise',
      'niece',
      'news',
      'night',
      'knife',
      'niz',
      'needs',
      'is',
      'as'
    ],
    'cag': ['cage', 'can', 'cog', 'cake', 'cap', 'cage', 'cog', 'cag'],
    'tep': [
      'tip',
      'tap',
      'step',
      'top',
      'tape',
      'temp',
      'test',
      'take',
      'deep',
      'tep',
      'type',
      'the',
      'p',
      'step'
    ],
    'ef': ['f', 'if', 'off', 'eff', 'eh', 'f', 'half', 'leaf', 'lef'],
    'wux': [
      'works',
      'wax',
      'wash',
      'walks',
      'weeks',
      'books',
      'bucks',
      'ducks',
      'box',
      'walks',
      'wux'
    ],
    'zig': [
      'wig',
      'big',
      'dig',
      'fig',
      'pig',
      'ziggy',
      'sig',
      'zip',
      'zag',
      'wig',
      'zig'
    ],
  };

  static String normalize(String text) {
    return text
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r"[.,'\-]"), '')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  static int _levenshtein(String s, String t) {
    if (s == t) return 0;
    if (s.isEmpty) return t.length;
    if (t.isEmpty) return s.length;
    List<int> v0 = List<int>.generate(t.length + 1, (i) => i);
    List<int> v1 = List<int>.filled(t.length + 1, 0);
    for (int i = 0; i < s.length; i++) {
      v1[0] = i + 1;
      for (int j = 0; j < t.length; j++) {
        int cost = (s[i] == t[j]) ? 0 : 1;
        v1[j + 1] = [v1[j] + 1, v0[j + 1] + 1, v0[j] + cost]
            .reduce((a, b) => a < b ? a : b);
      }
      for (int j = 0; j < t.length + 1; j++) {
        v0[j] = v1[j];
      }
    }
    return v0[t.length];
  }

  static bool check(QuizMode mode, QuizQuestion question, String spoken) {
    final s = normalize(spoken);
    final a = normalize(question.answer);
    if (s.isEmpty) return false;
    final words = s.split(' ');
    if (s == a || words.contains(a)) return true;

    if (mode == QuizMode.letterRecognition) {
      final accepted = _letterNameMap[a] ?? [a];
      for (final w in words) {
        if (accepted.contains(w)) return true;
      }
      if (accepted.contains(s)) return true;

      // Substring matching for variations like "A A"
      for (final variant in accepted) {
        if (s.contains(variant)) return true;
      }
      return false;
    }

    if (mode == QuizMode.letterSound) {
      final accepted = _letterSoundMap[a] ?? [a];
      final joined = s.replaceAll(' ', '');
      final aHash = _getPhoneticHash(a);

      // 1. Precise & Substring Match
      if (s == a || words.contains(a) || joined == a || s.contains(a))
        return true;
      for (final w in words) {
        if (accepted.contains(w)) return true;
      }
      for (final variant in accepted) {
        if (s.contains(variant)) return true;
        if (joined.contains(variant)) return true;
      }

      // 2. Phonetic Hash Match
      if (_getPhoneticHash(s) == aHash || _getPhoneticHash(joined) == aHash)
        return true;
      for (final w in words) {
        final wh = _getPhoneticHash(w);
        if (wh.isEmpty) continue;
        if (wh == aHash) return true;
        for (final variant in accepted) {
          if (_getPhoneticHash(variant) == wh) return true;
        }
      }

      // 3. Skeleton Match (Crucial for "sss" vs "ess")
      final sCons = s.replaceAll(RegExp(r'[aeiou\s]'), '');
      final aCons = a.replaceAll(RegExp(r'[aeiou\s]'), '');
      if (sCons.isNotEmpty && aCons.isNotEmpty) {
        if (sCons == aCons) return true;
        if (_levenshtein(sCons, aCons) <= 1) return true;
      }
      return false;
    }

    if (mode == QuizMode.simpleWord) {
      return s == a || words.contains(a);
    }

    if (mode == QuizMode.nonsenseWord) {
      final joined = s.replaceAll(' ', '');

      // 1. Precise match
      if (s == a || words.contains(a) || joined == a || s.contains(a))
        return true;

      // 2. Phonetic Hash Matching (Entirely New Strategy)
      final aHash = _getPhoneticHash(a);
      for (final w in words) {
        if (_getPhoneticHash(w) == aHash) return true;
      }
      if (_getPhoneticHash(s) == aHash || _getPhoneticHash(joined) == aHash)
        return true;

      // 3. Fallback: Dictionary match
      final accepted = _nonsenseWordMap[a] ?? [a];
      for (final w in words) {
        if (accepted.contains(w)) return true;
      }

      // 4. Fallback: Skeleton Levenshtein (Lenient)
      final sCons = s.replaceAll(RegExp(r'[aeiou\s]'), '');
      final aCons = a.replaceAll(RegExp(r'[aeiou\s]'), '');
      if (sCons.length >= 1 && aCons.length >= 1) {
        if (_levenshtein(sCons, aCons) <= 1) return true;
      }

      return false;
    }
    return false;
  }

  static String _getPhoneticHash(String text) {
    String s = text.toLowerCase().trim();
    if (s.isEmpty) return "";

    // If it's a very short word or vowel-heavy, we handle it differently
    final consonants = s.replaceAll(RegExp(r'[aeiou\s\-]'), '');

    // For letter names like "A", "E", "I", "O", "U" (Vowel-only hashes)
    if (consonants.isEmpty) return "v-${s.substring(0, min(1, s.length))}";

    final res = StringBuffer();
    for (int i = 0; i < consonants.length; i++) {
      final char = consonants[i];
      if ('pb'.contains(char))
        res.write('1');
      else if ('td'.contains(char))
        res.write('2');
      else if ('kgcq'.contains(char))
        res.write('3');
      else if ('fv'.contains(char))
        res.write('4');
      else if ('szthx'.contains(char))
        res.write('5');
      else if ('mn'.contains(char))
        res.write('6');
      else if ('lr'.contains(char))
        res.write('7');
      else if ('whyj'.contains(char))
        res.write('8');
      else
        res.write(char);
    }
    return res.toString();
  }
}
// ─── History Entry ────────────────────────────────────────────────────────────

class QuizHistoryEntry {
  final QuizQuestion question;
  final String spoken;
  final bool correct;

  const QuizHistoryEntry({
    required this.question,
    required this.spoken,
    required this.correct,
  });
}

// ═══════════════════════════════════════════════════════════════════════════════
// MAIN SCREEN WIDGET
// ═══════════════════════════════════════════════════════════════════════════════

class LetterWordFunScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onComplete;

  const LetterWordFunScreen({
    super.key,
    required this.onBack,
    required this.onComplete,
  });

  @override
  State<LetterWordFunScreen> createState() => _LetterWordFunScreenState();
}

class _LetterWordFunScreenState extends State<LetterWordFunScreen>
    with TickerProviderStateMixin {
  // ── Screen state ──────────────────────────────────────────────────────────
  int _screen = 0; // 0=mode select, 1=quiz, 2=results

  // ── Quiz state ────────────────────────────────────────────────────────────
  QuizMode _mode = QuizMode.letterRecognition;
  List<QuizQuestion> _questions = [];
  int _currentIdx = 0;
  int _totalScore = 0;
  List<QuizHistoryEntry> _history = [];
  bool _submitted = false;

  // ── Font size ─────────────────────────────────────────────────────────────
  double _fontSize = 72;

  // ── Timer ─────────────────────────────────────────────────────────────────
  static const int _timeLimit = 20;
  int _timeRemaining = _timeLimit;
  Timer? _countdownTimer;

  // ── Speech ────────────────────────────────────────────────────────────────
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _speechAvailable = false;
  bool _listening = false;
  String _spokenText = '';
  double _soundLevel = 0.0;

  // Web-specific: on Chrome/Edge the Web Speech API auto-stops after a pause.
  // We track whether the user has explicitly stopped to avoid double-submits.
  bool _webListeningActive = false;
  bool _heardSound = false;
  int _charOffset =
      0; // EXPERT: Track where the current question's speech starts in the continuous stream

  // ── Saving state ──────────────────────────────────────────────────────────
  bool _saving = false;
  bool _saved = false;
  bool _isGeneratingReport = false;

  // ── Manual Silence Detection ──────────────────────────────────────────────
  // Used to "flush" single-syllable inputs like "R" or "Y" that get stuck
  // in the STT buffer on some devices/browsers.
  Timer? _silenceTimer;

  // ── Animation controllers ─────────────────────────────────────────────────
  late AnimationController _cardCtrl;
  late Animation<double> _cardScale;
  late Animation<double> _cardOpacity;

  late AnimationController _pulseCtrl;
  late Animation<double> _pulse;

  late AnimationController _ringCtrl;
  late Animation<double> _ringScale;
  late Animation<double> _ringOpacity;

  late AnimationController _micPulseCtrl;
  late Animation<double> _micPulse;

  late AnimationController _dotCtrl;
  late Animation<double> _dotOpacity;

  // ── Colors ────────────────────────────────────────────────────────────────
  static const _green = Color(0xFF10B981);
  static const _red = Color(0xFFEF4444);
  static const _purple = Color(0xFF7C3AED);
  static const _amber = Color(0xFFF59E0B);
  static const _bg = Color(0xFFF8F9FC);

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _initSpeech();
  }

  // ── Speech initialisation ─────────────────────────────────────────────────
  Future<void> _initSpeech() async {
    _speechAvailable = await _speech.initialize(
      finalTimeout: const Duration(
          milliseconds: 2000), // Give engine more time to process short letters
      onError: (e) {
        debugPrint('STT error: ${e.errorMsg}');
        if (!mounted) return;

        // ── FIX #3: Handle error_no_match rescue ──
        if (e.errorMsg == 'error_no_match') {
          if (!_submitted && _spokenText.isNotEmpty) {
            _doSubmit(_spokenText);
            return;
          }
        }

        setState(() {
          _listening = false;
          _webListeningActive = false;
          _soundLevel = 0.0;
        });
        if (!_submitted && _spokenText.isNotEmpty) {
          _doSubmit(_spokenText);
        }
      },
      onStatus: (status) {
        debugPrint('STT status: $status');
        if ((status == stt.SpeechToText.doneStatus ||
                status == stt.SpeechToText.notListeningStatus) &&
            mounted) {
          if (_listening) {
            setState(() {
              _listening = false;
              _webListeningActive = false;
              _soundLevel = 0.0;
            });
          }
          if (!_submitted && _spokenText.isNotEmpty) {
            _doSubmit(_spokenText);
          }
        }
      },
    );
    if (mounted) setState(() {});
  }

  void _initAnimations() {
    _cardCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _cardScale = Tween<double>(begin: 0.8, end: 1.0)
        .animate(CurvedAnimation(parent: _cardCtrl, curve: Curves.easeOut));
    _cardOpacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _cardCtrl, curve: Curves.easeOut));

    _pulseCtrl =
        AnimationController(vsync: this, duration: const Duration(seconds: 2))
          ..repeat(reverse: true);
    _pulse = Tween<double>(begin: 1.0, end: 1.04)
        .animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));

    _ringCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1000))
      ..repeat();
    _ringScale = Tween<double>(begin: 1.0, end: 1.5)
        .animate(CurvedAnimation(parent: _ringCtrl, curve: Curves.easeOut));
    _ringOpacity = Tween<double>(begin: 0.5, end: 0.0)
        .animate(CurvedAnimation(parent: _ringCtrl, curve: Curves.easeOut));

    _micPulseCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500))
      ..repeat(reverse: true);
    _micPulse = Tween<double>(begin: 1.0, end: 1.25).animate(
        CurvedAnimation(parent: _micPulseCtrl, curve: Curves.easeInOut));

    _dotCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 800))
      ..repeat(reverse: true);
    _dotOpacity = Tween<double>(begin: 0.4, end: 1.0)
        .animate(CurvedAnimation(parent: _dotCtrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _cardCtrl.dispose();
    _pulseCtrl.dispose();
    _ringCtrl.dispose();
    _micPulseCtrl.dispose();
    _dotCtrl.dispose();
    _countdownTimer?.cancel();
    _silenceTimer?.cancel();
    _speech.stop();
    super.dispose();
  }

  // ── Quiz flow ─────────────────────────────────────────────────────────────

  void _startQuiz(QuizMode mode) {
    setState(() {
      _mode = mode;
      _questions = QuestionBank.forMode(mode);
      _currentIdx = 0;
      _totalScore = 0;
      _history = [];
      _screen = 1;
    });
    _loadQuestion();
  }

  void _loadQuestion() {
    _countdownTimer?.cancel();

    // ── Reverted to Clean Question-by-Question Transitions ──
    _speech.cancel();
    _charOffset = 0;

    setState(() {
      _submitted = false;
      _listening = false;
      _webListeningActive = false;
      _spokenText = '';
      _timeRemaining = _timeLimit;
    });
    _cardCtrl.forward(from: 0);
    _startTimer();
  }

  void _startTimer() {
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _timeRemaining--);
      if (_timeRemaining <= 0) {
        t.cancel();
        _autoSubmit();
      }
    });
  }

  void _autoSubmit() {
    if (_submitted) return;
    _doSubmit(_spokenText.isEmpty ? '(no answer)' : _spokenText);
  }

  void _doSubmit(String spoken) {
    if (_submitted) return;
    _countdownTimer?.cancel();
    _speech.stop();

    final q = _questions[_currentIdx];
    final correct = AnswerChecker.check(_mode, q, spoken);
    final score = correct ? 1 : 0;

    setState(() {
      _submitted = true;
      _listening = false;
      _webListeningActive = false;
      _totalScore += score;
      _history.add(QuizHistoryEntry(
        question: q,
        spoken: spoken,
        correct: correct,
      ));
    });

    _showFeedback(q, spoken, correct, score);
  }

  // ── Speech ────────────────────────────────────────────────────────────────

  void _handleMicTap() {
    if (_submitted) return;

    if (!_speechAvailable) {
      final msg = kIsWeb
          ? 'Please allow microphone access in your browser and try again.'
          : 'Microphone not available on this device.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
      return;
    }

    if (_listening) {
      _speech.stop();
      setState(() {
        _listening = false;
        _webListeningActive = false;
      });
      return;
    }

    setState(() {
      _listening = true;
      _webListeningActive = true;
      _spokenText = '';
      _heardSound = false;
    });

    final listeningForIdx = _currentIdx;
    _silenceTimer?.cancel();

    // ── WARM UP DELAY ──
    Future.delayed(const Duration(milliseconds: 300), () {
      if (!mounted || !_listening) return;

      _speech.listen(
        onResult: (result) {
          if (!mounted || _currentIdx != listeningForIdx) return;

          final words = result.recognizedWords;
          setState(() => _spokenText = words);

          _silenceTimer?.cancel();
          _silenceTimer = Timer(const Duration(milliseconds: 900), () {
            if (_listening &&
                mounted &&
                !_submitted &&
                _spokenText.isNotEmpty) {
              _speech.stop();
              _doSubmit(_spokenText);
            }
          });

          final q = _questions[_currentIdx];
          if (AnswerChecker.check(_mode, q, words)) {
            _silenceTimer?.cancel();
            _speech.stop();
            _doSubmit(words);
            return;
          }

          if (result.finalResult && words.isNotEmpty) {
            _silenceTimer?.cancel();
            if (_listening && mounted) {
              _speech.stop();
              _doSubmit(words);
            }
          }
        },
        onSoundLevelChange: (level) {
          if (!mounted || !_listening) return;
          setState(() => _soundLevel = level);

          if (level > 4.5) {
            if (!_heardSound) setState(() => _heardSound = true);
            _silenceTimer?.cancel();
            _silenceTimer = null;
          }

          if (level < 2.0) {
            // Aggressive timeouts ONLY for Sounding and Nonsense
            final isAggressive =
                _mode == QuizMode.letterSound || _mode == QuizMode.nonsenseWord;
            final timeout = isAggressive
                ? (_spokenText.isEmpty
                    ? const Duration(milliseconds: 800)
                    : const Duration(milliseconds: 500))
                : (_spokenText.isEmpty
                    ? const Duration(milliseconds: 2500)
                    : const Duration(milliseconds: 1500));

            _silenceTimer ??= Timer(timeout, () {
              if (_listening && mounted && !_submitted) {
                _speech.stop();
                final submitDelay = isAggressive ? 400 : 800;
                Timer(Duration(milliseconds: submitDelay), () {
                  if (_listening && mounted && !_submitted) {
                    _doSubmit(_spokenText);
                  }
                });
              }
            });
          } else {
            _silenceTimer?.cancel();
            _silenceTimer = null;
          }
        },
        listenFor: const Duration(seconds: 15),
        pauseFor: const Duration(seconds: 10), // Use manual timer instead
        localeId: _kSttLocale,
        cancelOnError: false,
        partialResults: true,
        listenMode: stt.ListenMode.dictation,
      );
    });
  }

  // ── Feedback overlay ──────────────────────────────────────────────────────

  void _showFeedback(QuizQuestion q, String spoken, bool correct, int score) {
    final isLast = _currentIdx >= _questions.length - 1;

    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black54,
      builder: (_) => _FeedbackDialog(
        question: q,
        spoken: spoken,
        correct: correct,
        score: score,
        mode: _mode,
        isLast: isLast,
        onNext: () {
          Navigator.of(context).pop();
          if (isLast) {
            _showResults();
          } else {
            setState(() => _currentIdx++);
            _loadQuestion();
          }
        },
      ),
    );
  }

  // ── Results ───────────────────────────────────────────────────────────────

  void _showResults() {
    setState(() => _screen = 2);
    _saveToSupabase();
  }

  Future<void> _saveToSupabase() async {
    setState(() => _saving = true);
    try {
      final supabase = Supabase.instance.client;
      final userId = supabase.auth.currentUser?.id;

      final correct = _history.where((h) => h.correct).length;
      final total = _questions.length;
      final pct = (correct / total * 100).round();

      await supabase.from(_kResultsTable).insert({
        'user_id': userId,
        'mode': _mode.name,
        'total_questions': total,
        'correct_answers': correct,
        'score': _totalScore,
        'accuracy_percent': pct,
        'question_breakdown': _history
            .map((h) => {
                  'prompt': h.question.display,
                  'answer': h.question.answer,
                  'spoken': h.spoken,
                  'correct': h.correct,
                })
            .toList(),
        'created_at': DateTime.now().toIso8601String(),
      });

      if (mounted)
        setState(() {
          _saving = false;
          _saved = true;
        });
    } catch (e) {
      debugPrint('Supabase save error: $e');
      if (mounted) setState(() => _saving = false);
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  void _decreaseFontSize() =>
      setState(() => _fontSize = (_fontSize - 8).clamp(24.0, 96.0));

  void _increaseFontSize() =>
      setState(() => _fontSize = (_fontSize + 8).clamp(24.0, 96.0));

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: _screen == 0
            ? _buildModeSelection()
            : _screen == 1
                ? _buildQuiz()
                : _buildResults(),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // SCREEN 0 — Mode Selection
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildModeSelection() {
    return Column(
      key: const ValueKey('mode'),
      children: [
        _buildTopBar(title: 'Letter & Word Fun 📖', showFontControls: false),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Welcome card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_purple, Color(0xFF8B5CF6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: _purple.withValues(alpha: 0.3),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Your Learning Path 🌟',
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: Colors.white)),
                      const SizedBox(height: 6),
                      const Text(
                          '26 questions · 20 seconds each · Speak your answer aloud!',
                          style: TextStyle(
                              fontSize: 13,
                              color: Colors.white70,
                              height: 1.5)),
                      // Web notice shown only on web builds
                      if (kIsWeb) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            '🌐 Web mode: allow mic access when prompted by your browser.',
                            style:
                                TextStyle(fontSize: 11, color: Colors.white70),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const Text('Choose a Quiz Mode',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF6B7280),
                        letterSpacing: 1.5)),
                const SizedBox(height: 12),
                ...QuizMode.values.map((mode) => _ModeCard(
                      mode: mode,
                      onTap: () => _startQuiz(mode),
                    )),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // SCREEN 1 — Quiz
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildQuiz() {
    final q = _questions[_currentIdx];
    final total = _questions.length;
    final progress = (_currentIdx + 1) / total;
    final timerFrac = _timeRemaining / _timeLimit;

    Color timerColor = _green;
    if (_timeRemaining <= 5)
      timerColor = _red;
    else if (_timeRemaining <= 10) timerColor = _amber;

    return Column(
      key: const ValueKey('quiz'),
      children: [
        _buildTopBar(
          title: _mode.label,
          showFontControls: true,
          progressValue: progress,
          trailing: Row(
            children: [
              Text('Q${_currentIdx + 1}/$total',
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF6B7280))),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [_purple, Color(0xFF8B5CF6)]),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text('⭐ $_totalScore pts',
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                children: [
                  const SizedBox(height: 20),
                  _TimerRing(
                    fraction: timerFrac,
                    seconds: _timeRemaining,
                    color: timerColor,
                  ),
                  const SizedBox(height: 20),
                  Text(_mode.instruction,
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF6B7280),
                          letterSpacing: 0.5)),
                  const SizedBox(height: 12),
                  if (q.isDyslexiaFocus)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 4),
                      decoration: BoxDecoration(
                        color: _amber.withValues(alpha: 0.12),
                        border:
                            Border.all(color: _amber.withValues(alpha: 0.4)),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text('⚠️ Dyslexia Focus Word',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: _amber)),
                    ),
                  ScaleTransition(
                    scale: _cardScale,
                    child: FadeTransition(
                      opacity: _cardOpacity,
                      child: ScaleTransition(
                        scale: _pulse,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 32, vertical: 36),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: _green, width: 3),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x1F000000),
                                blurRadius: 24,
                                offset: Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Text(
                            q.display,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: _fontSize,
                              fontWeight: FontWeight.w800,
                              color: _green,
                              fontFamily: 'Nunito',
                              letterSpacing: _fontSize * 0.04,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(q.hint,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF6B7280),
                          fontStyle: FontStyle.italic)),
                  const SizedBox(height: 28),
                  const SizedBox.shrink(),
                  const SizedBox(height: 24),
                  _MicButton(
                    listening: _listening,
                    onTap: _handleMicTap,
                    ringScale: _ringScale,
                    ringOpacity: _ringOpacity,
                    micPulse: _micPulse,
                    soundLevel: _soundLevel,
                    enabled: !_submitted,
                  ),
                  const SizedBox(height: 16),
                  if (_listening)
                    AnimatedBuilder(
                      animation: _dotOpacity,
                      builder: (_, __) => Opacity(
                        opacity: _dotOpacity.value,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                  color: _red, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              kIsWeb
                                  ? 'Listening… (speak clearly into your mic)'
                                  : 'Listening…',
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: _red),
                            ),
                          ],
                        ),
                      ),
                    ),
                  // Simple Word: Keep original behavior (hide button while listening)
                  // Other modes: Show button immediately so user isn't stuck
                  if ((_spokenText.isNotEmpty || _listening) &&
                      !_submitted) ...[
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => _doSubmit(_spokenText),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _purple,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(30)),
                        ),
                        child: Text(
                            _listening ? 'Stop & Submit →' : 'Submit Answer →',
                            style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: Colors.white)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // SCREEN 2 — Results
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildResults() {
    final total = _questions.length;
    final correctCount = _history.where((h) => h.correct).length;
    final pct = total > 0 ? (correctCount / total * 100).roundToDouble() : 0.0;

    String riskLevel, riskLabel, riskEmoji;
    Color riskColor, riskBg;

    if (pct >= 85) {
      riskLevel = 'low_risk';
      riskLabel = 'Low Risk';
      riskEmoji = '🟢';
      riskColor = const Color(0xFF10B981);
      riskBg = const Color(0xFFE6F9F0);
    } else if (pct >= 60) {
      riskLevel = 'at_risk';
      riskLabel = 'At Risk';
      riskEmoji = '🟡';
      riskColor = const Color(0xFFF59E0B);
      riskBg = const Color(0xFFFFF8E1);
    } else {
      riskLevel = 'high_risk';
      riskLabel = 'High Risk';
      riskEmoji = '🔴';
      riskColor = const Color(0xFFEF4444);
      riskBg = const Color(0xFFFDECEA);
    }

    final modeLabel = _mode == QuizMode.letterRecognition
        ? 'Letter Recognition'
        : _mode == QuizMode.letterSound
            ? 'Letter Sounding'
            : _mode == QuizMode.simpleWord
                ? 'Simple Word'
                : 'Nonsense Word';

    return Column(
      key: const ValueKey('results'),
      children: [
        _buildTopBar(
          title: 'Assessment Results',
          showFontControls: false,
          onBack: () => setState(() => _screen = 0),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Center(
                  child: Text('🏆', style: TextStyle(fontSize: 70)),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Assessment Complete!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Great job! You\'ve completed this module.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: Color(0xFF6B7280)),
                ),
                const SizedBox(height: 32),

                // Score card
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${pct.toInt()}%',
                        style: TextStyle(
                          fontSize: 64,
                          fontWeight: FontWeight.w900,
                          color: riskColor,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: riskBg,
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Text(
                          '$riskEmoji $riskLabel',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: riskColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        pct >= 85
                            ? 'Excellent accuracy! Keep up the great work.'
                            : pct >= 60
                                ? 'Good progress. A bit more practice will help!'
                                : 'Consider reviewing this module to improve accuracy.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 14, color: Color(0xFF6B7280), height: 1.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Breakdown card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Module Performance',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF1F2937)),
                      ),
                      const SizedBox(height: 16),
                      _buildBreakdownItem(
                        label: modeLabel,
                        correct: correctCount,
                        total: total,
                        color: riskColor,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),

                // Download Button
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_purple, Color(0xFF8B5CF6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: _purple.withValues(alpha: 0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ElevatedButton.icon(
                    onPressed: _isGeneratingReport ? null : _downloadPDFReport,
                    icon: _isGeneratingReport
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded, color: Colors.white),
                    label: Text(
                      _isGeneratingReport ? 'Generating...' : 'Download Report (PDF)',
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Colors.white),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      minimumSize: const Size(double.infinity, 56),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Return Home Button
                OutlinedButton(
                  onPressed: widget.onBack,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    minimumSize: const Size(double.infinity, 56),
                    side: const BorderSide(color: _purple, width: 2),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text(
                    'Return Home',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _purple),
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBreakdownItem({
    required String label,
    required int correct,
    required int total,
    required Color color,
  }) {
    final double pct = total > 0 ? correct / total : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF4B5563))),
            Text('$correct/$total',
                style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1F2937))),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 10,
            backgroundColor: const Color(0xFFE5E7EB),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }

  Future<void> _downloadPDFReport() async {
    setState(() => _isGeneratingReport = true);
    try {
      String studentName = 'Student';
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        final profile = await Supabase.instance.client
            .from('profiles')
            .select('full_name')
            .eq('id', user.id)
            .maybeSingle();
        if (profile != null && profile['full_name'] != null) {
          studentName = profile['full_name'];
        }
      }

      final total = _questions.length;
      final correctCount = _history.where((h) => h.correct).length;
      final pct = total > 0 ? (correctCount / total * 100) : 0.0;

      final historyData = _history
          .map((h) => {
                'prompt': h.question.display,
                'spoken': h.spoken,
                'correct': h.correct,
              })
          .toList();

      final modeLabel = _mode == QuizMode.letterRecognition
          ? 'Letter Recognition'
          : _mode == QuizMode.letterSound
              ? 'Letter Sounding'
              : _mode == QuizMode.simpleWord
                  ? 'Simple Word'
                  : 'Nonsense Word';

      final itemLabel = _mode == QuizMode.letterRecognition
          ? 'Letter'
          : _mode == QuizMode.letterSound
              ? 'Letter Sound'
              : 'Word';

      final pdfBytes = await reportService.generateFunReport(
        childName: studentName,
        modeName: modeLabel,
        itemLabel: itemLabel,
        scorePercent: pct,
        history: historyData,
      );

      await reportService.downloadReport(pdfBytes, studentName);
    } catch (e) {
      debugPrint('Error generating report: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to generate report: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isGeneratingReport = false);
    }
  }

  // ── Shared top bar ────────────────────────────────────────────────────────

  Widget _buildTopBar({
    required String title,
    required bool showFontControls,
    double? progressValue,
    Widget? trailing,
    VoidCallback? onBack,
  }) {
    return SafeArea(
      bottom: false,
      child: Container(
        color: Colors.white,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: onBack ?? widget.onBack,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.arrow_back_ios_new_rounded,
                          size: 20, color: _purple),
                    ),
                  ),
                  Expanded(
                    child: Text(title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1F2937))),
                  ),
                  if (trailing != null)
                    trailing
                  else if (showFontControls)
                    Row(
                      children: [
                        GestureDetector(
                          onTap: _decreaseFontSize,
                          child: const Icon(Icons.text_fields_rounded,
                              size: 18, color: Color(0xFF6B7280)),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: _increaseFontSize,
                          child: const Icon(Icons.text_fields_rounded,
                              size: 24, color: Color(0xFF6B7280)),
                        ),
                      ],
                    )
                  else
                    const SizedBox(width: 40),
                ],
              ),
            ),
            if (progressValue != null)
              LinearProgressIndicator(
                value: progressValue,
                minHeight: 4,
                backgroundColor: const Color(0xFFE5E7EB),
                valueColor: const AlwaysStoppedAnimation<Color>(_green),
              ),
            const Divider(height: 1, color: Color(0xFFE5E7EB)),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// SUB-WIDGETS
// ═══════════════════════════════════════════════════════════════════════════════

class _ModeCard extends StatelessWidget {
  final QuizMode mode;
  final VoidCallback onTap;

  const _ModeCard({required this.mode, required this.onTap});

  static const Map<QuizMode, Color> _bgColors = {
    QuizMode.letterRecognition: Color(0xFFEDE9FE),
    QuizMode.letterSound: Color(0xFFFEF3C7),
    QuizMode.simpleWord: Color(0xFFD1FAE5),
    QuizMode.nonsenseWord: Color(0xFFDBEAFE),
  };

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE5E7EB)),
          boxShadow: const [
            BoxShadow(
                color: Color(0x08000000), blurRadius: 8, offset: Offset(0, 2)),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: _bgColors[mode],
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                  child:
                      Text(mode.emoji, style: const TextStyle(fontSize: 24))),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(mode.label,
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1F2937))),
                  const SizedBox(height: 3),
                  Text(mode.description,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFF6B7280))),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded,
                size: 16, color: Color(0xFF8B5CF6)),
          ],
        ),
      ),
    );
  }
}

// ── Timer Ring ────────────────────────────────────────────────────────────────

class _TimerRing extends StatelessWidget {
  final double fraction;
  final int seconds;
  final Color color;

  const _TimerRing({
    required this.fraction,
    required this.seconds,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 80,
      height: 80,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 80,
            height: 80,
            child: CircularProgressIndicator(
              value: fraction,
              strokeWidth: 6,
              backgroundColor: const Color(0xFFE5E7EB),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          Text('$seconds',
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800, color: color)),
        ],
      ),
    );
  }
}

// ── Mic Button ────────────────────────────────────────────────────────────────

class _MicButton extends StatelessWidget {
  final bool listening;
  final VoidCallback onTap;
  final Animation<double> ringScale;
  final Animation<double> ringOpacity;
  final Animation<double> micPulse;
  final double soundLevel;
  final bool enabled;

  const _MicButton({
    required this.listening,
    required this.onTap,
    required this.ringScale,
    required this.ringOpacity,
    required this.micPulse,
    required this.soundLevel,
    required this.enabled,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: SizedBox(
        width: 140,
        height: 140,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (listening)
              AnimatedBuilder(
                animation: ringScale,
                builder: (_, __) => Transform.scale(
                  scale: 1.0 + (soundLevel.abs() / 100).clamp(0.0, 0.5),
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                        width: 4,
                      ),
                    ),
                  ),
                ),
              ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: !enabled
                      ? [const Color(0xFFD1D5DB), const Color(0xFF9CA3AF)]
                      : listening
                          ? [const Color(0xFFEF4444), const Color(0xFFDC2626)]
                          : [const Color(0xFF10B981), const Color(0xFF059669)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: listening
                        ? const Color(0xFFEF4444).withValues(alpha: 0.4)
                        : const Color(0xFF10B981).withValues(alpha: 0.35),
                    blurRadius: listening ? 40 : 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: listening
                  ? Center(
                      child: Icon(Icons.mic_rounded,
                          size: 48 + (soundLevel.abs() / 4).clamp(0, 12),
                          color: Colors.white),
                    )
                  : const Icon(Icons.mic_rounded,
                      size: 48, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Stat Box ──────────────────────────────────────────────────────────────────

class _StatBox extends StatelessWidget {
  final String value;
  final String label;
  final Color color;

  const _StatBox({
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: Column(
          children: [
            Text(value,
                style: TextStyle(
                    fontSize: 28, fontWeight: FontWeight.w800, color: color)),
            const SizedBox(height: 4),
            Text(label,
                style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF6B7280))),
          ],
        ),
      ),
    );
  }
}

// ── Feedback Dialog ───────────────────────────────────────────────────────────

class _FeedbackDialog extends StatelessWidget {
  final QuizQuestion question;
  final String spoken;
  final bool correct;
  final int score;
  final QuizMode mode;
  final bool isLast;
  final VoidCallback onNext;

  const _FeedbackDialog({
    required this.question,
    required this.spoken,
    required this.correct,
    required this.score,
    required this.mode,
    required this.isLast,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final normalizedSpoken = AnswerChecker.normalize(spoken);
    final expectedDisplay = mode == QuizMode.letterSound
        ? '${question.display} — ${question.hint}'
        : '"${question.answer}"';

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(correct ? '✅' : '❌', style: const TextStyle(fontSize: 48)),
            const SizedBox(height: 8),
            Text(
              correct ? 'Correct!' : 'Not quite!',
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: correct
                      ? const Color(0xFF10B981)
                      : const Color(0xFFEF4444)),
            ),
            const SizedBox(height: 10),
            Text(
              correct
                  ? 'Excellent work!'
                  : 'You said "$normalizedSpoken"\nExpected: $expectedDisplay',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 13, color: Color(0xFF6B7280), height: 1.5),
            ),
            const SizedBox(height: 10),
            Text('+$score point${score != 1 ? "s" : ""}',
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFF59E0B))),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: onNext,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7C3AED),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30)),
                ),
                child: Text(
                  isLast ? 'See Results 🏁' : 'Next →',
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
