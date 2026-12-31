import 'package:flutter/foundation.dart';

class BoatFocusController extends ChangeNotifier {
  String? _selectedMmsi;
  String? _followingMmsi;
  int _requestRevision = 0;

  String? get selectedMmsi => _selectedMmsi;
  String? get followingMmsi => _followingMmsi;
  int get requestRevision => _requestRevision;

  void focus(String mmsi, {bool follow = true}) {
    _selectedMmsi = mmsi;
    _followingMmsi = follow ? mmsi : null;
    _requestRevision++;
    notifyListeners();
  }

  void releaseFollow() {
    if (_followingMmsi == null) return;
    _followingMmsi = null;
    notifyListeners();
  }

  void clear() {
    if (_selectedMmsi == null && _followingMmsi == null) return;
    _selectedMmsi = null;
    _followingMmsi = null;
    notifyListeners();
  }

  void mirrorFromMap({required String? selected, required String? following}) {
    if (_selectedMmsi == selected && _followingMmsi == following) return;
    _selectedMmsi = selected;
    _followingMmsi = following;
    notifyListeners();
  }
}
