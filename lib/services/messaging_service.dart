// lib/services/messaging_service.dart
//
// Parent-teacher messaging: teacher directory, teacher public profile and
// link requests (parent -> teacher, per child). Chat functions are added in
// a later phase. Every write goes through the Supabase functions created by
// the Phase 1 SQL, so the database decides who is allowed to do what.

import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_client.dart';

String? _clean(dynamic v) {
  final s = v?.toString().trim();
  return (s == null || s.isEmpty) ? null : s;
}

List<String> _stringList(dynamic v) =>
    v is List ? v.map((e) => e.toString()).toList() : <String>[];

/// "Ms. Sarah Khan" -> "SK", "Mr. Johnson" -> "J"
String initialsOf(String name) {
  final clean = name
      .replaceFirst(
      RegExp(r'^(ms|mr|mrs|miss|dr)\.?\s+', caseSensitive: false), '')
      .trim();
  if (clean.isEmpty) return '?';
  final parts = clean.split(RegExp(r'\s+'));
  if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  return parts[0][0].toUpperCase();
}

// ─────────────────────────────────────────────────────────────
// Models
// ─────────────────────────────────────────────────────────────

class ChildSummary {
  final String id;
  final String name;
  final String? avatar;

  const ChildSummary({required this.id, required this.name, this.avatar});

  String get emoji {
    switch (avatar) {
      case 'dino':
        return '🦕';
      case 'robot':
        return '🤖';
      case 'kitty':
        return '🐱';
      case 'rocket':
        return '🚀';
      default:
        return '🧒';
    }
  }
}

/// One teacher as shown in the parent's directory.
class TeacherListing {
  final String id;
  final String name;
  final String? school;
  final List<String> grades;
  final String? qualifications;
  final String? specialization;
  final String? bio;
  final int? yearsExperience;
  final String? email; // null unless the teacher chose to show it
  final String? phone; // null unless the teacher chose to show it
  final bool acceptingRequests;
  final String? avatarUrl;

  const TeacherListing({
    required this.id,
    required this.name,
    this.school,
    this.grades = const [],
    this.qualifications,
    this.specialization,
    this.bio,
    this.yearsExperience,
    this.email,
    this.phone,
    this.acceptingRequests = true,
    this.avatarUrl,
  });

  factory TeacherListing.fromJson(Map<String, dynamic> j) => TeacherListing(
    id: j['teacher_id'].toString(),
    name: _clean(j['full_name']) ?? 'Teacher',
    school: _clean(j['school_name']),
    grades: _stringList(j['grades_taught']),
    qualifications: _clean(j['qualifications']),
    specialization: _clean(j['specialization']),
    bio: _clean(j['bio']),
    yearsExperience: (j['years_experience'] as num?)?.toInt(),
    email: _clean(j['email']),
    phone: _clean(j['phone']),
    acceptingRequests: j['accepting_requests'] == true,
    avatarUrl: _clean(j['avatar_url']),
  );

  String get initials => initialsOf(name);
}

/// The signed-in teacher's own editable public profile.
class MyTeacherProfile {
  final String fullName;
  final String? school;
  final String? qualifications;
  final String? specialization;
  final String? bio;
  final String? phone;
  final int? yearsExperience;
  final bool showEmail;
  final bool showPhone;
  final bool isListed;
  final bool acceptingRequests;

  const MyTeacherProfile({
    required this.fullName,
    this.school,
    this.qualifications,
    this.specialization,
    this.bio,
    this.phone,
    this.yearsExperience,
    this.showEmail = false,
    this.showPhone = false,
    this.isListed = false,
    this.acceptingRequests = true,
  });
}

/// One parent <-> teacher link for one child (= one chat room).
class ChatLink {
  final String linkId;
  final String status; // pending | accepted | declined
  final String? requestNote;
  final DateTime? createdAt;
  final String childId;
  final String childName;
  final String? childAvatar;
  final String teacherId;
  final String teacherName;
  final String? teacherSpecialization;
  final String? teacherAvatarUrl;
  final String parentId;
  final String parentName;
  final String? parentAvatarUrl;
  final String? lastKind;
  final String? lastBody;
  final DateTime? lastAt;
  final int unreadCount;

  const ChatLink({
    required this.linkId,
    required this.status,
    this.requestNote,
    this.createdAt,
    required this.childId,
    required this.childName,
    this.childAvatar,
    required this.teacherId,
    required this.teacherName,
    this.teacherSpecialization,
    required this.parentId,
    required this.parentName,
    this.teacherAvatarUrl,
    this.parentAvatarUrl,
    this.lastKind,
    this.lastBody,
    this.lastAt,
    this.unreadCount = 0,
  });

  factory ChatLink.fromJson(Map<String, dynamic> j) => ChatLink(
    linkId: j['link_id'].toString(),
    status: j['status']?.toString() ?? 'pending',
    requestNote: _clean(j['request_note']),
    createdAt: DateTime.tryParse(j['link_created_at']?.toString() ?? ''),
    childId: j['child_id'].toString(),
    childName: _clean(j['child_name']) ?? 'Child',
    childAvatar: _clean(j['child_avatar']),
    teacherId: j['teacher_id'].toString(),
    teacherName: _clean(j['teacher_name']) ?? 'Teacher',
    teacherSpecialization: _clean(j['teacher_specialization']),
    parentId: j['parent_id'].toString(),
    parentName: _clean(j['parent_name']) ?? 'Parent',
    teacherAvatarUrl: _clean(j['teacher_avatar_url']),
    parentAvatarUrl: _clean(j['parent_avatar_url']),
    lastKind: _clean(j['last_kind']),
    lastBody: _clean(j['last_body']),
    lastAt: DateTime.tryParse(j['last_at']?.toString() ?? ''),
    unreadCount: (j['unread_count'] as num?)?.toInt() ?? 0,
  );

  String get childEmoji =>
      ChildSummary(id: childId, name: childName, avatar: childAvatar).emoji;

  bool get isPending => status == 'pending';
  bool get isAccepted => status == 'accepted';
  bool get isDeclined => status == 'declined';

  String get lastPreview {
    switch (lastKind) {
      case 'text':
        // A text with no body is one that was deleted for everyone.
        return lastBody ?? '🚫 Message deleted';
      case 'image':
        return '📷 Photo';
      case 'file':
        return '📎 File';
      case 'audio':
        return '🎤 Voice note';
      default:
        return '';
    }
  }
}

enum SendState { sent, sending, failed }

/// One chat message. `state`/`error` are local-only (optimistic sends).
/// The message a reply quotes: a small copy, so the quote still shows if
/// the original is deleted or not loaded.
class MessageRef {
  final String id;
  final String senderId;
  final String kind;
  final String preview;

  const MessageRef({
    required this.id,
    required this.senderId,
    required this.kind,
    required this.preview,
  });

  static MessageRef? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString();
    if (id == null || id.isEmpty) return null;
    return MessageRef(
      id: id,
      senderId: raw['sender_id']?.toString() ?? '',
      kind: raw['kind']?.toString() ?? 'text',
      preview: raw['preview']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() =>
      {'id': id, 'sender_id': senderId, 'kind': kind, 'preview': preview};
}

class LinkMessage {
  final String id;
  final String linkId;
  final String senderId;
  final String kind; // text | image | file | audio
  final String? body;
  final String? mediaPath;
  final String? mediaName;
  final String? mediaMime;
  final int? mediaSize;
  final int? durationMs;
  final DateTime createdAt;
  final DateTime? readAt;
  final SendState state;
  final String? error;

  /// File contents for a message that is still being sent (this device only).
  final Uint8List? localBytes;

  /// The message this one replies to, if any.
  final MessageRef? replyTo;

  /// Set when the sender deleted it for everyone; its content is gone.
  final DateTime? deletedAt;

  /// Users who deleted it just for themselves.
  final List<String> hiddenFor;

  const LinkMessage({
    required this.id,
    required this.linkId,
    required this.senderId,
    this.kind = 'text',
    this.body,
    this.mediaPath,
    this.mediaName,
    this.mediaMime,
    this.mediaSize,
    this.durationMs,
    required this.createdAt,
    this.readAt,
    this.state = SendState.sent,
    this.error,
    this.localBytes,
    this.replyTo,
    this.deletedAt,
    this.hiddenFor = const [],
  });

  bool get isDeleted => deletedAt != null;

  /// Short text for quotes and previews.
  String get preview {
    if (isDeleted) return 'Deleted message';
    switch (kind) {
      case 'image':
        return '📷 Photo';
      case 'file':
        return '📎 ${mediaName ?? 'File'}';
      case 'audio':
        return '🎤 Voice note';
      default:
        final t = (body ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
        return t.length > 120 ? '${t.substring(0, 120)}…' : t;
    }
  }

  MessageRef toRef() =>
      MessageRef(id: id, senderId: senderId, kind: kind, preview: preview);

  factory LinkMessage.fromJson(Map<String, dynamic> j) => LinkMessage(
    id: j['id'].toString(),
    linkId: j['link_id'].toString(),
    senderId: j['sender_id'].toString(),
    kind: j['kind']?.toString() ?? 'text',
    body: j['body']?.toString(),
    mediaPath: j['media_path']?.toString(),
    mediaName: j['media_name']?.toString(),
    mediaMime: j['media_mime']?.toString(),
    mediaSize: (j['media_size'] as num?)?.toInt(),
    durationMs: (j['duration_ms'] as num?)?.toInt(),
    createdAt:
    DateTime.tryParse(j['created_at']?.toString() ?? '')?.toLocal() ??
        DateTime.now(),
    readAt: DateTime.tryParse(j['read_at']?.toString() ?? '')?.toLocal(),
    replyTo: MessageRef.tryParse(j['reply_to']),
    deletedAt: DateTime.tryParse(j['deleted_at']?.toString() ?? '')?.toLocal(),
    hiddenFor: _stringList(j['hidden_for']),
  );

  LinkMessage copyWith({SendState? state, String? error, String? mediaPath}) =>
      LinkMessage(
        id: id,
        linkId: linkId,
        senderId: senderId,
        kind: kind,
        body: body,
        mediaPath: mediaPath ?? this.mediaPath,
        mediaName: mediaName,
        mediaMime: mediaMime,
        mediaSize: mediaSize,
        durationMs: durationMs,
        createdAt: createdAt,
        readAt: readAt,
        state: state ?? this.state,
        error: error,
        localBytes: localBytes,
        replyTo: replyTo,
        deletedAt: deletedAt,
        hiddenFor: hiddenFor,
      );

  /// Not saved on the server yet (optimistic copy).
  bool get isLocal => id.startsWith('local-');
}

// ─────────────────────────────────────────────────────────────
// Service
// ─────────────────────────────────────────────────────────────

class MessagingService {
  MessagingService._();

  static String get _uid {
    final u = supabase.auth.currentUser;
    if (u == null) throw Exception('You are signed out. Please sign in again.');
    return u.id;
  }

  /// Turns any error into an Exception with a message fit for a snackbar.
  static String _friendly(String m) {
    final l = m.toLowerCase();
    if (l.contains('row-level security')) {
      return 'You can no longer send messages in this chat.';
    }
    if (l.contains('mime type') || l.contains('not supported')) {
      return 'This file type is not allowed.';
    }
    if (l.contains('maximum allowed size') || l.contains('too large')) {
      return 'That file is too large. The limit is 25 MB.';
    }
    return m;
  }

  static Exception _fail(Object e) {
    if (e is PostgrestException) return Exception(_friendly(e.message));
    if (e is StorageException) return Exception(_friendly(e.message));
    return Exception(_friendly(e.toString().replaceFirst('Exception: ', '')));
  }

  // ── Teacher's own public profile ───────────────────────────

  static Future<MyTeacherProfile> loadMyTeacherProfile() async {
    try {
      final uid = _uid;
      final p = await supabase
          .from('profiles')
          .select('full_name, school_name')
          .eq('id', uid)
          .maybeSingle();
      final t = await supabase
          .from('teacher_profiles')
          .select()
          .eq('teacher_id', uid)
          .maybeSingle();
      return MyTeacherProfile(
        fullName: _clean(p?['full_name']) ?? '',
        school: _clean(p?['school_name']),
        qualifications: _clean(t?['qualifications']),
        specialization: _clean(t?['specialization']),
        bio: _clean(t?['bio']),
        phone: _clean(t?['phone']),
        yearsExperience: (t?['years_experience'] as num?)?.toInt(),
        showEmail: t?['show_email'] == true,
        showPhone: t?['show_phone'] == true,
        isListed: t?['is_listed'] == true,
        acceptingRequests: t == null ? true : t['accepting_requests'] != false,
      );
    } catch (e) {
      throw _fail(e);
    }
  }

  static Future<void> saveMyTeacherProfile(MyTeacherProfile p) async {
    try {
      final uid = _uid;
      await supabase.from('profiles').update({
        'full_name': p.fullName,
        'school_name': p.school,
      }).eq('id', uid);
      await supabase.from('teacher_profiles').upsert({
        'teacher_id': uid,
        'qualifications': p.qualifications,
        'specialization': p.specialization,
        'bio': p.bio,
        'phone': p.phone,
        'years_experience': p.yearsExperience,
        'show_email': p.showEmail,
        'show_phone': p.showPhone,
        'is_listed': p.isListed,
        'accepting_requests': p.acceptingRequests,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      throw _fail(e);
    }
  }

  // ── Parent side ────────────────────────────────────────────

  static Future<List<TeacherListing>> fetchDirectory() async {
    try {
      final rows = await supabase.rpc('get_teacher_directory');
      return [
        for (final r in (rows as List))
          TeacherListing.fromJson(Map<String, dynamic>.from(r as Map)),
      ];
    } catch (e) {
      throw _fail(e);
    }
  }

  static Future<List<ChildSummary>> myChildren() async {
    try {
      final rows = await supabase
          .from('children')
          .select('id, name, avatar')
          .eq('parent_id', _uid)
          .order('created_at');
      return [
        for (final r in (rows as List))
          ChildSummary(
            id: r['id'].toString(),
            name: r['name']?.toString() ?? 'Child',
            avatar: r['avatar']?.toString(),
          ),
      ];
    } catch (e) {
      throw _fail(e);
    }
  }

  // ── Links (both roles) ─────────────────────────────────────

  /// Every link the signed-in user is part of (pending, accepted, and for
  /// parents also declined). Works for both parent and teacher accounts.
  static Future<List<ChatLink>> myLinks() async {
    try {
      final rows = await supabase.rpc('get_my_links');
      return [
        for (final r in (rows as List))
          ChatLink.fromJson(Map<String, dynamic>.from(r as Map)),
      ];
    } catch (e) {
      throw _fail(e);
    }
  }

  static Future<void> requestLink({
    required String childId,
    required String teacherId,
    String? note,
  }) async {
    try {
      final n = note?.trim();
      await supabase.rpc('request_teacher_link', params: {
        'p_child_id': childId,
        'p_teacher_id': teacherId,
        'p_note': (n == null || n.isEmpty) ? null : n,
      });
    } catch (e) {
      throw _fail(e);
    }
  }

  /// Teacher: 'accept' | 'decline' | 'remove'.  Parent: 'cancel' | 'unlink'.
  static Future<void> respond(String linkId, String action) async {
    try {
      await supabase.rpc('respond_to_link',
          params: {'p_link_id': linkId, 'p_action': action});
    } catch (e) {
      throw _fail(e);
    }
  }

  // ── Chat ───────────────────────────────────────────────────

  static const int pageSize = 40;

  static String get currentUserId => _uid;

  /// Oldest-first page of messages. Pass [before] to load older ones.
  static Future<List<LinkMessage>> fetchMessages(
      String linkId, {
        DateTime? before,
        int limit = pageSize,
      }) async {
    try {
      var q = supabase.from('messages').select().eq('link_id', linkId);
      if (before != null) {
        q = q.lt('created_at', before.toUtc().toIso8601String());
      }
      final rows = await q.order('created_at', ascending: false).limit(limit);
      return [
        for (final r in (rows as List).reversed)
          LinkMessage.fromJson(Map<String, dynamic>.from(r as Map)),
      ];
    } catch (e) {
      throw _fail(e);
    }
  }

  static Future<LinkMessage> sendText(String linkId, String body,
      {MessageRef? replyTo}) async {
    try {
      return await _insert({
        'link_id': linkId,
        'sender_id': _uid,
        'kind': 'text',
        'body': body.trim(),
      }, replyTo);
    } catch (e) {
      throw _fail(e);
    }
  }

  /// Inserts a message row, with its reply if there is one. If the database
  /// hasn't had chat_reply_delete_migration.sql run yet, the message is
  /// still sent, just without the quote.
  static Future<LinkMessage> _insert(Map<String, dynamic> row, MessageRef? replyTo) async {
    Future<LinkMessage> go(Map<String, dynamic> r) async => LinkMessage.fromJson(
        Map<String, dynamic>.from(
            await supabase.from('messages').insert(r).select().single()));
    if (replyTo == null) return go(row);
    try {
      return await go({...row, 'reply_to': replyTo.toJson()});
    } on PostgrestException catch (e) {
      if (!_missingColumn(e)) rethrow;
      return go(row);
    }
  }

  static bool _missingColumn(PostgrestException e) =>
      e.code == 'PGRST204' || e.code == '42703' || e.message.contains('reply_to');

  // ── Deleting ───────────────────────────────────────────────

  static String _deleteError(Object e) {
    final m = e is PostgrestException ? e.message : e.toString();
    if (m.contains('Could not find the function') || m.contains('does not exist')) {
      return "Deleting messages isn't set up on the server yet. "
          '(Run chat_reply_delete_migration.sql in Supabase.)';
    }
    return _friendly(m);
  }

  /// "Delete for everyone" — only for your own messages. Both people see
  /// "This message was deleted" in its place.
  static Future<void> deleteForEveryone(LinkMessage m) async {
    try {
      await supabase.rpc('delete_message', params: {'p_message_id': m.id});
    } catch (e) {
      throw Exception(_deleteError(e));
    }
    final path = m.mediaPath;
    if (path != null) {
      // Remove the file too. Best effort: storage rules may not allow it.
      try {
        await supabase.storage.from('chat-media').remove([path]);
      } catch (_) {}
    }
  }

  /// "Delete for me" — hides the message for you only.
  static Future<void> deleteForMe(LinkMessage m) async {
    try {
      await supabase.rpc('hide_message', params: {'p_message_id': m.id});
    } catch (e) {
      throw Exception(_deleteError(e));
    }
  }

  /// Marks the other person's messages as read. Never throws.
  static Future<void> markRead(String linkId) async {
    try {
      await supabase.rpc('mark_link_read', params: {'p_link_id': linkId});
    } catch (_) {}
  }

  /// Live updates for one chat: new messages, read receipts, and the link
  /// being ended by the other side.
  static RealtimeChannel subscribeToLink(
      String linkId, {
        required void Function(LinkMessage) onInsert,
        required void Function(LinkMessage) onUpdate,
        required void Function(String status) onLinkStatus,
        void Function()? onSubscribed,
      }) {
    final messageFilter = PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'link_id',
      value: linkId,
    );
    return supabase
        .channel('chat-$linkId-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'messages',
      filter: messageFilter,
      callback: (p) => onInsert(LinkMessage.fromJson(p.newRecord)),
    )
        .onPostgresChanges(
      event: PostgresChangeEvent.update,
      schema: 'public',
      table: 'messages',
      filter: messageFilter,
      callback: (p) => onUpdate(LinkMessage.fromJson(p.newRecord)),
    )
        .onPostgresChanges(
      event: PostgresChangeEvent.update,
      schema: 'public',
      table: 'teacher_links',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'id',
        value: linkId,
      ),
      callback: (p) =>
          onLinkStatus(p.newRecord['status']?.toString() ?? ''),
    )
        .subscribe((status, error) {
      if (status == RealtimeSubscribeStatus.subscribed) onSubscribed?.call();
    });
  }

  static Future<void> unsubscribe(RealtimeChannel channel) async {
    try {
      await supabase.removeChannel(channel);
    } catch (_) {}
  }

  // ── Media ──────────────────────────────────────────────────

  static const int maxUploadBytes = 25 * 1024 * 1024;

  /// Document types the file picker offers (all allowed by the bucket).
  static const List<String> fileExtensions = [
    'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt',
  ];

  static String extOf(String name) {
    final i = name.lastIndexOf('.');
    if (i < 0 || i == name.length - 1) return '';
    return name.substring(i + 1).toLowerCase();
  }

  static String mimeFor(String ext,
      {String fallback = 'application/octet-stream'}) {
    switch (ext.toLowerCase()) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'gif':
        return 'image/gif';
      case 'webp':
        return 'image/webp';
      case 'heic':
        return 'image/heic';
      case 'pdf':
        return 'application/pdf';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'xls':
        return 'application/vnd.ms-excel';
      case 'xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case 'ppt':
        return 'application/vnd.ms-powerpoint';
      case 'pptx':
        return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
      case 'txt':
        return 'text/plain';
      case 'm4a':
      case 'mp4':
      case 'aac':
        return 'audio/mp4';
      case 'mp3':
        return 'audio/mpeg';
      case 'wav':
        return 'audio/wav';
      case 'ogg':
        return 'audio/ogg';
      case 'webm':
        return 'audio/webm';
      default:
        return fallback;
    }
  }

  static final Random _rng = Random.secure();

  static String _randomName(String ext) {
    final id =
        '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_rng.nextInt(0x100000000).toRadixString(36)}';
    return ext.isEmpty ? id : '$id.$ext';
  }

  /// Uploads a local file into the private chat bucket and returns its
  /// storage path (<link id>/<random>.<ext>).
  static Future<String> uploadChatFile(
      String linkId,
      Uint8List bytes, {
        required String mime,
        required String ext,
      }) async {
    try {
      final path = '$linkId/${_randomName(ext)}';
      await supabase.storage.from('chat-media').uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: mime, upsert: false),
      );
      return path;
    } catch (e) {
      throw _fail(e);
    }
  }

  /// Saves the message row for a file that is already uploaded.
  static Future<LinkMessage> sendMedia({
    required String linkId,
    required String kind, // image | file | audio
    required String mediaPath,
    String? name,
    String? mime,
    int? size,
    int? durationMs,
    MessageRef? replyTo,
  }) async {
    try {
      return await _insert({
        'link_id': linkId,
        'sender_id': _uid,
        'kind': kind,
        'media_path': mediaPath,
        'media_name': name,
        'media_mime': mime,
        'media_size': size,
        'duration_ms': durationMs,
      }, replyTo);
    } catch (e) {
      throw _fail(e);
    }
  }

  static final Map<String, ({String url, DateTime expires})> _urlCache = {};

  /// Temporary download link for a chat file, cached for ~1 hour.
  static Future<String> signedUrl(String path) async {
    final hit = _urlCache[path];
    if (hit != null &&
        hit.expires.isAfter(DateTime.now().add(const Duration(minutes: 2)))) {
      return hit.url;
    }
    try {
      final url =
      await supabase.storage.from('chat-media').createSignedUrl(path, 3600);
      _urlCache[path] = (
      url: url,
      expires: DateTime.now().add(const Duration(minutes: 60)),
      );
      return url;
    } catch (e) {
      throw _fail(e);
    }
  }
}