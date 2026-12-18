/**
 * Runs on staged files before every commit. ESLint runs from each workspace
 * root so it picks up that workspace's flat config.
 * @type {import('lint-staged').Configuration}
 */
const workspaces = ['apps/api', 'packages/shared', 'packages/engine'];

const quote = (files) => files.map((f) => `"${f}"`).join(' ');
/** Prettier ignores the Flutter app (dart format owns it, from LAM-43). */
const isMobile = (file) => file.replaceAll('\\', '/').includes('/apps/mobile/');

const config = {
  '*': (files) => {
    const rest = files.filter((f) => !isMobile(f));
    return rest.length > 0 ? `prettier --write --ignore-unknown ${quote(rest)}` : [];
  },
};

for (const ws of workspaces) {
  config[`${ws}/**/*.ts`] = (files) =>
    `pnpm --dir ${ws} exec eslint --max-warnings=0 --fix ${quote(files)}`;
}

export default config;
