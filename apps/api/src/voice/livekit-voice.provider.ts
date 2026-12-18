import { JwtService } from '@nestjs/jwt';

import { VoiceProvider, type VoiceGrant } from './voice.provider';

/** How long the server waits for LiveKit before giving up on a removal. */
const REMOVE_TIMEOUT_MS = 5000;
/** The admin token used for one server call lives this long. */
const ADMIN_TOKEN_SECONDS = 60;

export interface LiveKitCredentials {
  url: string;
  apiKey: string;
  apiSecret: string;
}

/** LiveKit's server API is HTTP on the same host as the websocket URL. */
function httpOrigin(url: string): string {
  const parsed = new URL(url);
  parsed.protocol = parsed.protocol === 'ws:' ? 'http:' : 'https:';
  return parsed.origin;
}

/**
 * LiveKit Cloud. Tokens are LiveKit access tokens (HS256 JWTs signed with the API secret), made
 * with the JWT library the API already uses rather than LiveKit's SDK. A player's token grants
 * audio only: they can join this one call, publish their microphone and hear the others. No
 * camera, no screen share, no data messages, no admin rights.
 */
export class LiveKitVoiceProvider extends VoiceProvider {
  private readonly jwt: JwtService;

  constructor(
    private readonly credentials: LiveKitCredentials,
    private readonly fetchImpl: typeof fetch = fetch,
    private readonly now: () => number = Date.now,
  ) {
    super();
    this.jwt = new JwtService({
      secret: credentials.apiSecret,
      signOptions: { algorithm: 'HS256' },
    });
  }

  async issueToken({ roomName, identity, ttlSeconds }: VoiceGrant) {
    const { token, exp } = await this.sign(identity, ttlSeconds, {
      room: roomName,
      roomJoin: true,
      canPublish: true,
      canSubscribe: true,
      canPublishData: false,
      canPublishSources: ['microphone'],
    });
    return { url: this.credentials.url, token, expiresAt: new Date(exp * 1000) };
  }

  /**
   * LiveKit's `RoomService.RemoveParticipant`. A player who already left answers `not_found`,
   * which is the outcome we wanted.
   *
   * @throws Error when LiveKit answers anything else or doesn't answer in time.
   */
  async removeParticipant(roomName: string, identity: string): Promise<void> {
    const { token } = await this.sign('lamma-api', ADMIN_TOKEN_SECONDS, {
      room: roomName,
      roomAdmin: true,
    });
    const res = await this.fetchImpl(
      `${httpOrigin(this.credentials.url)}/twirp/livekit.RoomService/RemoveParticipant`,
      {
        method: 'POST',
        headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
        body: JSON.stringify({ room: roomName, identity }),
        signal: AbortSignal.timeout(REMOVE_TIMEOUT_MS),
      },
    );
    if (res.ok || res.status === 404) {
      return;
    }
    throw new Error(`LiveKit refused to remove a participant (HTTP ${String(res.status)})`);
  }

  private async sign(identity: string, ttlSeconds: number, video: Record<string, unknown>) {
    const now = Math.floor(this.now() / 1000);
    const exp = now + ttlSeconds;
    const token = await this.jwt.signAsync({
      iss: this.credentials.apiKey,
      sub: identity,
      jti: identity,
      iat: now,
      nbf: now,
      exp,
      video,
    });
    return { token, exp };
  }
}
