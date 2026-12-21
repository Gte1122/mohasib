import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'app_assets.dart';
import 'prefs.dart';

/// The app events that have a sound.
enum AppSound { scan, downloaded, downloadFailed, uploaded, uploadFailed, softBlock }

/// One place that plays the sound pack. Screens call `SoundService.scan()` and the like,
/// never an audio player of their own. A failure to play is never shown to the person.
class SoundService {
  SoundService._();

  // created on first use, so tests and platforms without audio never touch the plugin
  static AudioPlayer? _player;

  /// Sound files are listed in [AppAssets]; AssetSource wants the path without «assets/».
  static const _files = {
    AppSound.scan: AppAssets.beep,
    AppSound.downloaded: AppAssets.downloaded,
    AppSound.downloadFailed: AppAssets.downloadFail,
    AppSound.uploaded: AppAssets.uploaded,
    AppSound.uploadFailed: AppAssets.uploadFail,
    AppSound.softBlock: AppAssets.errorSoftBlock,
  };

  static bool get muted => Prefs.b('soundMuted');
  static Future<void> setMuted(bool v) => Prefs.setB('soundMuted', v);

  // preloaded low-latency players, used in turn, so fast entry never waits for a load
  static final List<AudioPlayer> _beeps = [];
  static int _next = 0;

  /// Call once at start-up.
  static Future<void> warmUp() async {
    try {
      for (var i = 0; i < 4; i++) {
        final p = AudioPlayer();
        await p.setPlayerMode(PlayerMode.lowLatency);
        await p.setAudioContext(AudioContext(android: const AudioContextAndroid(audioFocus: AndroidAudioFocus.none)));
        await p.setReleaseMode(ReleaseMode.stop);
        await p.setSource(AssetSource(AppAssets.beep.replaceFirst('assets/', '')));
        _beeps.add(p);
      }
    } catch (e) {
      debugPrint('SoundService: warm-up failed: $e');
    }
  }

  static Future<void> _beep() async {
    final p = _beeps[_next++ % _beeps.length];
    try {
      await p.stop();
      await p.resume();
    } catch (e) {
      debugPrint('SoundService: beep failed: $e');
    }
  }

  static Future<void> play(AppSound sound) async {
    if (muted) return;
    try {
      final p = _player ??= AudioPlayer()..setReleaseMode(ReleaseMode.stop);
      await p.stop();
      await p.play(AssetSource(_files[sound]!.replaceFirst('assets/', '')));
    } catch (e) {
      debugPrint('SoundService: $sound could not be played: $e');
      // the scan beep must still be heard when the pack is unavailable
      if (sound == AppSound.scan) {
        try {
          await SystemSound.play(SystemSoundType.click);
        } catch (_) {}
      }
    }
  }

  /// A barcode was read, or an item was added to an invoice.
  static Future<void> scan() => muted || _beeps.isEmpty ? play(AppSound.scan) : _beep();
  static Future<void> downloaded() => play(AppSound.downloaded);
  static Future<void> downloadFailed() => play(AppSound.downloadFailed);
  static Future<void> uploaded() => play(AppSound.uploaded);
  static Future<void> uploadFailed() => play(AppSound.uploadFailed);

  /// An action was refused without being an error: no permission, wrong code.
  static Future<void> softBlock() => play(AppSound.softBlock);
}
