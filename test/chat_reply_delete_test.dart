// Reply and delete in the parent–teacher chat, checked from both sides
// against a fake Supabase that applies the same rules as
// supabase_scripts/chat_reply_delete_migration.sql.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:dyssist/screens/shared/chat_room_screen.dart';
import 'package:dyssist/services/messaging_service.dart';

const parentId = '11111111-1111-1111-1111-111111111111';
const teacherId = '22222222-2222-2222-2222-222222222222';
const linkId = '33333333-3333-3333-3333-333333333333';

String currentUser = parentId;
final List<Map<String, dynamic>> db = [];
int _seq = 0;

Map<String, dynamic> row(String sender, String body, int minute) => {
      'id': 'm${++_seq}',
      'link_id': linkId,
      'sender_id': sender,
      'kind': 'text',
      'body': body,
      'created_at': DateTime.utc(2026, 11, 10, 9, minute).toIso8601String(),
      'read_at': null,
      'reply_to': null,
      'deleted_at': null,
      'hidden_for': <String>[],
    };

Future<http.Response> fakeSupabase(http.Request req) async {
  http.Response json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body), status,
      headers: {'content-type': 'application/json; charset=utf-8'}, request: req);
  final path = req.url.path;
  final wantsObject = (req.headers['Accept'] ?? '').contains('pgrst.object');

  if (path.endsWith('/auth/v1/token')) {
    return json({
      'access_token': 'token-$currentUser',
      'token_type': 'bearer',
      'expires_in': 86400,
      'expires_at': DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000,
      'refresh_token': 'r',
      'user': {
        'id': currentUser,
        'aud': 'authenticated',
        'role': 'authenticated',
        'email': '$currentUser@x.app',
        'app_metadata': {},
        'user_metadata': {},
        'created_at': '2026-01-01T00:00:00Z',
      },
    });
  }
  if (path.endsWith('/rest/v1/messages') && req.method == 'GET') {
    final rows = db.where((r) => r['link_id'] == linkId).toList()
      ..sort((a, b) => (b['created_at'] as String).compareTo(a['created_at'] as String));
    return json(rows);
  }
  if (path.endsWith('/rest/v1/messages') && req.method == 'POST') {
    final body = jsonDecode(req.body);
    final r = Map<String, dynamic>.from(body is List ? body.first : body);
    final saved = {
      ...row(r['sender_id'], r['body'] ?? '', 30),
      ...r,
      'id': 'm${++_seq}',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    db.add(saved);
    return json(wantsObject ? saved : [saved], 201);
  }
  if (path.endsWith('/rpc/delete_message')) {
    final id = jsonDecode(req.body)['p_message_id'];
    final m = db.firstWhere((r) => r['id'] == id);
    if (m['sender_id'] != currentUser) {
      return json({'message': 'You can only delete your own messages', 'code': 'P0001'}, 400);
    }
    m
      ..['deleted_at'] = DateTime.now().toUtc().toIso8601String()
      ..['body'] = null
      ..['reply_to'] = null;
    return http.Response('', 204, request: req);
  }
  if (path.endsWith('/rpc/hide_message')) {
    final id = jsonDecode(req.body)['p_message_id'];
    final m = db.firstWhere((r) => r['id'] == id);
    (m['hidden_for'] as List).add(currentUser);
    return http.Response('', 204, request: req);
  }
  if (path.contains('/rpc/')) return http.Response('', 204, request: req);
  return json(wantsObject ? {} : []);
}

const link = ChatLink(
  linkId: linkId,
  status: 'accepted',
  childId: 'c1',
  childName: 'Ayesha',
  teacherId: teacherId,
  teacherName: 'Ms Khan',
  parentId: parentId,
  parentName: 'Sara Ahmed',
);

Future<void> openChatAs(WidgetTester tester, String user) async {
  currentUser = user;
  await tester.runAsync(() => Supabase.instance.client.auth
      .signInWithPassword(email: '$user@x.app', password: 'x'));
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(MaterialApp(home: ChatRoomScreen(link: link, onBack: () {})));
  await settle(tester);
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> longPress(WidgetTester tester, String text) async {
  // The message itself (15 pt), not a smaller quote of it.
  await tester.longPress(find.byWidgetPredicate(
      (w) => w is Text && w.data == text && w.style?.fontSize == 15));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // The chat screen creates a voice recorder; no plugin exists in tests.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('com.llfbandit.record/messages'),
            (call) async => null);
    // ...and a voice-note player.
    for (final ch in const [
      'xyz.luan/audioplayers',
      'xyz.luan/audioplayers.global',
      'xyz.luan/audioplayers.global/events',
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(ch), (call) async => null);
    }
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://fake',
      anonKey: 'anon',
      httpClient: MockClient(fakeSupabase),
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
  });

  testWidgets('reply and delete work for the parent and show correctly for the teacher',
      (tester) async {
    tester.view.physicalSize = const Size(412 * 2, 900 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    // Voice-note players open per-player plugin channels that don't exist
    // in tests; that has nothing to do with chat, so it is ignored.
    final original = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exception is MissingPluginException) return;
      original?.call(details);
    };
    addTearDown(() => FlutterError.onError = original);

    db
      ..clear()
      ..add(row(teacherId, 'Ayesha did great in phonics today', 1))
      ..add(row(parentId, 'Thank you! Any homework?', 2))
      ..add(row(teacherId, 'Please read one book tonight', 3));

    // ── Parent's side ────────────────────────────────────────────────
    await openChatAs(tester, parentId);
    expect(find.text('Please read one book tonight'), findsOneWidget);

    // Reply to the teacher's message.
    await longPress(tester, 'Please read one book tonight');
    expect(find.text('Reply'), findsOneWidget);
    expect(find.text('Delete for me'), findsOneWidget);
    expect(find.text('Delete for everyone'), findsNothing); // not the parent's message
    await tester.tap(find.text('Reply'));
    await tester.pumpAndSettle();
    expect(find.text('Replying to Ms Khan'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Sure, we will read tonight');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send));
    await settle(tester);

    final reply = db.last;
    expect(reply['body'], 'Sure, we will read tonight');
    expect(reply['reply_to']['preview'], 'Please read one book tonight');
    expect(reply['reply_to']['sender_id'], teacherId);
    expect(find.text('Replying to Ms Khan'), findsNothing); // bar cleared after sending

    // Delete one of the parent's own messages for everyone.
    await longPress(tester, 'Thank you! Any homework?');
    expect(find.text('Delete for everyone'), findsOneWidget);
    await tester.tap(find.text('Delete for everyone'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(db[1]['deleted_at'], isNotNull);
    expect(db[1]['body'], isNull);
    expect(find.text('You deleted this message'), findsOneWidget);

    // Delete the teacher's first message just for the parent.
    await longPress(tester, 'Ayesha did great in phonics today');
    await tester.tap(find.text('Delete for me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(find.text('Ayesha did great in phonics today'), findsNothing);
    expect(db[0]['hidden_for'], [parentId]);

    // ── Teacher's side, same conversation ───────────────────────────
    await openChatAs(tester, teacherId);
    // "Delete for me" by the parent doesn't hide it for the teacher.
    expect(find.text('Ayesha did great in phonics today'), findsOneWidget);
    // Deleted for everyone shows the placeholder, not the text.
    expect(find.text('This message was deleted'), findsOneWidget);
    expect(find.text('Thank you! Any homework?'), findsNothing);
    // The reply arrives with its quote.
    expect(find.text('Sure, we will read tonight'), findsOneWidget);
    expect(find.text('You'), findsOneWidget); // quote of the teacher's own message
    expect(find.text('Please read one book tonight'), findsNWidgets(2)); // original + quote

    // The teacher replies back to the parent's reply.
    await longPress(tester, 'Sure, we will read tonight');
    await tester.tap(find.text('Reply'));
    await tester.pumpAndSettle();
    expect(find.text('Replying to Sara Ahmed'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Great 👍');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send));
    await settle(tester);
    expect(db.last['reply_to']['sender_id'], parentId);

    // The teacher can't delete the parent's message for everyone.
    await longPress(tester, 'Sure, we will read tonight');
    expect(find.text('Delete for everyone'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    // ── Back to the parent: sees the teacher's reply to them ─────────
    await openChatAs(tester, parentId);
    expect(find.text('Great 👍'), findsOneWidget);
    expect(find.text('You'), findsOneWidget); // quote of the parent's own reply
    expect(find.text('Ayesha did great in phonics today'), findsNothing); // still hidden for parent
  });

  test('the server refuses deleting someone else\'s message for everyone', () async {
    currentUser = teacherId;
    await Supabase.instance.client.auth.signInWithPassword(email: 't@x.app', password: 'x');
    db
      ..clear()
      ..add(row(parentId, 'parent message', 1));
    final m = LinkMessage.fromJson(db.first);
    await expectLater(MessagingService.deleteForEveryone(m), throwsA(isA<Exception>()));
    expect(db.first['deleted_at'], isNull);
  });
}
