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
  static Future<void> scan() => play(AppSound.scan);
  static Future<void> downloaded() => play(AppSound.downloaded);
  static Future<void> downloadFailed() => play(AppSound.downloadFailed);
  static Future<void> uploaded() => play(AppSound.uploaded);
  static Future<void> uploadFailed() => play(AppSound.uploadFailed);

  /// An action was refused without being an error: no permission, wrong code.
  static Future<void> softBlock() => play(AppSound.softBlock);
}
