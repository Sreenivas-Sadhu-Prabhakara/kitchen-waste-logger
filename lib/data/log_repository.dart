import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/model.dart';

/// What opening the stored log found.
class LoadResult {
  const LoadResult.ok(this.log) : damaged = null;
  const LoadResult.damaged(this.damaged) : log = WasteLog.empty;

  final WasteLog log;

  /// The raw stored text when it could not be read. While this is set the
  /// app refuses to write, so the damaged text is never overwritten unless
  /// the kitchen chooses to start again.
  final String? damaged;
}

/// Reads and writes the whole log to the phone's own app storage: one JSON
/// document under one key. There is no server and no sync; nothing in this
/// class opens a socket.
class LogRepository {
  LogRepository(SharedPreferences prefs) : _prefs = prefs;

  /// For a phone that will not hand over storage. The app still runs,
  /// cannot keep anything, and says so.
  LogRepository.unavailable() : _prefs = null;

  static const String storageKey = 'openmsme.kitchenwaste.v1';

  final SharedPreferences? _prefs;

  bool get isPersistent => _prefs != null;

  /// A missing log is a new, empty one. A present but empty, cut-off or
  /// unreadable one is reported as damaged, never opened as empty.
  LoadResult load() {
    final raw = _prefs?.getString(storageKey);
    if (raw == null) return const LoadResult.ok(WasteLog.empty);
    try {
      return LoadResult.ok(WasteLog.fromJson(jsonDecode(raw)));
    } on FormatException {
      return LoadResult.damaged(raw);
    }
  }

  /// Returns false if the platform refused to store it.
  Future<bool> save(WasteLog log) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    try {
      return await prefs.setString(storageKey, jsonEncode(log.toJson()));
    } on Exception {
      return false;
    }
  }

  Future<bool> clear() async => await _prefs?.remove(storageKey) ?? true;
}
