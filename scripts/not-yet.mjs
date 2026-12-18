// Placeholder for root scripts whose tooling lands in a later issue (`db:*` with LAM-45,
// `mobile:integration` with LAM-49). Exits 0 so CI steps and muscle memory don't break before
// then.
import { argv, stdout } from 'node:process';
import { pathToFileURL } from 'node:url';

/** The line printed for `pnpm <script>` until `issue` replaces the placeholder. */
export function message(script, issue) {
  return `pnpm ${script} is not available yet — it arrives with ${issue}.\n`;
}

if (argv[1] !== undefined && import.meta.url === pathToFileURL(argv[1]).href) {
  const [, , script = 'this script', issue = 'a later issue'] = argv;
  stdout.write(message(script, issue));
}
