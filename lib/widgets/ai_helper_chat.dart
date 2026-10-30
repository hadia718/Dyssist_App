import 'package:flutter/material.dart';

import '../theme/themed_colors.dart';
class AIHelperChat extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;

  const AIHelperChat({
    super.key,
    required this.isOpen,
    required this.onClose,
  });

  @override
  State<AIHelperChat> createState() => _AIHelperChatState();
}

class _AIHelperChatState extends State<AIHelperChat>
    with SingleTickerProviderStateMixin {
  final List<Map<String, String>> _messages = [
    {
      'id': '1',
      'text': "Hi! I'm your friendly AI Buddy! 🤖✨ I'm here to help you with anything you need. Ask me questions, and I'll do my best to assist!",
      'sender': 'ai',
      'time': 'Just now',
    },
  ];

  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<Map<String, String>> _quickSuggestions = [
    {'text': 'Help me with reading 📚'},
    {'text': "I'm stuck on a word 🤔"},
    {'text': 'Read this to me 🔊'},
    {'text': 'How do I spell...? ✏️'},
  ];

  late AnimationController _animController;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animController, curve: Curves.easeOut));

    if (widget.isOpen) _animController.forward();
  }

  @override
  void didUpdateWidget(AIHelperChat old) {
    super.didUpdateWidget(old);
    if (widget.isOpen && !old.isOpen) _animController.forward();
    if (!widget.isOpen && old.isOpen) _animController.reverse();
  }

  @override
  void dispose() {
    _animController.dispose();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _messages.add({
        'id': DateTime.now().millisecondsSinceEpoch.toString(),
        'text': text,
        'sender': 'user',
        'time': 'Just now',
      });
    });
    _inputController.clear();
    _scrollToBottom();

    // Simulate AI response
    Future.delayed(const Duration(milliseconds: 1000), () {
      if (!mounted) return;
      setState(() {
        _messages.add({
          'id': DateTime.now().millisecondsSinceEpoch.toString(),
          'text': "That's a great question! Let me help you with that. I can read words aloud, explain tricky concepts, or guide you through activities step by step. What would you like to try first? 🌟",
          'sender': 'ai',
          'time': 'Just now',
        });
      });
      _scrollToBottom();
    });
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isOpen) return const SizedBox.shrink();

    return Stack(
      children: [
        // Scrim
        GestureDetector(
          onTap: widget.onClose,
          child: Container(
            color: ThemedColors.bg(Colors.black).withOpacity(0.3),
          ),
        ),

        // Bottom sheet panel
        SlideTransition(
          position: _slideAnim,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              height: MediaQuery.of(context).size.height * 0.85,
              decoration: BoxDecoration(
                color: ThemedColors.bg(Colors.white),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [
                  BoxShadow(
                    color: ThemedColors.bg(const Color(0x1F000000)),
                    blurRadius: 24,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // Handle bar
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 4),
                    child: Container(
                      width: 48,
                      height: 6,
                      decoration: BoxDecoration(
                        color: ThemedColors.bg(const Color(0xFFE5E7EB)),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),

                  // Header
                  _buildHeader(),

                  // Messages
                  Expanded(child: _buildMessages()),

                  // Quick suggestions
                  _buildQuickSuggestions(),

                  // Input bar
                  _buildInputBar(),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6))],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: ThemedColors.bg(Colors.white).withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Text('🤖', style: TextStyle(fontSize: 20)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('AI Buddy',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: ThemedColors.fg(Colors.white))),
                Text('Always here to help!',
                    style: TextStyle(fontSize: 12, color: ThemedColors.fg(Colors.white70))),
              ],
            ),
          ),
          GestureDetector(
            onTap: widget.onClose,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: ThemedColors.bg(Colors.white).withOpacity(0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.close, color: ThemedColors.fg(Colors.white), size: 20),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessages() {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(16),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final msg = _messages[index];
        final isAI = msg['sender'] == 'ai';
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            mainAxisAlignment:
            isAI ? MainAxisAlignment.start : MainAxisAlignment.end,
            children: [
              Container(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.75,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: isAI ? ThemedColors.bg(const Color(0xFFF3F4F6)) : ThemedColors.bg(const Color(0xFF6366F1)),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      msg['text'] ?? '',
                      style: TextStyle(
                        fontSize: 14,
                        color: isAI ? ThemedColors.fg(const Color(0xFF333333)) : ThemedColors.fg(Colors.white),
                        height: 1.6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      msg['time'] ?? '',
                      style: TextStyle(
                        fontSize: 10,
                        color: isAI
                            ? ThemedColors.fg(const Color(0xFF9CA3AF))
                            : ThemedColors.fg(Colors.white).withOpacity(0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildQuickSuggestions() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: _quickSuggestions.map((s) {
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () => _inputController.text = s['text']!,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    s['text']!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: ThemedColors.fg(const Color(0xFF333333)),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildInputBar() {
    return Container(
      padding: EdgeInsets.fromLTRB(
          16, 12, 16, 12 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _inputController,
              onSubmitted: (_) => _sendMessage(),
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Type your question...',
                hintStyle: TextStyle(color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB))),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: ThemedColors.line(const Color(0xFF8B5CF6)), width: 2),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB))),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _sendMessage,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6))],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Icon(Icons.send, color: ThemedColors.fg(Colors.white), size: 20),
            ),
          ),
        ],
      ),
    );
  }
}