import { randomInt } from 'node:crypto';

import { Injectable } from '@nestjs/common';

import { ROOM_CODE_ALPHABET, ROOM_CODE_LENGTH } from '@lamma/shared';

/**
 * Makes room codes. A code is the only thing a stranger needs to join a lobby, so it comes from a
 * cryptographic random source: 31^6 (about 887 million) codes can't be guessed in practice.
 */
@Injectable()
export class RoomCodeGenerator {
  next(): string {
    let code = '';
    for (let i = 0; i < ROOM_CODE_LENGTH; i += 1) {
      code += ROOM_CODE_ALPHABET.charAt(randomInt(ROOM_CODE_ALPHABET.length));
    }
    return code;
  }
}
