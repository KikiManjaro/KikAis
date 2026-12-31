import 'package:flutter/painting.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract class MiniBoundsStore {
  Future<Rect?> load();
  Future<void> save(Rect rect);
}

class SharedPreferencesMiniBoundsStore implements MiniBoundsStore {
  static const _left = 'miniWindowLeft';
  static const _top = 'miniWindowTop';
  static const _width = 'miniWindowWidth';
  static const _height = 'miniWindowHeight';

  const SharedPreferencesMiniBoundsStore();

  @override
  Future<Rect?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final left = prefs.getDouble(_left);
      final top = prefs.getDouble(_top);
      final width = prefs.getDouble(_width);
      final height = prefs.getDouble(_height);
      if (left == null || top == null || width == null || height == null) {
        return null;
      }
      final rect = Rect.fromLTWH(left, top, width, height);
      return rect.isFinite ? rect : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(Rect rect) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_left, rect.left);
      await prefs.setDouble(_top, rect.top);
      await prefs.setDouble(_width, rect.width);
      await prefs.setDouble(_height, rect.height);
    } catch (_) {
      // Remembering the mini bounds is best-effort.
    }
  }
}
