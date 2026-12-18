import { z } from 'zod';

/** Largest avatar upload the API accepts (Standards §10: 2 MB); bigger files get 413. */
export const AVATAR_MAX_BYTES = 2 * 1024 * 1024;

/** Side of the square WebP the API stores, whatever was uploaded. */
export const AVATAR_SIZE_PX = 256;

/**
 * Formats the API accepts (Standards §10), checked by the file's first bytes, never by its name or
 * header. A GIF keeps only its first frame.
 */
export const AVATAR_CONTENT_TYPES = ['image/jpeg', 'image/png', 'image/webp', 'image/gif'] as const;
export type AvatarContentType = (typeof AVATAR_CONTENT_TYPES)[number];

/** The multipart field of `POST /me/avatar`. */
export const AVATAR_FIELD = 'file';

/** `POST /me/avatar` answer: where the new picture lives. */
export const AvatarUploadResultSchema = z.object({ avatarUrl: z.url() });
export type AvatarUploadResult = z.infer<typeof AvatarUploadResultSchema>;
