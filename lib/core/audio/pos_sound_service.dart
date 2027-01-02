import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:hustle_pos/core/database/app_database.dart';
import 'package:path/path.dart' as p;

/// Available add-to-cart sound options for the POS terminal.
enum PosCartSound {
  scannerBeep(
    id: 'scanner_beep',
    label: 'POS Scanner Beep',
    assetPath: 'sounds/cart_beep.wav',
  ),
  customBeep(
    id: 'custom_beep',
    label: 'Cash Register Beep',
    assetPath: 'sounds/custom_beep.wav',
  ),
  off(
    id: 'off',
    label: 'Sound Off',
    assetPath: null,
  );

  const PosCartSound({
    required this.id,
    required this.label,
    required this.assetPath,
  });

  final String id;
  final String label;
  final String? assetPath;

  static PosCartSound fromId(String? id) {
    return PosCartSound.values.firstWhere(
      (s) => s.id == id,
      orElse: () => PosCartSound.scannerBeep,
    );
  }
}

/// Plays low-latency POS feedback sounds (e.g. add-to-cart beep) and
/// persists the cashier's chosen sound or muted state.
class PosSoundService {
  PosSoundService._();

  static final PosSoundService instance = PosSoundService._();

  final ValueNotifier<PosCartSound> selectedSound =
      ValueNotifier<PosCartSound>(PosCartSound.scannerBeep);
  AudioPlayer? _player;
  bool _loadedPreference = false;
  DateTime? _lastPlayedAt;

  bool get isEnabled => selectedSound.value != PosCartSound.off;

  Future<File?> _prefFile() async {
    if (kIsWeb) return null;
    final dbPath = await AppDatabase.instance.getDatabasePath();
    return File(p.join(p.dirname(dbPath), 'cart_sound_choice.txt'));
  }

  Future<void> ensureLoaded() async {
    if (_loadedPreference) return;
    _loadedPreference = true;
    try {
      final file = await _prefFile();
      if (file != null && await file.exists()) {
        final text = (await file.readAsString()).trim();
        selectedSound.value = PosCartSound.fromId(text);
      }
    } catch (_) {
      // Non-fatal: default to scannerBeep.
    }
  }

  Future<void> selectSound(
    PosCartSound sound, {
    bool preview = true,
  }) async {
    _loadedPreference = true;
    selectedSound.value = sound;
    try {
      final file = await _prefFile();
      if (file != null) {
        await file.parent.create(recursive: true);
        await file.writeAsString(sound.id, flush: true);
      }
    } catch (_) {
      // Non-fatal.
    }
    if (preview && sound != PosCartSound.off) {
      playAddToCart();
    }
  }

  /// Plays the currently selected POS sound when an item is added to cart.
  void playAddToCart() {
    final asset = selectedSound.value.assetPath;
    if (asset == null) return;
    final now = DateTime.now();
    if (_lastPlayedAt != null &&
        now.difference(_lastPlayedAt!).inMilliseconds < 90) {
      return;
    }
    _lastPlayedAt = now;
    unawaited(_playAsset(asset));
  }

  Future<void> _playAsset(String assetPath) async {
    try {
      await ensureLoaded();
      final activeAsset = selectedSound.value.assetPath;
      if (activeAsset == null) return;
      final player = _player ??= AudioPlayer();
      await player.play(
        AssetSource(activeAsset),
        mode: PlayerMode.lowLatency,
      );
    } catch (e) {
      debugPrint('PosSoundService error: $e');
    }
  }
}
