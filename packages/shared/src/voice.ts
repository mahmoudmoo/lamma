import { z } from 'zod';

/** A voice token lasts this long (Standards §10: 1 h); the app asks for a new one to rejoin. */
export const VOICE_TOKEN_TTL_SECONDS = 3600;

/** The voice call of a Lamma room: one LiveKit room per Lamma room. */
export function voiceRoomName(roomId: string): string {
  return `lamma-${roomId}`;
}

/**
 * `POST /rooms/:id/voice-token`: what the app needs to join the room's call. The token lets this
 * player publish their microphone and hear the others in this one call, and nothing else.
 */
export const VoiceTokenSchema = z.object({
  /** The LiveKit server, `wss://…`. */
  url: z.string().min(1),
  token: z.string().min(1),
  roomName: z.string().min(1),
  expiresAt: z.iso.datetime(),
});
export type VoiceToken = z.infer<typeof VoiceTokenSchema>;
