import { AVATAR_MAX_BYTES, AvatarUploadResultSchema } from './avatar';

describe('avatar contract', () => {
  it('caps uploads at 2 MB', () => {
    expect(AVATAR_MAX_BYTES).toBe(2_097_152);
  });

  it('accepts an absolute URL and rejects anything else', () => {
    expect(AvatarUploadResultSchema.parse({ avatarUrl: 'https://cdn.example/a.webp' })).toEqual({
      avatarUrl: 'https://cdn.example/a.webp',
    });
    expect(AvatarUploadResultSchema.safeParse({ avatarUrl: 'a.webp' }).success).toBe(false);
  });
});
