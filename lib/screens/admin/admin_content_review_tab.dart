import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class AdminContentReviewTab extends StatefulWidget {
  const AdminContentReviewTab({super.key});

  @override
  State<AdminContentReviewTab> createState() => _AdminContentReviewTabState();
}

class _AdminContentReviewTabState extends State<AdminContentReviewTab> {
  static const String _baseUrl = String.fromEnvironment(
    'RAN_API_URL',
    defaultValue: 'https://dyssist-app.onrender.com',
  );

  List<dynamic> _pending = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await http.get(Uri.parse('$_baseUrl/generation/pending'));
      if (res.statusCode != 200) throw Exception('status ${res.statusCode}');
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      setState(() {
        _pending = data['pending'] as List<dynamic>;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = 'Failed to load: $e';
        _loading = false;
      });
    }
  }

  Future<void> _approve(Map<String, dynamic> word, String activityId) async {
    if (activityId.isEmpty) return;
    final res = await http.post(
      Uri.parse('$_baseUrl/generation/approve'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'word_id': word['id'],
        'activity_id': activityId,
        'level_number': word['target_level_number'],
      }),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Approval failed: ${res.body}');
    }

    await _load();
  }

  Future<void> _reject(Map<String, dynamic> word) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/generation/reject'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'word_id': word['id'],
        'reason': 'rejected by admin',
      }),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Reject failed: ${res.body}');
    }

    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text(_error!));
    if (_pending.isEmpty) {
      return const Center(child: Text('No content waiting for review.'));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _pending.length,
      itemBuilder: (context, i) {
        final w = _pending[i] as Map<String, dynamic>;
        final phonemes = (w['word_phonemes'] as List? ?? [])
            .map((p) => (p['phonemes']?['ipa_symbol'] ?? '?').toString())
            .join(' - ');
        final activityIdController = TextEditingController();
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(w['word_text'] ?? '',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Text('IPA: ${w['ipa_transcription'] ?? '-'}  ·  syllables: ${w['syllable_count'] ?? '-'}'),
                Text('Target rung: ${w['target_level_number']}'),
                Text('Phonemes: $phonemes'),
                const SizedBox(height: 8),
                TextField(
                  controller: activityIdController,
                  decoration: const InputDecoration(labelText: 'Activity ID to link into'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    ElevatedButton(
                      onPressed: () => _approve(w, activityIdController.text.trim()),
                      child: const Text('Approve'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () => _reject(w),
                      child: const Text('Reject'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}