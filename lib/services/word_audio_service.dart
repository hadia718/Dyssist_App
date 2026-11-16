// lib/services/word_audio_service.dart
//
// Plays the shared word/phoneme audio that lives in Supabase Storage.
//
// Clips are DOWNLOADED to a temp file and played from disk rather than
// streamed from their URL. That isn't an optimisation, it's a correctness
// fix: on Windows the player hands http sources to Media Foundation, which
// streams the .mp3 word recordings fine but silently plays nothing for the
// .wav phoneme clips — no error, no sound. Playing from a local file makes
// every format behave the same on every platform, and has the side benefit
// that a tapped letter replays instantly instead of waiting on the network.
//
// Every method is a no-op when the URL is missing, so a game can call these
// unconditionally: a word with no recording yet is simply silent rather than
// throwing or showing an error to a child.

import '../providers/accessibility_provider.dart';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'activity_service.dart';
import 'supabase_client.dart';

class WordAudioService {
  WordAudioService._();

  /// The Storage bucket to assume for rows that store a bucket-relative path
  /// rather than a full URL. Rows holding a complete https:// URL — which is
  /// what the seeded data actually uses — never touch this.
  static const String bucket = 'audio';

  static final AudioPlayer _player = AudioPlayer();

  /// Set false to mute every game at once.
  static bool enabled = true;

  /// Child-selected effects/word-audio volume (0.0..1.0).
  static double volume = 0.75;

  /// Sets [player] to the child's chosen speed (Audio Settings), times
  /// [factor] for games that already slow a clip down on purpose.
  static Future<void> applySpeed(AudioPlayer player, [double factor = 1.0]) async {
    try {
      await player.setPlaybackRate(
          (AccessibilityProvider.instance.active.playbackRate * factor).clamp(0.5, 2.0).toDouble());
    } catch (_) {
      // Not every platform supports changing the rate.
    }
  }

  static Future<void> setVolume(double value) async {
    volume = value.clamp(0.0, 1.0).toDouble();
    try {
      await _player.setVolume(volume);
    } catch (_) {}
  }

  /// Resolved URL -> downloaded file on disk.
  static final Map<String, String> _cache = {};

  /// In-flight downloads, so tapping the same letter twice quickly doesn't
  /// start two downloads of the same clip.
  static final Map<String, Future<String?>> _downloading = {};

  /// Turns whatever is stored in the column into something playable.
  ///
  /// The column may hold a full URL, or a path into Storage. If it's a path
  /// that already names its bucket ("audio/words/hak.mp3") that bucket is
  /// used; otherwise [bucket] is assumed.
  static String? resolve(String? stored) {
    if (stored == null || stored.isEmpty) return null;
    if (stored.startsWith('http://') || stored.startsWith('https://')) {
      return stored;
    }
    var path = stored.startsWith('/') ? stored.substring(1) : stored;

    var useBucket = bucket;
    final firstSlash = path.indexOf('/');
    if (firstSlash > 0) {
      final head = path.substring(0, firstSlash);
      if (head != 'words' && head != 'phonemes' && head != 'sentences') {
        useBucket = head;
        path = path.substring(firstSlash + 1);
      }
    }

    try {
      return supabase.storage.from(useBucket).getPublicUrl(path);
    } catch (e) {
      debugPrint('[WordAudio] could not resolve "$stored": $e');
      return null;
    }
  }

  /// Downloads [url] once and returns the local path, or null if it can't be
  /// fetched. Repeat calls return the cached file.
  static Future<String?> _localFile(String url) async {
    final cached = _cache[url];
    if (cached != null && File(cached).existsSync()) return cached;

    final existing = _downloading[url];
    if (existing != null) return existing;

    final job = _download(url);
    _downloading[url] = job;
    try {
      return await job;
    } finally {
      _downloading.remove(url);
    }
  }

  static Future<String?> _download(String url) async {
    try {
      final dir = Directory('${(await getTemporaryDirectory()).path}'
          '${Platform.pathSeparator}dyssist_audio');
      if (!dir.existsSync()) dir.createSync(recursive: true);

      // Build the cache name from the whole URL path, not just the last
      // segment: words/hak.mp3 and phonemes/hak.mp3 must not collide.
      final uri = Uri.parse(url);
      final name = uri.path
          .replaceAll(RegExp(r'^.*/public/'), '')
          .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final file = File('${dir.path}${Platform.pathSeparator}'
          '${name.isEmpty ? 'clip_${url.hashCode}' : name}');

      if (file.existsSync() && file.lengthSync() > 0) {
        _cache[url] = file.path;
        return file.path;
      }

      final res = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) {
        debugPrint('[WordAudio] download failed ${res.statusCode} for $url');
        return null;
      }
      await file.writeAsBytes(res.bodyBytes, flush: true);
      _cache[url] = file.path;
      return file.path;
    } catch (e) {
      debugPrint('[WordAudio] download error for $url -> $e');
      return null;
    }
  }

  /// Plays one clip, replacing anything already playing. Returns false when
  /// there was nothing to play.
  ///
  /// Failures never interrupt the game, but they are always logged — a
  /// silently swallowed error here is indistinguishable from "no audio
  /// recorded yet", which makes the whole feature impossible to debug.
  static Future<bool> play(String? stored) async {
    if (!enabled) return false;
    if (stored == null || stored.isEmpty) {
      debugPrint('[WordAudio] nothing to play (column was null/empty)');
      return false;
    }
    final url = resolve(stored);
    if (url == null) return false;

    try {
      await _player.stop();
      await _player.setVolume(volume);
      await applySpeed(_player);
      if (kIsWeb) {
        // No filesystem on web; the browser handles both formats fine.
        await _player.play(UrlSource(url));
      } else {
        final path = await _localFile(url);
        if (path == null) return false;
        await _player.play(DeviceFileSource(path));
      }
      // Some platforms reset the rate when a new clip loads.
      await applySpeed(_player);
      return true;
    } catch (e) {
      debugPrint('[WordAudio] PLAYBACK FAILED for $url -> $e');
      return false;
    }
  }

  /// Plays a clip and waits for it to actually finish, so a sequence of
  /// sounds doesn't talk over itself. Falls back to a fixed wait if the
  /// completion event never arrives.
  static Future<bool> playAndWait(String? stored) async {
    final started = await play(stored);
    if (!started) return false;
    try {
      await _player.onPlayerComplete.first
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Completion never fired — carry on rather than hanging the sequence.
    }
    return true;
  }

  /// Plays a single sound from a word's breakdown.
  static Future<bool> playSound(WordSound sound) => play(sound.bestUrl);

  /// Fetches a round's clips ahead of time so the first tap is instant.
  /// Fire-and-forget; failures are ignored.
  static Future<void> prefetch(List<BankWord> words) async {
    if (kIsWeb) return;
    final urls = <String>{};
    for (final w in words) {
      final wordUrl = resolve(w.audioUrl);
      if (wordUrl != null) urls.add(wordUrl);
      for (final s in w.sounds) {
        final u = resolve(s.bestUrl);
        if (u != null) urls.add(u);
      }
    }
    for (final u in urls) {
      await _localFile(u);
    }
    debugPrint('[WordAudio] prefetched ${_cache.length} clips');
  }

  /// Sounds a word out: each sound in order, then (optionally) the whole
  /// word blended. [gap] is the pause between sounds — long enough for a
  /// child to hear them as separate, short enough to still blend.
  ///
  /// Pass a [shouldContinue] check so the sequence stops if the child moves
  /// on mid-way; without it the sounds would keep playing over the next word.
  static Future<void> soundOut(
      BankWord word, {
        Duration gap = const Duration(milliseconds: 260),
        bool Function()? shouldContinue,
        void Function(int index)? onSound,
      }) async {
    if (!enabled) return;
    for (int i = 0; i < word.sounds.length; i++) {
      if (shouldContinue != null && !shouldContinue()) return;
      onSound?.call(i);
      final played = await playAndWait(word.sounds[i].bestUrl);
      if (played) await Future.delayed(gap);
    }
    if (shouldContinue != null && !shouldContinue()) return;
    onSound?.call(-1);
    if (word.hasWordAudio) {
      await Future.delayed(const Duration(milliseconds: 200));
      await play(word.audioUrl);
    }
  }

  static Future<void> stop() async {
    try {
      await _player.stop();
    } catch (_) {
      // Nothing was playing.
    }
  }
}
