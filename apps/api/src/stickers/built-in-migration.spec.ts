import { readFileSync } from 'node:fs';
import { join } from 'node:path';

import { BUILT_IN_PACK_KEY, BUILT_IN_STICKERS } from '@lamma/shared';

const SQL = readFileSync(
  join(__dirname, '../../prisma/migrations/20261218233000_stickers/migration.sql'),
  'utf8',
);

describe('the LAM-65 migration', () => {
  it('seeds the built-in pack', () => {
    expect(SQL).toContain(`'${BUILT_IN_PACK_KEY}'`);
  });

  it.each(BUILT_IN_STICKERS)('seeds $key with its fixed id', ({ id, key }) => {
    const line = SQL.split('\n').find((row) => row.includes(`'${id}'`));
    expect(line).toContain(`'${key}'`);
  });

  it('seeds nothing beyond the shared list', () => {
    expect(SQL.match(/^ {2}\('[0-9a-f-]{36}'/gm)).toHaveLength(BUILT_IN_STICKERS.length);
  });
});
