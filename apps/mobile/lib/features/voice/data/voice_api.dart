import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/features/voice/domain/voice_models.dart';

/// The room's voice call (LAM-64): a short-lived pass for its seated players only.
class VoiceApi {
  VoiceApi(this._client);

  final ApiClient _client;

  /// A pass to the call of [roomId]. 404 for anyone not seated there.
  Future<VoiceToken> token(String roomId) => _client.post(
    '/rooms/${Uri.encodeComponent(roomId)}/voice-token',
    decode: VoiceToken.fromJson,
  );
}

final voiceApiProvider = Provider<VoiceApi>((ref) => VoiceApi(ref.watch(apiClientProvider)));
