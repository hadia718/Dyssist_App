import 'supabase_client.dart';

class AdminService {
  static List<Map<String, dynamic>> _rows(dynamic res) =>
      (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  static Future<bool> isAdmin() async {
    final res = await supabase.rpc('is_admin');
    return res == true;
  }

  static Future<List<Map<String, dynamic>>> listProfiles() async {
    return _rows(await supabase.rpc('admin_list_users'));
  }

  static Future<List<Map<String, dynamic>>> listChildren() async {
    final res = await supabase
        .from('children')
        .select('id, parent_id, teacher_id, name, age, grade, created_at')
        .order('created_at', ascending: false);
    return _rows(res);
  }

  static Future<List<Map<String, dynamic>>> childStats() async {
    return _rows(await supabase.rpc('admin_child_stats'));
  }

  static Future<List<Map<String, dynamic>>> childFlags() async {
    return _rows(await supabase.rpc('admin_child_flags'));
  }

  static Future<Map<String, dynamic>> overview({int days = 7}) async {
    final res = await supabase.rpc('admin_overview', params: {'p_days': days});
    return Map<String, dynamic>.from(res as Map);
  }

  /// Full name of the logged-in user (own profile only).
  static Future<String> myName() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return '';
    final res = await supabase
        .from('profiles')
        .select('full_name')
        .eq('id', uid)
        .maybeSingle();
    return ((res?['full_name']) as String?)?.trim() ?? '';
  }

  /// Aggregated learning data for the "Learning Insights" tab (admin only).
  static Future<Map<String, dynamic>> learningInsights({int days = 30}) async {
    final res =
    await supabase.rpc('admin_learning_insights', params: {'p_days': days});
    return Map<String, dynamic>.from(res as Map);
  }
}