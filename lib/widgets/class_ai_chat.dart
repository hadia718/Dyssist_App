// lib/widgets/class_ai_chat.dart
//
// The teacher's "AI Explanation": an overview of the class written from every
// child's saved practice results, followed by a conversation. Earlier turns
// are sent with each question, so "and what about her?" is understood.

import 'package:flutter/material.dart';

import '../services/recommendation_api_service.dart';

import '../theme/themed_colors.dart';
class ClassAiChat extends StatefulWidget {
  final Color color;
  final Set<String>? childIds;

  const ClassAiChat({super.key, this.color = const Color(0xFF6366F1), this.childIds});

  @override
  State<ClassAiChat> createState() => _ClassAiChatState();
}

class _Turn {
  final String? question; // null for the opening overview
  String? answer;
  String? error;
  bool pending = true;

  _Turn(this.question);
}

class _ClassAiChatState extends State<ClassAiChat> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_Turn> _turns = [];

  bool get _busy => _turns.isNotEmpty && _turns.last.pending;

  @override
  void initState() {
    super.initState();
    _send(null);
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send(String? question) async {
    final history = <Map<String, String>>[
      for (final t in _turns)
        if (t.answer != null)
          {
            'question': t.question ?? 'Give me an overview of the class.',
            'answer': t.answer!,
          },
    ];
    final turn = _Turn(question);
    setState(() => _turns.add(turn));
    _scrollToEnd();
    try {
      final answer =
          await ClassExplainService.ask(
              question: question, history: history, childIds: widget.childIds);
      if (!mounted) return;
      setState(() {
        turn.answer = answer;
        turn.pending = false;
      });
    } on RecommendationApiException catch (e) {
      if (!mounted) return;
      setState(() {
        turn.error = e.friendlyMessage;
        turn.pending = false;
      });
    }
    _scrollToEnd();
  }

  void _ask() {
    final q = _input.text.trim();
    if (q.isEmpty || _busy) return;
    _input.clear();
    _send(q);
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: ListView(
            controller: _scroll,
            shrinkWrap: true,
            children: [
              for (final t in _turns) ...[
                if (t.question != null) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 480),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: widget.color,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(t.question!,
                          style: TextStyle(
                              fontSize: 14, color: ThemedColors.fg(Colors.white))),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 620),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: t.question == null
                          ? ThemedColors.bg(const Color(0xFFF9FAFB))
                          : ThemedColors.bg(const Color(0xFFF3F4F6)),
                      borderRadius: BorderRadius.circular(16),
                      border: t.question == null
                          ? Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)
                          : null,
                    ),
                    child: t.pending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            t.error ?? t.answer ?? '',
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.5,
                              color: t.error != null
                                  ? ThemedColors.fg(const Color(0xFF92400E))
                                  : ThemedColors.fg(const Color(0xFF374151)),
                            ),
                          ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _ask(),
                decoration: InputDecoration(
                  hintText: 'Ask about your class…',
                  hintStyle:
                      TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB))),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB))),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: _busy ? null : _ask,
              style: IconButton.styleFrom(
                backgroundColor: widget.color,
                foregroundColor: ThemedColors.fg(Colors.white),
                disabledBackgroundColor: ThemedColors.bg(const Color(0xFFD1D5DB)),
              ),
              icon: const Icon(Icons.arrow_upward, size: 18),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          "Every number here comes from the children's saved practice history.",
          style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
        ),
      ],
    );
  }
}
