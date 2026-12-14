import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../shop/data/product_model.dart';

/// Persists saved wishlist products locally in Hive (`settings_box`)
/// and keeps them synced with live catalog updates.
class WishlistController extends ChangeNotifier {
  WishlistController._() {
    _loadFromStorage();
  }

  static final WishlistController instance = WishlistController._();

  static const String _boxName = 'settings_box';
  static const String _storageKey = 'wishlist_items';

  final List<ProductModel> _items = [];
  List<ProductModel> get items => List.unmodifiable(_items);

  bool isSaved(String productId) => _items.any((p) => p.id == productId);

  void _loadFromStorage() {
    try {
      if (!Hive.isBoxOpen(_boxName)) return;
      final raw = Hive.box(_boxName).get(_storageKey);
      if (raw is String && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        _items
          ..clear()
          ..addAll(decoded.map((e) => ProductModel.fromJson(Map<String, dynamic>.from(e as Map))));
      }
    } catch (e) {
      debugPrint('[WishlistController] Error loading wishlist: $e');
    }
  }

  Future<void> _saveToStorage() async {
    try {
      if (!Hive.isBoxOpen(_boxName)) return;
      final encoded = jsonEncode(_items.map((e) => e.toJson()).toList());
      await Hive.box(_boxName).put(_storageKey, encoded);
    } catch (e) {
      debugPrint('[WishlistController] Error saving wishlist: $e');
    }
  }

  /// Toggles a product in the wishlist and returns `true` if added, `false` if removed.
  bool toggle(ProductModel product) {
    final existingIdx = _items.indexWhere((p) => p.id == product.id);
    if (existingIdx != -1) {
      _items.removeAt(existingIdx);
      notifyListeners();
      _saveToStorage();
      return false;
    }
    _items.insert(0, product);
    notifyListeners();
    _saveToStorage();
    return true;
  }

  void remove(String productId) {
    _items.removeWhere((p) => p.id == productId);
    notifyListeners();
    _saveToStorage();
  }

  Future<void> clear() async {
    _items.clear();
    notifyListeners();
    try {
      if (Hive.isBoxOpen(_boxName)) {
        await Hive.box(_boxName).delete(_storageKey);
      }
    } catch (e) {
      debugPrint('[WishlistController] Error clearing wishlist: $e');
    }
  }

  /// Refreshes saved products with latest price/stock/availability from live catalog.
  void syncWithCatalog(List<ProductModel> liveProducts) {
    if (_items.isEmpty || liveProducts.isEmpty) return;
    final byId = {for (final p in liveProducts) p.id: p};
    bool changed = false;
    for (int i = 0; i < _items.length; i++) {
      final live = byId[_items[i].id];
      if (live != null) {
        _items[i] = live;
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
      _saveToStorage();
    }
  }
}
