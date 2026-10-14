import 'package:flutter/foundation.dart';
import 'supabase_client.dart';

class ChildService extends ChangeNotifier {
  Map<String, dynamic>? _currentChild;

  Map<String, dynamic>? get currentChild => _currentChild;

  void setCurrentChild(Map<String, dynamic> child) {
    _currentChild = child;
    notifyListeners();
  }

  void clearCurrentChild() {
    _currentChild = null;
    notifyListeners();
  }

  /// Restores the real child after a full web/browser refresh.
  ///
  /// `currentChild` normally lives in memory, so a Chrome refresh clears it.
  /// This method repopulates it from Supabase using the signed-in account.
  /// It intentionally never creates/falls back to a dummy child.
  Future<Map<String, dynamic>?> ensureCurrentChild() async {
    if (_currentChild != null) {
      await refreshCurrentChild();
      return _currentChild;
    }

    try {
      final user = supabase.auth.currentUser;
      if (user == null) return null;

      // Parent account: restore the first real child. Multi-child selected-child
      // persistence will be handled in the parent-dashboard phase.
      var data = await supabase
          .from('children')
          .select()
          .eq('parent_id', user.id)
          .order('created_at', ascending: true)
          .limit(1)
          .maybeSingle();

      // Child-auth account fallback, if the installation uses one.
      data ??= await supabase
          .from('children')
          .select()
          .eq('id', user.id)
          .maybeSingle();

      if (data != null) {
        _currentChild = Map<String, dynamic>.from(data);
        notifyListeners();
      }
      return _currentChild;
    } catch (e) {
      debugPrint('Error restoring current child: $e');
      return null;
    }
  }

  Future<void> refreshCurrentChild() async {
    if (_currentChild == null) return;
    try {
      final data = await supabase
          .from('children')
          .select()
          .eq('id', _currentChild!['id'])
          .single();
      _currentChild = Map<String, dynamic>.from(data);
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
          .order('created_at', ascending: true)
          .limit(1)
          .maybeSingle();
      return data == null ? null : Map<String, dynamic>.from(data);
    } catch (e) {
      debugPrint('Error fetching child: $e');
      return null;
    }
  }
}

final childService = ChildService();
