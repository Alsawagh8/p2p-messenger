import 'package:flutter/services.dart';

class CallNativeBridge {
  CallNativeBridge._();
  static const MethodChannel _ch = MethodChannel('p2p_direct/native');

  static Future<void> startRingtone() async {
    try {
      await _ch.invokeMethod('startSystemRingtone');
    } catch (_) {}
  }

  static Future<void> stopRingtone() async {
    try {
      await _ch.invokeMethod('stopSystemRingtone');
    } catch (_) {}
  }

  static Future<void> playWaitingBeep() async {
    try {
      await _ch.invokeMethod('playChatBeep', {'isSend': false});
    } catch (_) {}
  }

  static Future<void> setLockScreenMode({
    required bool enabled,
    required bool wasOutside,
  }) async {
    try {
      await _ch.invokeMethod('setCallScreenLockMode', {
        'enabled': enabled,
        'wasOutside': wasOutside,
      });
    } catch (_) {}
  }

  static Future<void> syncState({
    required bool ringing,
    required bool lockScreen,
    required bool wasOutside,
  }) async {
    if (ringing) {
      await startRingtone();
    } else {
      await stopRingtone();
    }
    await setLockScreenMode(enabled: lockScreen, wasOutside: wasOutside);
  }
}
