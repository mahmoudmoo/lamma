/**
 * Demo data written by `pnpm db:seed`. Names and usernames are the ones drawn in the prototype
 * (docs/design/prototype: Profile, Friends), so a seeded database looks like the design.
 */

export interface DemoUser {
  username: string;
  displayName: string;
}

export const DEMO_USERS = [
  { username: 'mahmoud_10', displayName: 'محمود' },
  { username: 'nour.s', displayName: 'نور' },
  { username: 'karim_adel', displayName: 'Karim Adel' },
  { username: 'karma_22', displayName: 'كرمة' },
] as const satisfies readonly DemoUser[];

export type DemoUsername = (typeof DEMO_USERS)[number]['username'];

/** Mahmoud is friends with everyone; Nour and Karim know each other too. */
export const DEMO_FRIENDSHIPS: readonly (readonly [DemoUsername, DemoUsername])[] = [
  ['mahmoud_10', 'nour.s'],
  ['mahmoud_10', 'karim_adel'],
  ['mahmoud_10', 'karma_22'],
  ['nour.s', 'karim_adel'],
];

/** Placeholder for the built-in sticker pack; its stickers arrive with the stickers feature. */
export const BUILT_IN_STICKER_PACK = {
  key: 'classic',
  nameEn: 'Classic',
  nameAr: 'كلاسيك',
  builtIn: true,
} as const;
