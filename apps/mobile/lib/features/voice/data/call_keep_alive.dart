import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Keeps the call going while the app is in the background. On Android that is a foreground
/// service with a notification (`VoiceCallService`); elsewhere nothing is needed.
class CallKeepAlive {
  const CallKeepAlive();

  static const _channel = MethodChannel('lamma/voice_call');

  bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Shows the ongoing-call notification with [title] and [text].
  Future<void> start({required String title, required String text}) async {
    if (!_android) return;
    try {
      await _channel.invokeMethod<void>('start', {'title': title, 'text': text});
    } on PlatformException {
      // Without the service the call still works while the app is open.
    }
  }

  Future<void> stop() async {
    if (!_android) return;
    try {
      await _channel.invokeMethod<void>('stop');
    } on PlatformException {
      // Nothing to stop.
    }
  }
}

final Provider<CallKeepAlive> callKeepAliveProvider = Provider<CallKeepAlive>(
  (ref) => const CallKeepAlive(),
);
