import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../services/supabase_client.dart';

class AdminContentReviewTab extends StatefulWidget {
  const AdminContentReviewTab({super.key});

  @override
  State<AdminContentReviewTab> createState() =>
      _AdminContentReviewTabState();
}

class _AdminContentReviewTabState extends State<AdminContentReviewTab> {
  // For local demo/testing, point the admin review screen to the local
  // FastAPI server. You can still override this at build/run time with:
  // --dart-define=RAN_API_URL=https://your-api-url
  static const String _baseUrl = String.fromEnvironment(
    'RAN_API_URL',
    defaultValue: 'https://dyssist-app.onrender.com',
  );

  // Approve/reject/pending are admin-only on the server; send the admin's
  // access token so it can verify the role.
  static Map<String, String> _authHeaders() => {
        'Content-Type': 'application/json',
        'Authorization':
            'Bearer ${supabase.auth.currentSession?.accessToken ?? ''}',
      };

  // The current automatic generation pipeline supports Sound Smash only.
  // Used only as compatibility fallback for legacy draft rows/API versions
  // that did not return activity_id.
  static const String _soundSmashActivityId =
      '30f00798-a2f5-4f78-88dd-3b77d312bf6f';

  final AudioPlayer _audioPlayer = AudioPlayer();

  List<dynamic> _pending = [];
  bool _loading = true;
  String? _error;

  String? _playingWordId;
  PlayerState _playerState = PlayerState.stopped;

  @override
  void initState() {
    super.initState();

    _audioPlayer.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() {
        _playerState = state;
        if (state == PlayerState.completed ||
            state == PlayerState.stopped) {
          _playingWordId = null;
        }
      });
    });

    _load();
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/generation/pending'),
        headers: _authHeaders(),
      );

      if (res.statusCode != 200) {
        throw Exception('status ${res.statusCode}: ${res.body}');
      }

      final data = jsonDecode(res.body) as Map<String, dynamic>;

      if (!mounted) return;

      setState(() {
        _pending = data['pending'] as List<dynamic>? ?? [];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = 'Failed to load: $e';
        _loading = false;
      });
    }
  }

  Future<void> _playAudio(Map<String, dynamic> word) async {
    final wordId = word['id']?.toString();
    final audioUrl = (
      word['audio_normal_url'] ??
      word['audio_url'] ??
      ''
    ).toString();

    if (audioUrl.isEmpty) {
      _showSnackBar('No audio is available for this word.');
      return;
    }

    try {
      if (_playingWordId == wordId &&
          _playerState == PlayerState.playing) {
        await _audioPlayer.pause();
        return;
      }

      if (_playingWordId == wordId &&
          _playerState == PlayerState.paused) {
        await _audioPlayer.resume();
        return;
      }

      await _audioPlayer.stop();

      if (mounted) {
        setState(() {
          _playingWordId = wordId;
        });
      }

      await _audioPlayer.play(UrlSource(audioUrl));
    } catch (e) {
      if (mounted) {
        setState(() {
          _playingWordId = null;
        });
      }

      _showSnackBar('Could not play audio: $e');
    }
  }

  int _resolvedRung(Map<String, dynamic> word) {
    final raw = word['target_rung'];

    final parsed = int.tryParse(raw?.toString() ?? '');
    if (parsed != null) return parsed;

    // Legacy rows occasionally only exposed target_level_number.
    final legacy = int.tryParse(
      word['word_generation_log']?['target_rung']?.toString() ?? '',
    );
    return legacy ?? 0;
  }

  int _resolvedVisibleLevel(Map<String, dynamic> word) {
    final raw =
        word['target_visible_level'] ??
        word['target_level_number'];

    final parsed = int.tryParse(raw?.toString() ?? '');
    if (parsed != null && parsed > 0) return parsed;

    final rung = _resolvedRung(word);
    return rung <= 1 ? 1 : (rung == 2 ? 2 : 3);
  }

  Future<void> _approve(Map<String, dynamic> word) async {
    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/generation/approve'),
        headers: _authHeaders(),
        body: jsonEncode({
          'word_id': word['id'],
          // Compatibility with legacy draft rows / older backend versions.
          // Current generation is Sound-Smash-only.
          'activity_id':
              word['activity_id'] ?? _soundSmashActivityId,
          'level_number': _resolvedVisibleLevel(word),
        }),
      );

      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('Approval failed: ${res.body}');
      }

      _showSnackBar(
        '"${word['word_text'] ?? 'Word'}" approved.',
      );

      await _load();
    } catch (e) {
      _showSnackBar(e.toString());
    }
  }

  Future<void> _reject(Map<String, dynamic> word) async {
    final reasonController = TextEditingController();

    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            'Reject "${word['word_text'] ?? 'word'}"',
          ),
          content: TextField(
            controller: reasonController,
            autofocus: true,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Reason',
              hintText: 'Why is this word unsuitable?',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final value = reasonController.text.trim();

                Navigator.pop(
                  dialogContext,
                  value.isEmpty
                      ? 'rejected by admin'
                      : value,
                );
              },
              child: const Text('Reject'),
            ),
          ],
        );
      },
    );

    reasonController.dispose();

    if (reason == null) return;

    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/generation/reject'),
        headers: _authHeaders(),
        body: jsonEncode({
          'word_id': word['id'],
          'reason': reason,
        }),
      );

      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('Reject failed: ${res.body}');
      }

      _showSnackBar(
        '"${word['word_text'] ?? 'Word'}" rejected.',
      );

      await _load();
    } catch (e) {
      _showSnackBar(e.toString());
    }
  }

  void _showSnackBar(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _formatPhonemes(Map<String, dynamic> word) {
    final list = word['word_phonemes'] as List? ?? [];

    if (list.isEmpty) return '-';

    final sorted = List<dynamic>.from(list);

    sorted.sort((a, b) {
      final aPos = (a as Map?)?['position'] as int? ?? 0;
      final bPos = (b as Map?)?['position'] as int? ?? 0;
      return aPos.compareTo(bPos);
    });

    return sorted.map((raw) {
      final p = raw as Map<String, dynamic>;
      final grapheme = (
        p['grapheme_text'] ??
        p['grapheme'] ??
        '?'
      ).toString();

      final ipa = (
        p['phonemes']?['ipa_symbol'] ??
        p['ipa_symbol'] ??
        '?'
      ).toString();

      return '$grapheme → /$ipa/';
    }).join('   ');
  }

  String _activityLabel(Map<String, dynamic> word) {
    final name = word['activity_name']?.toString();
    final code = word['activity_code']?.toString();
    final id = word['activity_id']?.toString();

    if (name != null && name.isNotEmpty) {
      if (code != null && code.isNotEmpty) {
        return '$name ($code)';
      }
      return name;
    }

    if (code != null && code.isNotEmpty) return code;
    if (id != null && id.isNotEmpty) return id;

    return '-';
  }

  /// Extra review details for non-Sound-Smash content (category, rhyme
  /// family, cloze options, emoji). Comes from word_generation_log.payload.
  List<Widget> _payloadRows(Map<String, dynamic> word) {
    final p = word['payload'];
    if (p is! Map) return const [];
    final rows = <Widget>[];
    final type = word['content_type']?.toString();
    if (type != null && type != 'word') {
      rows.add(_detailRow('Content type', type));
    }
    final key = p['content_key']?.toString();
    if (key != null && key.isNotEmpty) {
      rows.add(_detailRow('Group / family', key));
    }
    final emoji = p['emoji']?.toString();
    if (emoji != null && emoji.isNotEmpty) {
      rows.add(_detailRow('Picture (emoji)', emoji));
    }
    final options = p['options'];
    if (options is List && options.isNotEmpty) {
      final correct = p['correct']?.toString();
      rows.add(_detailRow(
        'Answer options',
        options.map((o) => o.toString() == correct ? '$o ✓' : o.toString()).join('   '),
      ));
    }
    return rows;
  }

  Widget _detailRow(
    String label,
    String value, {
    bool monospace = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 125,
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Color(0xFF6B7280),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: const Color(0xFF374151),
                fontFamily: monospace ? 'monospace' : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWordCard(Map<String, dynamic> word) {
    final wordId = word['id']?.toString();
    final isThisWordPlaying =
        _playingWordId == wordId &&
        _playerState == PlayerState.playing;

    final audioUrl = (
      word['audio_normal_url'] ??
      word['audio_url'] ??
      ''
    ).toString();

    final generationSpec = (
      word['generation_spec'] ??
      word['word_generation_log']?['generation_spec'] ??
      '-'
    ).toString();

    final rungInt = _resolvedRung(word);
    final targetRung = 'R$rungInt';
    final visibleLevel = _resolvedVisibleLevel(word).toString();


    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(
          color: Color(0xFFE5E7EB),
        ),
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.fromLTRB(
          16,
          10,
          16,
          10,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(
          16,
          0,
          16,
          18,
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                word['word_text']?.toString() ?? '',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1F2937),
                ),
              ),
            ),
            if (audioUrl.isNotEmpty)
              IconButton.filledTonal(
                tooltip:
                    isThisWordPlaying
                        ? 'Pause audio'
                        : 'Play pronunciation',
                onPressed: () => _playAudio(word),
                icon: Icon(
                  isThisWordPlaying
                      ? Icons.pause_rounded
                      : Icons.volume_up_rounded,
                ),
              ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            'IPA: ${word['ipa_transcription'] ?? '-'}'
            '  •  '
            'Syllables: ${word['syllable_count'] ?? '-'}'
            '  •  '
            'Rung: $targetRung',
            style: const TextStyle(
              color: Color(0xFF6B7280),
            ),
          ),
        ),
        children: [
          const Divider(),
          const SizedBox(height: 10),

          _detailRow(
            'Word',
            word['word_text']?.toString() ?? '-',
          ),
          _detailRow(
            'IPA',
            word['ipa_transcription']?.toString() ?? '-',
          ),
          _detailRow(
            'Syllables',
            word['syllable_count']?.toString() ?? '-',
          ),
          _detailRow(
            'Target rung',
            targetRung,
          ),
          _detailRow(
            'Visible level',
            visibleLevel,
          ),
          _detailRow(
            'Activity',
            _activityLabel(word),
          ),
          if ((word['word_phonemes'] as List? ?? const []).isNotEmpty)
            _detailRow(
              'Phonemes',
              _formatPhonemes(word),
            ),
          ..._payloadRows(word),
          _detailRow(
            'Generation rule',
            generationSpec,
          ),
          _detailRow(
            'Status',
            word['status']?.toString() ?? 'draft',
          ),

          if (audioUrl.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _playAudio(word),
                icon: Icon(
                  isThisWordPlaying
                      ? Icons.pause_circle_outline_rounded
                      : Icons.play_circle_outline_rounded,
                ),
                label: Text(
                  isThisWordPlaying
                      ? 'Pause pronunciation'
                      : 'Listen to pronunciation',
                ),
              ),
            ),
          ],

          const SizedBox(height: 14),

          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _approve(word),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Approve'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _reject(word),
                  icon: const Icon(Icons.close_rounded),
                  label: const Text('Reject'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 42,
                color: Colors.redAccent,
              ),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_pending.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 180),
            Icon(
              Icons.task_alt_rounded,
              size: 52,
              color: Color(0xFF9CA3AF),
            ),
            SizedBox(height: 14),
            Center(
              child: Text(
                'No content waiting for review.',
                style: TextStyle(
                  color: Color(0xFF6B7280),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _pending.length,
        itemBuilder: (context, i) {
          final word =
              _pending[i] as Map<String, dynamic>;

          return _buildWordCard(word);
        },
      ),
    );
  }
}
