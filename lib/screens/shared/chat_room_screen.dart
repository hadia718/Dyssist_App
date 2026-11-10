import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/chat_audio_controller.dart';
import '../../services/messaging_service.dart';
import '../../widgets/chat_media_bubbles.dart';

/// One chat room, used by both parent and teacher. Which side you are is
/// worked out from the signed-in user, so the same screen serves both.
class ChatRoomScreen extends StatefulWidget {
  final ChatLink link;
  final VoidCallback onBack;

  const ChatRoomScreen({
    super.key,
    required this.link,
    required this.onBack,
  });

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen>
    with WidgetsBindingObserver {
  static const _indigo = Color(0xFF6366F1);
  static const int _maxRecordSeconds = 300;

  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _focus = FocusNode();
  final _picker = ImagePicker();
  final _recorder = AudioRecorder();

  late final String _me;
  List<LinkMessage> _messages = []; // oldest first
  bool _loading = true;
  String? _error;
  bool _hasMore = true;
  bool _loadingMore = false;
  bool _ended = false;
  bool _resumed = true;
  bool _canSend = false;
  int _localSeq = 0;
  RealtimeChannel? _channel;

  /// The message being replied to, shown above the input bar.
  LinkMessage? _replyingTo;

  /// One key per message bubble, so tapping a quote can scroll to it.
  final Map<String, GlobalKey> _bubbleKeys = {};

  // Voice recording
  bool _recording = false;
  int _recSeconds = 0;
  Timer? _recTimer;
  final Stopwatch _recWatch = Stopwatch();

  bool get _iAmTeacher => widget.link.teacherId == _me;

  String get _title =>
      _iAmTeacher ? widget.link.parentName : widget.link.teacherName;

  String? get _otherAvatarUrl =>
      _iAmTeacher ? widget.link.parentAvatarUrl : widget.link.teacherAvatarUrl;

  String get _subtitle => _iAmTeacher
      ? 'Parent of ${widget.link.childEmoji} ${widget.link.childName}'
      : 'Teacher · for ${widget.link.childEmoji} ${widget.link.childName}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _me = MessagingService.currentUserId;
    _ended = !widget.link.isAccepted;
    _scrollCtrl.addListener(_onScroll);
    _inputCtrl.addListener(() {
      final can = _inputCtrl.text.trim().isNotEmpty;
      if (can != _canSend) setState(() => _canSend = can);
    });

    _channel = MessagingService.subscribeToLink(
      widget.link.linkId,
      onInsert: _onInsert,
      onUpdate: (m) {
        if (!mounted) return;
        setState(() => _merge([m]));
      },
      onLinkStatus: (status) {
        if (!mounted) return;
        setState(() => _ended = status != 'accepted');
      },
      // Fires on first connect and on every reconnect: catch up on anything
      // that arrived while we were offline.
      onSubscribed: () {
        if (!_loading) _syncLatest();
      },
    );
    _loadInitial();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final ch = _channel;
    if (ch != null) MessagingService.unsubscribe(ch);
    _recTimer?.cancel();
    if (_recording) _recorder.cancel();
    _recorder.dispose();
    ChatAudioController.instance.stop();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    if (_resumed && !_loading) _syncLatest();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // ─── Data ─────────────────────────────────────────────────
  void _merge(List<LinkMessage> incoming) {
    final byId = {for (final m in _messages) m.id: m};
    for (final m in incoming) {
      byId[m.id] = m;
    }
    _messages = byId.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await MessagingService.fetchMessages(widget.link.linkId);
      if (!mounted) return;
      setState(() {
        _merge(page);
        _hasMore = page.length >= MessagingService.pageSize;
        _loading = false;
      });
      _markReadIfNeeded();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _syncLatest() async {
    try {
      final page = await MessagingService.fetchMessages(widget.link.linkId);
      if (!mounted) return;
      setState(() => _merge(page));
      _markReadIfNeeded();
    } catch (_) {}
  }

  Future<void> _loadOlder() async {
    if (_loadingMore || !_hasMore || _messages.isEmpty) return;
    final saved = _messages.where((m) => !m.isLocal);
    if (saved.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final page = await MessagingService.fetchMessages(
        widget.link.linkId,
        before: saved.first.createdAt,
      );
      if (!mounted) return;
      setState(() {
        _merge(page);
        _hasMore = page.length >= MessagingService.pageSize;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final p = _scrollCtrl.position;
    if (p.pixels >= p.maxScrollExtent - 300) _loadOlder();
  }

  void _onInsert(LinkMessage m) {
    if (!mounted) return;
    setState(() {
      // My own message can arrive here before the send call returns:
      // drop the optimistic copy so it does not show twice.
      if (m.senderId == _me) {
        final i = _messages.indexWhere((x) =>
        x.isLocal &&
            x.state == SendState.sending &&
            x.kind == m.kind &&
            (m.kind == 'text'
                ? x.body == m.body
                : (x.mediaPath != null && x.mediaPath == m.mediaPath)));
        if (i >= 0) _messages.removeAt(i);
      }
      _merge([m]);
    });
    if (m.senderId != _me) _markReadIfNeeded();
  }

  void _markReadIfNeeded() {
    if (!_resumed) return;
    final unread = _messages.any((m) => m.senderId != _me && m.readAt == null);
    if (unread) MessagingService.markRead(widget.link.linkId);
  }

  // ─── Sending ──────────────────────────────────────────────
  String _newLocalId() =>
      'local-${DateTime.now().microsecondsSinceEpoch}-${_localSeq++}';

  Future<void> _send() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _ended) return;
    _inputCtrl.clear();

    final local = LinkMessage(
      id: _newLocalId(),
      linkId: widget.link.linkId,
      senderId: _me,
      kind: 'text',
      body: text,
      createdAt: DateTime.now(),
      state: SendState.sending,
      replyTo: _takeReply(),
    );
    setState(() => _messages = [..._messages, local]);
    _scrollToBottom();
    await _deliver(local);
  }

  /// Image, file or voice note from a local file.
  Future<void> _sendLocalMedia({
    required String kind,
    required Uint8List bytes,
    required String name,
    required String mime,
    int? durationMs,
  }) async {
    final size = bytes.length;
    if (_ended) {
      _snack('This connection has ended.');
      return;
    }
    if (size > MessagingService.maxUploadBytes) {
      _snack('That file is too large. The limit is 25 MB.');
      return;
    }
    final local = LinkMessage(
      id: _newLocalId(),
      linkId: widget.link.linkId,
      senderId: _me,
      kind: kind,
      mediaName: name,
      mediaMime: mime,
      mediaSize: size,
      durationMs: durationMs,
      localBytes: bytes,
      createdAt: DateTime.now(),
      state: SendState.sending,
      replyTo: _takeReply(),
    );
    setState(() => _messages = [..._messages, local]);
    _scrollToBottom();
    await _deliver(local);
  }

  void _updateLocal(String id, LinkMessage Function(LinkMessage) change) {
    if (!mounted) return;
    setState(() {
      _messages = [for (final m in _messages) m.id == id ? change(m) : m];
    });
  }

  /// Uploads once. If a retry happens after a successful upload, the saved
  /// path is reused so the file is not uploaded twice.
  Future<String> _ensureUploaded(LinkMessage local) async {
    final existing = local.mediaPath;
    if (existing != null) return existing;
    final bytes = local.localBytes;
    if (bytes == null) throw Exception('The file is no longer available.');
    final ext = local.kind == 'audio'
        ? (local.mediaMime == 'audio/webm' ? 'webm' : 'm4a')
        : MessagingService.extOf(local.mediaName ?? '');
    final uploaded = await MessagingService.uploadChatFile(
      widget.link.linkId,
      bytes,
      mime: local.mediaMime ?? 'application/octet-stream',
      ext: ext,
    );
    _updateLocal(local.id, (m) => m.copyWith(mediaPath: uploaded));
    return uploaded;
  }

  Future<void> _deliver(LinkMessage local) async {
    try {
      final LinkMessage saved;
      if (local.kind == 'text') {
        saved = await MessagingService.sendText(
            widget.link.linkId, local.body ?? '',
            replyTo: local.replyTo);
      } else {
        final path = await _ensureUploaded(local);
        saved = await MessagingService.sendMedia(
          linkId: widget.link.linkId,
          kind: local.kind,
          mediaPath: path,
          name: local.mediaName,
          mime: local.mediaMime,
          size: local.mediaSize,
          durationMs: local.durationMs,
          replyTo: local.replyTo,
        );
      }
      if (!mounted) return;
      setState(() {
        _messages.removeWhere((m) => m.id == local.id);
        _merge([saved]);
      });
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      _updateLocal(local.id,
              (m) => m.copyWith(state: SendState.failed, error: msg));
    }
  }


  void _retry(LinkMessage failed) {
    _updateLocal(failed.id, (m) => m.copyWith(state: SendState.sending));
    _deliver(failed);
  }

  void _discard(LinkMessage m) {
    setState(() => _messages.removeWhere((x) => x.id == m.id));
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(0,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _copy(LinkMessage m) async {
    await Clipboard.setData(ClipboardData(text: m.body ?? ''));
    _snack('Copied');
  }

  // ─── Reply & delete ───────────────────────────────────────
  /// The quote for the next message sent, cleared once used.
  MessageRef? _takeReply() {
    final r = _replyingTo?.toRef();
    if (_replyingTo != null) setState(() => _replyingTo = null);
    return r;
  }

  void _startReply(LinkMessage m) {
    if (_ended || m.isDeleted || m.isLocal) return;
    setState(() => _replyingTo = m);
    _focus.requestFocus();
  }

  String _nameOf(String senderId) => senderId == _me ? 'You' : _title;

  /// Long-press (or right-click) on a message.
  void _messageActions(LinkMessage m) {
    if (m.isLocal) return;
    final mine = m.senderId == _me;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!_ended && !m.isDeleted)
              ListTile(
                leading: const Icon(Icons.reply),
                title: const Text('Reply'),
                onTap: () {
                  Navigator.pop(sheet);
                  _startReply(m);
                },
              ),
            if (m.kind == 'text' && !m.isDeleted)
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('Copy'),
                onTap: () {
                  Navigator.pop(sheet);
                  _copy(m);
                },
              ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete for me'),
              onTap: () {
                Navigator.pop(sheet);
                _delete(m, everyone: false);
              },
            ),
            if (mine && !m.isDeleted)
              ListTile(
                leading: const Icon(Icons.delete_forever_outlined, color: Color(0xFFDC2626)),
                title: const Text('Delete for everyone',
                    style: TextStyle(color: Color(0xFFDC2626))),
                onTap: () {
                  Navigator.pop(sheet);
                  _delete(m, everyone: true);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(LinkMessage m, {required bool everyone}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(everyone ? 'Delete for everyone?' : 'Delete for you?'),
        content: Text(everyone
            ? 'This message will be removed for you and $_title.'
            : 'This message will be removed from your chat only. $_title will still see it.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Delete', style: TextStyle(color: Color(0xFFDC2626))),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      if (everyone) {
        await MessagingService.deleteForEveryone(m);
        if (!mounted) return;
        // Show it straight away; the live update confirms it on both sides.
        setState(() => _merge([_asDeleted(m)]));
      } else {
        await MessagingService.deleteForMe(m);
        if (!mounted) return;
        setState(() => _merge([_asHiddenForMe(m)]));
      }
      if (_replyingTo?.id == m.id) setState(() => _replyingTo = null);
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  LinkMessage _asDeleted(LinkMessage m) => LinkMessage(
        id: m.id,
        linkId: m.linkId,
        senderId: m.senderId,
        kind: m.kind,
        createdAt: m.createdAt,
        readAt: m.readAt,
        deletedAt: DateTime.now(),
        hiddenFor: m.hiddenFor,
      );

  LinkMessage _asHiddenForMe(LinkMessage m) => LinkMessage(
        id: m.id,
        linkId: m.linkId,
        senderId: m.senderId,
        kind: m.kind,
        body: m.body,
        mediaPath: m.mediaPath,
        mediaName: m.mediaName,
        mediaMime: m.mediaMime,
        mediaSize: m.mediaSize,
        durationMs: m.durationMs,
        createdAt: m.createdAt,
        readAt: m.readAt,
        replyTo: m.replyTo,
        deletedAt: m.deletedAt,
        hiddenFor: [...m.hiddenFor, _me],
      );

  /// Tapping a quote jumps to the original, if it is loaded.
  void _jumpTo(String messageId) {
    final ctx = _bubbleKeys[messageId]?.currentContext;
    if (ctx == null) {
      _snack('That message is further up in the chat.');
      return;
    }
    Scrollable.ensureVisible(ctx,
        duration: const Duration(milliseconds: 300), alignment: 0.5);
  }

  Widget _quote(MessageRef ref, bool mine) {
    final stillThere = _messages.any((x) => x.id == ref.id && !x.isDeleted);
    return GestureDetector(
      onTap: () => _jumpTo(ref.id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
        decoration: BoxDecoration(
          color: mine ? Colors.white.withOpacity(0.18) : Colors.black.withOpacity(0.06),
          borderRadius: BorderRadius.circular(10),
          border: Border(
            left: BorderSide(color: mine ? Colors.white : _indigo, width: 3),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_nameOf(ref.senderId),
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: mine ? Colors.white : _indigo)),
            Text(
              stillThere || !_messages.any((x) => x.id == ref.id)
                  ? ref.preview
                  : 'Deleted message',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 13,
                  color: mine ? Colors.white.withOpacity(0.85) : const Color(0xFF4B5563)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _replyBar() {
    final r = _replyingTo!;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        decoration: BoxDecoration(
          color: const Color(0xFFEEF2FF),
          borderRadius: BorderRadius.circular(12),
          border: const Border(left: BorderSide(color: _indigo, width: 3)),
        ),
        child: Row(
          children: [
            const Icon(Icons.reply, size: 18, color: _indigo),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Replying to ${_nameOf(r.senderId)}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _indigo)),
                  Text(r.preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, color: Color(0xFF4B5563))),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Cancel reply',
              icon: const Icon(Icons.close, size: 20),
              onPressed: () => setState(() => _replyingTo = null),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Attachments ──────────────────────────────────────────
  void _showAttachSheet() {
    FocusScope.of(context).unfocus();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 4,
                decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(999)),
              ),
              const SizedBox(height: 16),
              _attachOption(
                icon: Icons.camera_alt_outlined,
                bg: const Color(0xFFE3F2FD),
                fg: _indigo,
                title: 'Camera',
                subtitle: 'Take a photo',
                onTap: () {
                  Navigator.pop(sheetContext);
                  _pickCamera();
                },
              ),
              const SizedBox(height: 10),
              _attachOption(
                icon: Icons.image_outlined,
                bg: const Color(0xFFFEF3C7),
                fg: const Color(0xFFF59E0B),
                title: 'Photos',
                subtitle: 'Choose one or more from your gallery',
                onTap: () {
                  Navigator.pop(sheetContext);
                  _pickGallery();
                },
              ),
              const SizedBox(height: 10),
              _attachOption(
                icon: Icons.insert_drive_file_outlined,
                bg: const Color(0xFFDCFCE7),
                fg: const Color(0xFF10B981),
                title: 'Document',
                subtitle: 'PDF, Word, Excel, PowerPoint or text (max 25 MB)',
                onTap: () {
                  Navigator.pop(sheetContext);
                  _pickFile();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _attachOption({
    required IconData icon,
    required Color bg,
    required Color fg,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              child: Icon(icon, color: fg),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF333333))),
                  Text(subtitle,
                      style: const TextStyle(
                          fontSize: 13, color: Color(0xFF6B7280))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sendImage(XFile x) async {
    final bytes = await x.readAsBytes();
    var name = x.name.isEmpty ? 'photo.jpg' : x.name;
    var ext = MessagingService.extOf(name);
    if (ext.isEmpty) {
      name = '$name.jpg';
      ext = 'jpg';
    }
    await _sendLocalMedia(
      kind: 'image',
      bytes: bytes,
      name: name,
      mime: MessagingService.mimeFor(ext, fallback: 'image/jpeg'),
    );
  }

  Future<void> _pickCamera() async {
    try {
      final x = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (x == null) return;
      await _sendImage(x);
    } catch (e) {
      debugPrint('Camera pick failed: $e');
      _snack('Could not open the camera: $e');
    }
  }

  Future<void> _pickGallery() async {
    try {
      final picked = await _picker.pickMultiImage(
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      // One at a time keeps the photos in the order they were chosen.
      for (final x in picked.take(10)) {
        await _sendImage(x);
      }
    } catch (e) {
      debugPrint('Gallery pick failed: $e');
      _snack('Could not open your photos: $e');
    }
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: MessagingService.fileExtensions,
        withData: true,
      );
      final f = result?.files.firstOrNull;
      if (f == null) return;
      final bytes = f.bytes;
      if (bytes == null) {
        _snack('Could not read that file');
        return;
      }
      await _sendLocalMedia(
        kind: 'file',
        bytes: bytes,
        name: f.name,
        mime: MessagingService.mimeFor(MessagingService.extOf(f.name)),
      );    } catch (e) {
      debugPrint('File pick failed: $e');
      _snack('Could not open that file: $e');
    }
  }

  // ─── Voice notes ──────────────────────────────────────────
  Future<void> _startRecording() async {
    if (_ended || _recording) return;
    FocusScope.of(context).unfocus();

    bool ok = false;
    try {
      ok = await _recorder.hasPermission();
    } catch (_) {}
    if (!ok) {
      await _micDenied();
      return;
    }
    try {
      // Browsers record to memory, so there is no file path there.
      var path = '';
      if (!kIsWeb) {
        final dir = await getTemporaryDirectory();
        path = '${dir.path}/chat_${DateTime.now().millisecondsSinceEpoch}.m4a';
      }
      await ChatAudioController.instance.stop();
      await _recorder.start(
        RecordConfig(
          encoder: kIsWeb ? AudioEncoder.opus : AudioEncoder.aacLc,
          bitRate: 64000,
        ),
        path: path,
      );
      _recWatch
        ..reset()
        ..start();
      _recSeconds = 0;
      _recTimer?.cancel();
      _recTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _recSeconds++);
        if (_recSeconds >= _maxRecordSeconds) {
          _snack('Maximum voice note length reached');
          _finishRecording();
        }
      });
      setState(() => _recording = true);
    } catch (e) {
      _snack('Could not start recording: $e');
    }
  }

  Future<void> _micDenied() async {
    var permanent = false;
    if (!kIsWeb) {
      try {
        permanent = await Permission.microphone.isPermanentlyDenied;
      } catch (_) {}
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(kIsWeb
          ? 'Allow microphone access in your browser (the lock icon in the address bar), then try again.'
          : 'Microphone permission is needed to record voice notes.'),
      action: permanent
          ? SnackBarAction(label: 'Settings', onPressed: openAppSettings)
          : null,
    ));
  }

  Future<void> _finishRecording() async {
    if (!_recording) return;
    _recTimer?.cancel();
    _recWatch.stop();
    final ms = _recWatch.elapsedMilliseconds;

    String? path;
    try {
      path = await _recorder.stop();
    } catch (_) {}
    if (!mounted) return;
    setState(() => _recording = false);

    if (path == null) {
      _snack('Recording failed. Please try again.');
      return;
    }
    if (ms < 1000) {
      _snack('Recording too short');
      return;
    }
    try {
      // In a browser the recorder returns a blob: address, on Android a file.
      final Uint8List bytes = kIsWeb
          ? await http.readBytes(Uri.parse(path))
          : await XFile(path).readAsBytes();
      await _sendLocalMedia(
        kind: 'audio',
        bytes: bytes,
        name: 'Voice note',
        mime: kIsWeb ? 'audio/webm' : 'audio/mp4',
        durationMs: ms,
      );
    } catch (e) {
      _snack('Could not read the recording: $e');
    }
  }

  Future<void> _cancelRecording() async {
    if (!_recording) return;
    _recTimer?.cancel();
    _recWatch.stop();
    try {
      await _recorder.cancel();
    } catch (_) {}
    if (mounted) setState(() => _recording = false);
  }

  // ─── Failed-message sheet ─────────────────────────────────
  void _failedSheet(LinkMessage m) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text(m.error ?? 'This message was not sent.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFF6B7280))),
            ),
            ListTile(
              leading: const Icon(Icons.refresh),
              title: const Text('Try again'),
              onTap: () {
                Navigator.pop(sheetContext);
                _retry(m);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Color(0xFFEF4444)),
              title: const Text('Delete',
                  style: TextStyle(color: Color(0xFFEF4444))),
              onTap: () {
                Navigator.pop(sheetContext);
                _discard(m);
              },
            ),
          ],
        ),
      ),
    );
  }

  // ─── Display helpers ──────────────────────────────────────
  /// Newest first (the list is reversed), with a date chip before each day.
  List<Object> _entries() {
    final out = <Object>[];
    DateTime? lastDay;
    for (final m in _messages) {
      if (m.hiddenFor.contains(_me)) continue; // deleted just for me
      final day = DateTime(m.createdAt.year, m.createdAt.month, m.createdAt.day);
      if (lastDay == null || day != lastDay) {
        out.add(day);
        lastDay = day;
      }
      out.add(m);
    }
    return out.reversed.toList();
  }

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final that = DateTime.utc(d.year, d.month, d.day);
    final diff = today.difference(that).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat.yMMMd().format(d);
  }

  String _initials(String name) {
    final clean = name
        .replaceFirst(
        RegExp(r'^(ms|mr|mrs|miss|dr)\.?\s+', caseSensitive: false), '')
        .trim();
    if (clean.isEmpty) return '?';
    final parts = clean.split(RegExp(r'\s+'));
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    return parts[0][0].toUpperCase();
  }

  String _fmtTimer(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  // ─── BUILD ────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F1E8),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(child: _buildBody()),
            if (_ended) _buildEndedBanner(),
            _buildInputBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, color: Color(0xFF2D3748)),
            onPressed: widget.onBack,
          ),
          CircleAvatar(
            radius: 20,
            backgroundColor: const Color(0xFFE0E7FF),
            backgroundImage:
            _otherAvatarUrl != null ? NetworkImage(_otherAvatarUrl!) : null,
            child: _otherAvatarUrl != null
                ? null
                : Text(_initials(_title),
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _indigo)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Color(0xFF333333),
                        fontSize: 17,
                        fontWeight: FontWeight.w600)),
                Text(_subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13, color: Color(0xFF6B7280))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 40, color: Color(0xFF9CA3AF)),
              const SizedBox(height: 12),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFF6B7280))),
              const SizedBox(height: 16),
              ElevatedButton(
                  onPressed: _loadInitial, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    if (_messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('👋', style: TextStyle(fontSize: 48)),
              const SizedBox(height: 12),
              Text('Say hello to $_title',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF4B5563))),
            ],
          ),
        ),
      );
    }

    final entries = _entries();
    return ListView.builder(
      controller: _scrollCtrl,
      reverse: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      itemCount: entries.length + (_loadingMore ? 1 : 0),
      itemBuilder: (context, i) {
        if (i >= entries.length) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Center(
                child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))),
          );
        }
        final e = entries[i];
        if (e is DateTime) return _dateChip(e);
        return _bubble(e as LinkMessage);
      },
    );
  }

  Widget _dateChip(DateTime d) => Center(
    child: Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(_dayLabel(d),
          style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF718096),
              fontWeight: FontWeight.w500)),
    ),
  );

  Widget _bubble(LinkMessage m) {
    final mine = m.senderId == _me;
    final maxW = MediaQuery.of(context).size.width * 0.78;
    final failed = m.state == SendState.failed;
    final isImage = m.kind == 'image';

    return Align(
      key: _bubbleKeys.putIfAbsent(m.id, GlobalKey.new),
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        // Long-press (phones) or right-click (computers): reply / copy / delete.
        onLongPress: m.isLocal ? null : () => _messageActions(m),
        onSecondaryTap: m.isLocal ? null : () => _messageActions(m),
        // Swipe a message sideways to reply to it.
        onHorizontalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0).abs() > 250) _startReply(m);
        },
        onTap: failed ? () => _failedSheet(m) : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxW),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: isImage
                ? const EdgeInsets.fromLTRB(4, 4, 4, 6)
                : const EdgeInsets.fromLTRB(14, 10, 12, 6),
            decoration: BoxDecoration(
              color: mine ? _indigo : const Color(0xFFE8E8E8),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(20),
                topRight: const Radius.circular(20),
                bottomLeft: Radius.circular(mine ? 20 : 4),
                bottomRight: Radius.circular(mine ? 4 : 20),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (m.replyTo != null && !m.isDeleted) _quote(m.replyTo!, mine),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _content(m, mine),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: EdgeInsets.only(right: isImage ? 8 : 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (failed)
                        const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Text('Not sent. Tap to retry',
                              style: TextStyle(
                                  fontSize: 11, color: Color(0xFFFECACA))),
                        ),
                      Text(DateFormat.jm().format(m.createdAt),
                          style: TextStyle(
                              fontSize: 11,
                              color: mine
                                  ? Colors.white.withOpacity(0.75)
                                  : const Color(0xFF9CA3AF))),
                      if (mine) ...[
                        const SizedBox(width: 4),
                        _statusIcon(m),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(LinkMessage m, bool mine) {
    if (m.isDeleted) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.block, size: 16, color: mine ? Colors.white70 : const Color(0xFF9CA3AF)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              mine ? 'You deleted this message' : 'This message was deleted',
              style: TextStyle(
                fontSize: 14,
                fontStyle: FontStyle.italic,
                color: mine ? Colors.white70 : const Color(0xFF6B7280),
              ),
            ),
          ),
        ],
      );
    }
    switch (m.kind) {
      case 'image':
        return ChatImageBubble(message: m);
      case 'file':
        return ChatFileBubble(message: m, mine: mine);
      case 'audio':
        return ChatVoiceBubble(message: m, mine: mine);
      default:
        return Text(
          m.body ?? '',
          style: TextStyle(
            fontSize: 15,
            height: 1.4,
            color: mine ? Colors.white : const Color(0xFF333333),
          ),
        );
    }
  }

  Widget _statusIcon(LinkMessage m) {
    switch (m.state) {
      case SendState.sending:
        return const Icon(Icons.schedule, size: 14, color: Colors.white70);
      case SendState.failed:
        return const Icon(Icons.error_outline,
            size: 14, color: Color(0xFFFECACA));
      case SendState.sent:
        return m.readAt != null
            ? const Icon(Icons.done_all, size: 15, color: Color(0xFF67E8F9))
            : const Icon(Icons.done, size: 15, color: Colors.white70);
    }
  }

  Widget _buildEndedBanner() => Container(
    width: double.infinity,
    color: const Color(0xFFFEF3C7),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: const Text(
      'This connection has ended. You can read past messages but cannot send new ones.',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 13, color: Color(0xFF92400E)),
    ),
  );

  Widget _circleButton({
    required IconData icon,
    required VoidCallback? onTap,
    Color color = _indigo,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: onTap == null ? color.withOpacity(0.35) : color,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 22, color: Colors.white),
      ),
    );
  }

  Widget _buildInputBar() {
    if (_recording) return _buildRecordingBar();
    if (_replyingTo == null || _ended) return _buildComposer();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [_replyBar(), _buildComposer()],
    );
  }

  Widget _buildComposer() {
    final showSend = _canSend;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline, size: 28),
            color: const Color(0xFF6B7280),
            onPressed: _ended ? null : _showAttachSheet,
          ),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: TextField(
                controller: _inputCtrl,
                focusNode: _focus,
                enabled: !_ended,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [LengthLimitingTextInputFormatter(4000)],
                style: const TextStyle(fontSize: 15),
                decoration: InputDecoration(
                  hintText: _ended ? 'Messaging is closed' : 'Type a message...',
                  border: InputBorder.none,
                  contentPadding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _circleButton(
            icon: showSend ? Icons.send : Icons.mic,
            onTap: _ended ? null : (showSend ? _send : _startRecording),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordingBar() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 28),
            color: const Color(0xFFEF4444),
            tooltip: 'Cancel',
            onPressed: _cancelRecording,
          ),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  AnimatedOpacity(
                    opacity: _recSeconds.isEven ? 1.0 : 0.3,
                    duration: const Duration(milliseconds: 500),
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: const BoxDecoration(
                          color: Color(0xFFEF4444), shape: BoxShape.circle),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(_fmtTimer(_recSeconds),
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF991B1B))),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text('Recording… tap send when done',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                        TextStyle(fontSize: 13, color: Color(0xFF991B1B))),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          _circleButton(icon: Icons.send, onTap: _finishRecording),
        ],
      ),
    );
  }
}