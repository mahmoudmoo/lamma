/** What a voice token lets its holder do: join one call as one player. */
export interface VoiceGrant {
  /** The call, `lamma-<roomId>`. */
  roomName: string;
  /** The player's user id; LiveKit shows it as the participant's identity. */
  identity: string;
  ttlSeconds: number;
}

/**
 * The voice service behind the table's call (Standards §2). `LiveKitVoiceProvider` talks to
 * LiveKit Cloud; `FakeVoiceProvider` runs everything locally and in tests.
 */
export abstract class VoiceProvider {
  /** The server the app connects to, a token for exactly this grant, and when it stops working. */
  abstract issueToken(grant: VoiceGrant): Promise<{ url: string; token: string; expiresAt: Date }>;

  /** Drops a player from a call at once; a player who isn't in it is fine. */
  abstract removeParticipant(roomName: string, identity: string): Promise<void>;
}
