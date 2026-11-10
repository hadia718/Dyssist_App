import 'dart:typed_data';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;
import 'auth_service.dart';
import 'supabase_client.dart';

class ParentProfileData {
  final String name;
  final String email;
  final String phone;
  final String gender;
  final DateTime? dateOfBirth;
  final String? avatar;
  final String? avatarUrl;
  final bool darkMode;

  const ParentProfileData({
    required this.name,
    required this.email,
    required this.phone,
    required this.gender,
    required this.dateOfBirth,
    required this.avatar,
    this.avatarUrl,
    required this.darkMode,
  });
}

class ParentProfileService {
  ParentProfileService._();

  /// Live parent photo URL. The dashboard header listens to this.
  static final ValueNotifier<String?> avatarUrl = ValueNotifier<String?>(null);
  static final ValueNotifier<String> displayName = ValueNotifier<String>('');

  static Future<String> uploadAvatar(
      Uint8List bytes, {
        required String ext,
        required String mime,
      }) async {
    final user = authService.currentUser;
    if (user == null) throw StateError('Not signed in');
    final path = 'parents/${user.id}/avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await supabase.storage.from('avatars').uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: mime, upsert: true),
    );
    final url = supabase.storage.from('avatars').getPublicUrl(path);
    await supabase.from('profiles').update({'avatar_url': url}).eq('id', user.id);
    avatarUrl.value = url;
    return url;
  }

  static Future<ParentProfileData?> load() async {
    final user = authService.currentUser;
    if (user == null) return null;
    final row = await supabase.from('profiles').select('full_name, avatar, avatar_url, settings').eq('id', user.id).maybeSingle();
    avatarUrl.value = row?['avatar_url']?.toString();
    final dbName = row?['full_name']?.toString().trim() ?? '';
    displayName.value = dbName.isNotEmpty
        ? dbName
        : (user.userMetadata?['full_name']?.toString() ?? '');
    final settings = row?['settings'] is Map ? Map<String, dynamic>.from(row!['settings']) : <String, dynamic>{};
    final personal = settings['personal'] is Map ? Map<String, dynamic>.from(settings['personal']) : <String, dynamic>{};
    final appearance = settings['appearance'] is Map ? Map<String, dynamic>.from(settings['appearance']) : <String, dynamic>{};
    return ParentProfileData(
      name: row?['full_name']?.toString() ?? user.userMetadata?['full_name']?.toString() ?? '',
      email: user.email ?? '',
      phone: personal['phone']?.toString() ?? '',
      gender: personal['gender']?.toString() ?? 'prefer-not-to-say',
      dateOfBirth: DateTime.tryParse(personal['date_of_birth']?.toString() ?? ''),
      avatar: row?['avatar']?.toString(),
      avatarUrl: row?['avatar_url']?.toString(),
      darkMode: appearance['dark_mode'] == true,
    );
  }

  static Future<void> savePersonal({
    required String fullName,
    required String phone,
    required String gender,
    required DateTime dateOfBirth,
  }) async {
    final user = authService.currentUser;
    if (user == null) throw StateError('Not signed in');
    final row = await supabase.from('profiles').select('settings').eq('id', user.id).maybeSingle();
    final settings = row?['settings'] is Map ? Map<String, dynamic>.from(row!['settings']) : <String, dynamic>{};
    final personal = settings['personal'] is Map ? Map<String, dynamic>.from(settings['personal']) : <String, dynamic>{};
    personal
      ..['phone'] = phone.trim()
      ..['gender'] = gender
      ..['date_of_birth'] = dateOfBirth.toIso8601String();
    settings['personal'] = personal;
    await supabase.from('profiles').update({'full_name': fullName.trim(), 'settings': settings}).eq('id', user.id);
  }

  static Future<void> saveDarkMode(bool enabled) async {
    final user = authService.currentUser;
    if (user == null) return;
    final row = await supabase.from('profiles').select('settings').eq('id', user.id).maybeSingle();
    final settings = row?['settings'] is Map ? Map<String, dynamic>.from(row!['settings']) : <String, dynamic>{};
    final appearance = settings['appearance'] is Map ? Map<String, dynamic>.from(settings['appearance']) : <String, dynamic>{};
    appearance['dark_mode'] = enabled;
    settings['appearance'] = appearance;
    await supabase.from('profiles').update({'settings': settings}).eq('id', user.id);
  }
  static Future<String?> loadFontFamily() async {
    final user = authService.currentUser;
    if (user == null) return null;
    final row = await supabase.from('profiles').select('settings').eq('id', user.id).maybeSingle();
    final settings = row?['settings'] is Map ? Map<String, dynamic>.from(row!['settings']) : <String, dynamic>{};
    final appearance = settings['appearance'] is Map ? Map<String, dynamic>.from(settings['appearance']) : <String, dynamic>{};
    return appearance['font_family']?.toString();
  }

  static Future<void> saveFontFamily(String fontFamily) async {
    final user = authService.currentUser;
    if (user == null) return;
    final row = await supabase.from('profiles').select('settings').eq('id', user.id).maybeSingle();
    final settings = row?['settings'] is Map ? Map<String, dynamic>.from(row!['settings']) : <String, dynamic>{};
    final appearance = settings['appearance'] is Map ? Map<String, dynamic>.from(settings['appearance']) : <String, dynamic>{};
    appearance['font_family'] = fontFamily;
    settings['appearance'] = appearance;
    await supabase.from('profiles').update({'settings': settings}).eq('id', user.id);
  }

}
