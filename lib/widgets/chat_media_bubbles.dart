import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/chat_audio_controller.dart';
import '../services/messaging_service.dart';

void _snack(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

String _fmtDuration(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

String _fmtSize(int? bytes) {
  if (bytes == null) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

// ─────────────────────────────────────────────────────────────
// Image
// ─────────────────────────────────────────────────────────────

/// Shows a chat image from the local file (while sending) or the signed link.
class ChatImage extends StatefulWidget {
  final LinkMessage message;
  final BoxFit fit;

  const ChatImage({super.key, required this.message, this.fit = BoxFit.cover});

  @override
  State<ChatImage> createState() => _ChatImageState();
}

class _ChatImageState extends State<ChatImage> {
  Future<String>? _url;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void didUpdateWidget(covariant ChatImage old) {
    super.didUpdateWidget(old);
    if (old.message.id != widget.message.id ||
        old.message.mediaPath != widget.message.mediaPath) {
      _prepare();
    }
  }

  bool get _hasLocal => widget.message.localBytes != null;

  void _prepare() {
    final path = widget.message.mediaPath;
    _url = (!_hasLocal && path != null) ? MessagingService.signedUrl(path) : null;
  }

  Widget _placeholder({bool spinner = false, IconData? icon}) => Container(
    color: const Color(0xFFE5E7EB),
    child: Center(
      child: spinner
          ? const SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2))
          : Icon(icon ?? Icons.image_outlined,
          size: 32, color: const Color(0xFF9CA3AF)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final bytes = widget.message.localBytes;
    if (bytes != null) {
      return Image.memory(bytes, fit: widget.fit, gaplessPlayback: true);
    }
    final future = _url;
    if (future == null) return _placeholder();
    return FutureBuilder<String>(
      future: future,
      builder: (context, snap) {
        if (snap.hasError) return _placeholder(icon: Icons.broken_image_outlined);
        if (!snap.hasData) return _placeholder(spinner: true);
        return Image.network(
          snap.data!,
          fit: widget.fit,
          loadingBuilder: (c, child, progress) =>
          progress == null ? child : _placeholder(spinner: true),
          errorBuilder: (_, __, ___) =>
              _placeholder(icon: Icons.broken_image_outlined),
        );
      },
    );
  }
}

class ChatImageBubble extends StatelessWidget {
  final LinkMessage message;

  const ChatImageBubble({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final sending = message.state == SendState.sending;
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => ChatImageViewer(message: message),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 220,
          height: 220,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ChatImage(message: message),
              if (sending)
                Container(
                  color: Colors.black38,
                  child: const Center(
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                          strokeWidth: 3, color: Colors.white),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChatImageViewer extends StatelessWidget {
  final LinkMessage message;

  const ChatImageViewer({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SafeArea(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: Center(
            child: ChatImage(message: message, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// File
// ─────────────────────────────────────────────────────────────

class ChatFileBubble extends StatefulWidget {
  final LinkMessage message;
  final bool mine;

  const ChatFileBubble({super.key, required this.message, required this.mine});

  @override
  State<ChatFileBubble> createState() => _ChatFileBubbleState();
}

class _ChatFileBubbleState extends State<ChatFileBubble> {
  bool _opening = false;

  IconData _iconFor(String ext) {
    switch (ext) {
      case 'pdf':
        return Icons.picture_as_pdf_outlined;
      case 'doc':
      case 'docx':
        return Icons.description_outlined;
      case 'xls':
      case 'xlsx':
        return Icons.table_chart_outlined;
      case 'ppt':
      case 'pptx':
        return Icons.slideshow_outlined;
      case 'txt':
        return Icons.article_outlined;
      default:
        return Icons.insert_drive_file_outlined;
    }
  }

  Future<void> _open() async {
    final path = widget.message.mediaPath;
    if (path == null || _opening) return;
    setState(() => _opening = true);
    try {
      final url = await MessagingService.signedUrl(path);
      final ok = await launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication);
      if (!ok && mounted) _snack(context, 'No app found to open this file');
    } catch (_) {
      if (mounted) _snack(context, 'Could not open the file');
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.message;
    final mine = widget.mine;
    final name = m.mediaName ?? 'File';
    final ext = MessagingService.extOf(name);
    final sending = m.state == SendState.sending;
    final fg = mine ? Colors.white : const Color(0xFF333333);
    final sub = mine ? Colors.white70 : const Color(0xFF6B7280);
    final tint = mine
        ? Colors.white.withOpacity(0.2)
        : const Color(0xFF6366F1).withOpacity(0.12);

    final meta = sending
        ? 'Uploading…'
        : [
      if (m.mediaSize != null) _fmtSize(m.mediaSize),
      if (ext.isNotEmpty) ext.toUpperCase(),
    ].join(' · ');

    return GestureDetector(
      onTap: sending ? null : _open,
      child: SizedBox(
        width: 230,
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                  color: tint, borderRadius: BorderRadius.circular(12)),
              child: _opening
                  ? Padding(
                padding: const EdgeInsets.all(12),
                child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: mine ? Colors.white : const Color(0xFF6366F1)),
              )
                  : Icon(_iconFor(ext),
                  color: mine ? Colors.white : const Color(0xFF6366F1)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: fg)),
                  const SizedBox(height: 2),
                  Text(meta, style: TextStyle(fontSize: 12, color: sub)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Voice note
// ─────────────────────────────────────────────────────────────

class ChatVoiceBubble extends StatelessWidget {
  final LinkMessage message;
  final bool mine;

  const ChatVoiceBubble({super.key, required this.message, required this.mine});

  Future<void> _toggle(BuildContext context) async {
    try {
      await ChatAudioController.instance.toggle(message.id, () async {
        final path = message.mediaPath;
        if (path == null) throw Exception('missing file');
        return UrlSource(await MessagingService.signedUrl(path));
      });
    } catch (_) {
      if (context.mounted) _snack(context, 'Could not play this voice note');
    }
  }

  @override
  Widget build(BuildContext context) {
    final audio = ChatAudioController.instance;
    final color = mine ? Colors.white : const Color(0xFF6366F1);
    final textColor = mine ? Colors.white70 : const Color(0xFF6B7280);
    final sending = message.state == SendState.sending;

    return SizedBox(
      width: 230,
      child: AnimatedBuilder(
        animation: audio,
        builder: (context, _) {
          final active = audio.currentId == message.id;
          final playing = active && audio.isPlaying;
          final loading = active && audio.loading;
          final known = Duration(milliseconds: message.durationMs ?? 0);
          final total = (active && audio.duration > Duration.zero)
              ? audio.duration
              : known;
          final pos = active ? audio.position : Duration.zero;
          final frac = total.inMilliseconds == 0
              ? 0.0
              : (pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
          final shown = (active && pos > Duration.zero) ? pos : total;

          return Row(
            children: [
              GestureDetector(
                onTap: sending ? null : () => _toggle(context),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.2),
                    shape: BoxShape.circle,
                  ),
                  child: loading
                      ? Padding(
                    padding: const EdgeInsets.all(10),
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: color),
                  )
                      : Icon(playing ? Icons.pause : Icons.play_arrow,
                      color: color),
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayShape: SliderComponentShape.noOverlay,
                    activeTrackColor: color,
                    inactiveTrackColor: color.withOpacity(0.3),
                    thumbColor: color,
                    disabledActiveTrackColor: color.withOpacity(0.5),
                    disabledInactiveTrackColor: color.withOpacity(0.25),
                    disabledThumbColor: color.withOpacity(0.5),
                  ),
                  child: Slider(
                    value: frac,
                    onChanged: (active && total > Duration.zero)
                        ? (v) => audio.seek(Duration(
                        milliseconds: (v * total.inMilliseconds).round()))
                        : null,
                  ),
                ),
              ),
              Text(sending ? '…' : _fmtDuration(shown),
                  style: TextStyle(fontSize: 12, color: textColor)),
            ],
          );
        },
      ),
    );
  }
}