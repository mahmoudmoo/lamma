/**
 * Conventional Commits, enforced by the Husky commit-msg hook.
 * Scopes are the areas from Engineering Standards §4; `repo` covers root tooling and shared
 * config. Dependabot's `deps` scope is allowed too.
 * @type {import('@commitlint/types').UserConfig}
 */
const config = {
  extends: ['@commitlint/config-conventional'],
  rules: {
    'scope-enum': [
      2,
      'always',
      [
        'api',
        'mobile',
        'engine',
        'db',
        'auth',
        'friends',
        'rooms',
        'game',
        'chat',
        'voice',
        'stickers',
        'ci',
        'deploy',
        'docs',
        'repo',
        'deps',
      ],
    ],
  },
};

export default config;
