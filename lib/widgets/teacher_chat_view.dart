import 'package:flutter/material.dart';
import 'dart:async';

import '../theme/themed_colors.dart';
class ChatMessage {
  final String id;
  final String sender;
  final String? message;
  final Map<String, dynamic>? voiceNote;
  final String? image;
  final String timestamp;

  const ChatMessage({
    required this.id,
    required this.sender,
    this.message,
    this.voiceNote,
    this.image,
    required this.timestamp,
  });
}

class TeacherChatView extends StatefulWidget {
  final VoidCallback onBack;
  final bool hideBackButton;
  final String parentName;
  final String parentAvatar;
  final String studentName;

  const TeacherChatView({
    super.key,
    required this.onBack,
    this.hideBackButton = false,
    this.parentName = 'Sarah Williams',
    this.parentAvatar = '👩',
    this.studentName = "Alex's Mom",
  });

  @override
  State<TeacherChatView> createState() => _TeacherChatViewState();
}

class _TeacherChatViewState extends State<TeacherChatView> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _showAttachmentMenu = false;
  bool _isRecording = false;
  int _recordingDuration = 0;
  String? _playingVoiceNote;
  Map<String, double> _voiceNoteProgress = {};
  Timer? _recordingTimer;

  List<ChatMessage> _messages = [
    const ChatMessage(
      id: '1',
      sender: 'parent',
      message:
      "Hi Ms. Johnson! I wanted to discuss Alex's reading progress. He's been really struggling with some of the phonics exercises.",
      timestamp: '10:30 AM',
    ),
    const ChatMessage(
      id: '2',
      sender: 'teacher',
      message:
      "Hello Sarah! Thank you for reaching out. I've noticed Alex is making good progress overall, but I understand your concerns. Would you like to schedule a call?",
      timestamp: '10:45 AM',
    ),
    const ChatMessage(
      id: '3',
      sender: 'parent',
      voiceNote: {'duration': 45, 'url': '#'},
      timestamp: '11:15 AM',
    ),
    const ChatMessage(
      id: '4',
      sender: 'teacher',
      message:
      "That sounds perfect! I'll send you some additional resources that Alex can practice with at home. These exercises are specifically designed for his level.",
      timestamp: '11:30 AM',
    ),
    const ChatMessage(
      id: '5',
      sender: 'parent',
      message:
      "Thank you so much! That would be really helpful. Alex responds well to interactive activities.",
      timestamp: '11:45 AM',
    ),
  ];

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    _recordingTimer?.cancel();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _handleSendMessage() {
    if (_inputController.text.trim().isEmpty) return;
    final now = TimeOfDay.now();
    final hour = now.hourOfPeriod == 0 ? 12 : now.hourOfPeriod;
    final period = now.period == DayPeriod.am ? 'AM' : 'PM';
    final timestamp =
        '$hour:${now.minute.toString().padLeft(2, '0')} $period';

    setState(() {
      _messages = [
        ..._messages,
        ChatMessage(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          sender: 'teacher',
          message: _inputController.text,
          timestamp: timestamp,
        ),
      ];
      _inputController.clear();
    });
    _scrollToBottom();
  }

  void _handleToggleRecording() {
    if (!_isRecording) {
      setState(() {
        _isRecording = true;
        _recordingDuration = 0;
      });
      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() => _recordingDuration++);
      });
    } else {
      _recordingTimer?.cancel();
      final now = TimeOfDay.now();
      final hour = now.hourOfPeriod == 0 ? 12 : now.hourOfPeriod;
      final period = now.period == DayPeriod.am ? 'AM' : 'PM';
      final timestamp =
          '$hour:${now.minute.toString().padLeft(2, '0')} $period';

      setState(() {
        _messages = [
          ..._messages,
          ChatMessage(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            sender: 'teacher',
            voiceNote: {'duration': _recordingDuration, 'url': '#'},
            timestamp: timestamp,
          ),
        ];
        _isRecording = false;
        _recordingDuration = 0;
      });
      _scrollToBottom();
    }
  }

  String _formatRecordingTime(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  void _handlePlayVoiceNote(String id, int duration) {
    if (_playingVoiceNote == id) {
      setState(() => _playingVoiceNote = null);
      return;
    }

    setState(() {
      _playingVoiceNote = id;
      _voiceNoteProgress = {..._voiceNoteProgress, id: 0.0};
    });

    Timer.periodic(const Duration(milliseconds: 100), (timer) {
      setState(() {
        final current = _voiceNoteProgress[id] ?? 0.0;
        if (current >= duration) {
          timer.cancel();
          _playingVoiceNote = null;
          _voiceNoteProgress = {..._voiceNoteProgress, id: 0.0};
        } else {
          _voiceNoteProgress = {..._voiceNoteProgress, id: current + 0.1};
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFFAFAFA)),
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Container(
              color: ThemedColors.bg(Colors.white),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  if (!widget.hideBackButton)
                    GestureDetector(
                      onTap: widget.onBack,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Icon(Icons.arrow_back,
                            size: 20, color: ThemedColors.fg(const Color(0xFF333333))),
                      ),
                    ),
                  if (!widget.hideBackButton) const SizedBox(width: 4),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: ThemedColors.bg(const Color(0xFFE0E7FF)),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        widget.parentAvatar,
                        style: const TextStyle(fontSize: 20),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.parentName,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: ThemedColors.fg(const Color(0xFF333333)),
                          ),
                        ),
                        Text(
                          widget.studentName,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: ThemedColors.fg(const Color(0xFF6B7280)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Messages
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final msg = _messages[index];
                  final isTeacher = msg.sender == 'teacher';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      mainAxisAlignment: isTeacher
                          ? MainAxisAlignment.end
                          : MainAxisAlignment.start,
                      children: [
                        Container(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.75,
                          ),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: isTeacher
                                ? ThemedColors.bg(const Color(0xFF6366F1))
                                : ThemedColors.bg(Colors.white),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: ThemedColors.bg(Colors.black).withOpacity(0.06),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (msg.message != null)
                                Text(
                                  msg.message!,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                    color: isTeacher
                                        ? ThemedColors.fg(Colors.white)
                                        : ThemedColors.fg(const Color(0xFF333333)),
                                    height: 1.5,
                                  ),
                                ),
                              if (msg.voiceNote != null)
                                _buildVoiceNote(msg, isTeacher),
                              const SizedBox(height: 4),
                              Align(
                                alignment: isTeacher
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: Text(
                                  msg.timestamp,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: isTeacher
                                        ? ThemedColors.fg(Colors.white).withOpacity(0.7)
                                        : ThemedColors.fg(const Color(0xFF333333))
                                        .withOpacity(0.5),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            // Recording Indicator
            if (_isRecording)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: ThemedColors.bg(const Color(0xFFFEF2F2)),
                  border: Border(top: BorderSide(color: ThemedColors.line(const Color(0xFFFECACA)))),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: ThemedColors.bg(const Color(0xFFEF4444)),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Recording: ${_formatRecordingTime(_recordingDuration)}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: ThemedColors.fg(const Color(0xFFDC2626)),
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: _handleToggleRecording,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(const Color(0xFFDC2626)),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Stop & Send',
                          style: TextStyle(
                            color: ThemedColors.fg(Colors.white),
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // Attachment Menu
            if (_showAttachmentMenu)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: ThemedColors.bg(Colors.white),
                  border: Border(top: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _showAttachmentMenu = false),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: ThemedColors.bg(const Color(0xFFE0E7FF)),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.image_outlined,
                                  size: 20, color: ThemedColors.fg(const Color(0xFF4338CA))),
                              const SizedBox(width: 8),
                              Text(
                                'Photo',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: ThemedColors.fg(const Color(0xFF4338CA)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _showAttachmentMenu = false),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: ThemedColors.bg(const Color(0xFFE0E7FF)),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.camera_alt_outlined,
                                  size: 20, color: ThemedColors.fg(const Color(0xFF4338CA))),
                              const SizedBox(width: 8),
                              Text(
                                'Camera',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: ThemedColors.fg(const Color(0xFF4338CA)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    GestureDetector(
                      onTap: () =>
                          setState(() => _showAttachmentMenu = false),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(const Color(0xFFFEE2E2)),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(Icons.close,
                            size: 20, color: ThemedColors.fg(const Color(0xFFDC2626))),
                      ),
                    ),
                  ],
                ),
              ),

            // Input Bar
            if (!_isRecording)
              Container(
                color: ThemedColors.bg(Colors.white),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => setState(
                              () => _showAttachmentMenu = !_showAttachmentMenu),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        child: Icon(Icons.attach_file,
                            size: 20, color: ThemedColors.fg(const Color(0xFF6B7280))),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: TextField(
                          controller: _inputController,
                          onSubmitted: (_) => _handleSendMessage(),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: ThemedColors.fg(const Color(0xFF333333)),
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Type a message...',
                            border: InputBorder.none,
                            contentPadding:
                            EdgeInsets.symmetric(vertical: 10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    GestureDetector(
                      onTap: _handleToggleRecording,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        child: Icon(Icons.mic_outlined,
                            size: 20, color: ThemedColors.fg(const Color(0xFF6B7280))),
                      ),
                    ),
                    const SizedBox(width: 4),
                    GestureDetector(
                      onTap: _handleSendMessage,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(const Color(0xFF6366F1)),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.send,
                            size: 18, color: ThemedColors.fg(Colors.white)),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildVoiceNote(ChatMessage msg, bool isTeacher) {
    final duration = (msg.voiceNote!['duration'] as num).toInt();
    final progress = _voiceNoteProgress[msg.id] ?? 0.0;
    final isPlaying = _playingVoiceNote == msg.id;

    return SizedBox(
      width: 200,
      child: Row(
        children: [
          GestureDetector(
            onTap: () => _handlePlayVoiceNote(msg.id, duration),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: isTeacher
                    ? ThemedColors.bg(const Color(0xFF818CF8))
                    : ThemedColors.bg(const Color(0xFFE0E7FF)),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isPlaying ? Icons.pause : Icons.play_arrow,
                size: 16,
                color: isTeacher ? ThemedColors.fg(Colors.white) : ThemedColors.fg(const Color(0xFF4338CA)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: duration > 0 ? progress / duration : 0,
                    backgroundColor: isTeacher
                        ? ThemedColors.bg(const Color(0xFF818CF8))
                        : ThemedColors.bg(const Color(0xFFE0E7FF)),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isTeacher ? ThemedColors.bg(Colors.white) : ThemedColors.bg(const Color(0xFF6366F1)),
                    ),
                    minHeight: 4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${progress.floor()}s / ${duration}s',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: isTeacher
                        ? ThemedColors.fg(Colors.white).withOpacity(0.8)
                        : ThemedColors.fg(const Color(0xFF333333)).withOpacity(0.6),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}