import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:hustle_pos/core/database/app_database.dart';
import 'package:path/path.dart' as p;

/// Plays low-latency POS feedback sounds (e.g. add-to-cart beep) and
/// persists whether sound effects are enabled on this terminal.
class PosSoundService {
  PosSoundService._();

  static final PosSoundService instance = PosSoundService._();
  static const String _beepAsset = 'sounds/cart_beep.wav';

  final ValueNotifier<bool> enabled = ValueNotifier<bool>(true);
  AudioPlayer? _player;
  bool _loadedPreference = false;

  Future<File?> _prefFile() async {
    if (kIsWeb) return null;
    final dbPath = await AppDatabase.instance.getDatabasePath();
    return File(p.join(p.dirname(dbPath), 'cart_sound_enabled.txt'));
  }

  Future<void> ensureLoaded() async {
    if (_loadedPreference) return;
    _loadedPreference = true;
    try {
      final file = await _prefFile();
      if (file != null && await file.exists()) {
        final text = (await file.readAsString()).trim().toLowerCase();
        enabled.value = text != 'false';
      }
    } catch (_) {
      // Non-fatal: default to true.
    }
  }

  Future<void> setEnabled(bool value) async {
    _loadedPreference = true;
    enabled.value = value;
    try {
      final file = await _prefFile();
      if (file != null) {
        await file.parent.create(recursive: true);
        await file.writeAsString(value ? 'true' : 'false', flush: true);
      }
    } catch (_) {
      // Non-fatal.
    }
  }

  Future<void> toggle() => setEnabled(!enabled.value);

  /// Plays the short POS scanner beep when an item is added to cart.
  void playAddToCart() {
    if (!enabled.value) return;
    unawaited(_playBeep());
  }

  Future<void> _playBeep() async {
    try {
      await ensureLoaded();
      if (!enabled.value) return;
      final player = _player ??= AudioPlayer();
      await player.setPlayerMode(PlayerMode.lowLatency);
      await player.stop();
      await player.play(AssetSource(_beepAsset));
    } catch (_) {
      // Ignore audio errors on headless/test environments.
    }
  }
}
