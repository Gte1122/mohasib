import 'dart:async';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'app_assets.dart';
import 'sound_service.dart';
import 'ui.dart';

/// A short result card: the Lottie check or cross, the message and the matching sound.
class AppFeedback {
  AppFeedback._();

  static Future<void> success(BuildContext context, String message, {AppSound? sound = AppSound.uploaded}) => _show(context, true, message, sound);
  static Future<void> failure(BuildContext context, String message, {AppSound? sound = AppSound.uploadFailed}) => _show(context, false, message, sound);

  static Future<void> _show(BuildContext context, bool ok, String message, AppSound? sound) async {
    if (sound != null) SoundService.play(sound);
    if (!context.mounted) return;
    // closes by itself, so it never blocks the next step
    final timer = Timer(const Duration(milliseconds: 2200), () {
      if (context.mounted && Navigator.of(context, rootNavigator: true).canPop()) Navigator.of(context, rootNavigator: true).pop();
    });
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (c) => AlertDialog(
        backgroundColor: C.bg,
        surfaceTintColor: C.bg,
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 120,
            height: 120,
            // lottie ignores the expressions inside these two files; the shapes and keyframes still play
            child: Lottie.asset(ok ? AppAssets.successAnim : AppAssets.failAnim, repeat: false, errorBuilder: (_, __, ___) => Icon(ok ? Icons.check_circle : Icons.cancel, size: 90, color: ok ? Colors.green : C.red)),
          ),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
        ]),
      ),
    );
    timer.cancel();
  }
}
