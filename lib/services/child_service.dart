import 'package:flutter/foundation.dart';
import 'supabase_client.dart';

class ChildService extends ChangeNotifier {
  Map<String, dynamic>? _currentChild;

  Map<String, dynamic>? get currentChild => _currentChild;

  void setCurrentChild(Map<String, dynamic> child) {
    _currentChild = child;
    notifyListeners();
  }

  Future<void> refreshCurrentChild() async {
    if (_currentChild == null) return;
    try {
      final data = await supabase
          .from('children')
          .select()
          .eq('id', _currentChild!['id'])
          .single();
      _currentChild = data;
      notifyListeners();
    } catch (e) {
      debugPrint('Error refreshing child: $e');
    }
  }

  Future<Map<String, dynamic>?> getChildByParentId(String parentId) async {
    try {
      final data = await supabase
          .from('children')
          .select()
          .eq('parent_id', parentId)
          .maybeSingle();
      return data;
    } catch (e) {
      debugPrint('Error fetching child: $e');
      return null;
    }
  }
}

final childService = ChildService();
