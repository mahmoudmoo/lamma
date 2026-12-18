import { ROOM_CODE_ALPHABET, ROOM_CODE_LENGTH } from '@lamma/shared';

import { RoomCodeGenerator } from './room-code';

describe('RoomCodeGenerator', () => {
  it('uses an alphabet without look-alike characters', () => {
    expect(ROOM_CODE_ALPHABET).toBe('ABCDEFGHJKMNPQRSTUVWXYZ23456789');
  });

  it('makes six-character codes from the unambiguous alphabet', () => {
    const generator = new RoomCodeGenerator();
    const codes = Array.from({ length: 200 }, () => generator.next());

    for (const code of codes) {
      expect(code).toHaveLength(ROOM_CODE_LENGTH);
      expect(code).toMatch(/^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]+$/);
    }
    expect(new Set(codes).size).toBeGreaterThan(190);
  });
});
