import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:connectum/core/log/log.dart';
import 'tour_id.dart';

/// Which tours this install has seen: one record for the whole phone, never
/// per account. It is a small JSON file in the app's support directory (not
/// the Keychain, which survives an uninstall, so tours would never replay
/// after a reinstall). The file is read once into memory and written
/// atomically; a missing or corrupt file counts as nothing seen.
///
/// Phones that ran the tours before keep old per-user flags in secure storage
/// (`tour.<userId>.<tourId>.v<version>`, `tour.<userId>.intro.v1`). The first
/// time a user is asked about, their old flags are copied into the device
/// record once; the old keys are left alone.
class TourStore {
  TourStore({
    Future<String?> Function()? readFile,
    Future<void> Function(String text)? writeFile,
    Future<String?> Function(String key)? readLegacy,
  }) : _readFile = readFile ?? _readDisk,
       _writeFile = writeFile ?? _writeDisk,
       _readLegacy = readLegacy ?? _readSecure;

  static const _fileName = 'tour_seen.json';
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  static Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File(p.join(dir.path, _fileName));
  }

  static Future<String?> _readDisk() async {
    final file = await _file();
    return await file.exists() ? file.readAsString() : null;
  }

  /// Written to a temporary file and renamed over the real one.
  static Future<void> _writeDisk(String text) async {
    final file = await _file();
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(text, flush: true);
    await temp.rename(file.path);
  }

  static Future<String?> _readSecure(String key) => _storage.read(key: key);

  final Future<String?> Function() _readFile;
  final Future<void> Function(String text) _writeFile;
  final Future<String?> Function(String key) _readLegacy;

  Future<void>? _loading;
  Future<void>? _saving;
  bool _isIntroSeen = false;
  final _versions = <String, int>{};
  final _migrated = <String>{};

  /// The old per-user keys, read only for the one-time copy.
  static String legacyKeyOf(String userId, TourId id) =>
      'tour.$userId.${id.name}.v${id.version}';

  static String legacyIntroKeyOf(String userId) => 'tour.$userId.intro.v1';

  Future<bool> isIntroSeen(String userId) async {
    await _ready(userId);
    return _isIntroSeen;
  }

  Future<void> markIntroSeen() async {
    await _load();
    _isIntroSeen = true;
    await _save();
  }

  Future<bool> isSeen(String userId, TourId id) async {
    await _ready(userId);
    return _isSeen(id);
  }

  Future<void> markSeen(TourId id) async {
    await _load();
    _versions[id.name] = id.version;
    await _save();
  }

  Future<void> reset(TourId id) async {
    await _load();
    _versions.remove(id.name);
    await _save();
  }

  /// Every tour and the intro, for the whole install.
  Future<void> resetAll() async {
    await _load();
    _versions.clear();
    _isIntroSeen = false;
    await _save();
  }

  bool _isSeen(TourId id) => (_versions[id.name] ?? 0) >= id.version;

  Future<void> _load() => _loading ??= _loadFile();

  Future<void> _loadFile() async {
    try {
      final text = await _readFile();
      if (text == null) return;
      final json = jsonDecode(text);
      if (json is! Map) return;
      _isIntroSeen = json['intro'] == true;
      final tours = json['tours'];
      if (tours is Map) {
        for (final e in tours.entries) {
          final v = e.value;
          if (e.key is String && v is int) _versions[e.key as String] = v;
        }
      }
      final migrated = json['migrated'];
      if (migrated is List) _migrated.addAll(migrated.whereType<String>());
    } catch (e, st) {
      AppLog.e('tour_store', e, st);
      _isIntroSeen = false;
      _versions.clear();
      _migrated.clear();
    }
  }

  Future<void> _ready(String userId) async {
    await _load();
    if (_migrated.contains(userId)) return;
    var isChanged = false;
    try {
      if (!_isIntroSeen && await _readLegacy(legacyIntroKeyOf(userId)) == '1') {
        _isIntroSeen = true;
        isChanged = true;
      }
      for (final id in TourId.values) {
        if (_isSeen(id)) continue;
        if (await _readLegacy(legacyKeyOf(userId, id)) == '1') {
          _versions[id.name] = id.version;
          isChanged = true;
        }
      }
    } catch (e, st) {
      // Not marked as migrated: tried again on the next question.
      AppLog.e('tour_store', e, st);
      if (isChanged) await _save();
      return;
    }
    _migrated.add(userId);
    await _save();
  }

  Future<void> _save() {
    final text = jsonEncode({
      'intro': _isIntroSeen,
      'tours': _versions,
      'migrated': _migrated.toList(),
    });
    return _saving = (_saving ?? Future<void>.value()).then((_) async {
      try {
        await _writeFile(text);
      } catch (e, st) {
        AppLog.e('tour_store', e, st);
      }
    });
  }
}
