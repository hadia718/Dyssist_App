import 'auth_service.dart';
import 'supabase_client.dart';

class ParentProfileData {
  final String name;
  final String email;
  final String phone;
  final String gender;
  final DateTime? dateOfBirth;
  final String? avatar;
  final bool darkMode;

  const ParentProfileData({
    required this.name,
    required this.email,
    required this.phone,
    required this.gender,
    required this.dateOfBirth,
    required this.avatar,
    required this.darkMode,
  });
}

class ParentProfileService {
  ParentProfileService._();

  static Future<ParentProfileData?> load() async {
    final user = authService.currentUser;
    if (user == null) return null;
    final row = await supabase.from('profiles').select('full_name, avatar, settings').eq('id', user.id).maybeSingle();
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
