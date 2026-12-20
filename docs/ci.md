# CI and branch protection

Every pull request and every push to `main` runs the pipeline below (Engineering Standards §8). All
jobs are required status checks on `main`, so nothing merges unless every gate is green.

## Workflows

| Workflow                                                  | Job           | What it proves                                                                                                                                                                                        | Run locally                                                            |
| --------------------------------------------------------- | ------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------- |
| [`ci.yml`](../.github/workflows/ci.yml)                   | `setup`       | The lockfile installs cleanly; warms the pnpm store cache for the jobs after it                                                                                                                       | `pnpm install --frozen-lockfile`                                       |
|                                                           | `lint`        | ESLint (`--max-warnings=0`, `eslint-plugin-security`), Prettier, en/ar ARB key parity                                                                                                                 | `pnpm lint`                                                            |
|                                                           | `typecheck`   | `tsc --noEmit` in every TS workspace                                                                                                                                                                  | `pnpm typecheck`                                                       |
|                                                           | `unit`        | Jest with coverage gates (engine ≥ 95 % lines, api ≥ 85 % lines / 80 % branches, shared ≥ 90 %) and the repo-script tests; coverage summary in the run + `coverage-node` artifact                     | `pnpm test`                                                            |
|                                                           | `integration` | API + gateway + repository integration tests against a Testcontainers Postgres 16, migrated with `prisma migrate deploy`                                                                              | `pnpm test:integration`                                                |
|                                                           | `mobile`      | `flutter analyze` (zero issues), `dart format` check, `flutter test --coverage` with the 80 % lines gate on `lib/**`, `integration_test` on Chrome against the built API + Postgres                   | `pnpm mobile:analyze`, `:format`, `:test`, `:integration`              |
|                                                           | `build`       | Production builds of shared, engine and api; Flutter web; the release APK (debug-signed), its permissions checked against `apps/mobile/android/permissions.txt`, uploaded as the `lamma-apk` artifact | `pnpm build && pnpm mobile:build:web && pnpm mobile:build:apk:release` |
|                                                           | `security`    | `pnpm audit --audit-level=high` and a gitleaks secret scan of the commits the PR or push adds                                                                                                         | `pnpm audit --audit-level=high`                                        |
| [`codeql.yml`](../.github/workflows/codeql.yml)           | `codeql`      | CodeQL `security-extended` queries on JS/TS (also weekly, Monday 03:27 UTC)                                                                                                                           | —                                                                      |
| [`pr-title.yml`](../.github/workflows/pr-title.yml)       | `pr-title`    | The PR title is a Conventional Commit with an allowed scope and ends with `[LAM-n]` (squash merges use it as the commit on `main`)                                                                    | —                                                                      |
| [`secret-scan.yml`](../.github/workflows/secret-scan.yml) | `gitleaks`    | gitleaks over every commit in the history; weekly (Monday 03:00 UTC) or by hand, not a PR check                                                                                                       | —                                                                      |

Shared setup lives in two composite actions:
[`setup-workspace`](../.github/actions/setup-workspace/action.yml) (pnpm + Node from `.nvmrc`, pnpm
store and Turborepo caches, `pnpm install --frozen-lockfile`) and
[`setup-flutter`](../.github/actions/setup-flutter/action.yml) (the Flutter SDK pinned by
`environment.flutter` in `apps/mobile/pubspec.yaml`, SDK + pub caches,
`flutter pub get --enforce-lockfile`). Bumping Flutter = bumping that one line.

Everything CI runs is a root `pnpm` script, so reproducing a red job locally is running the command
in the last column. The full pre-push list is in [CLAUDE.md](../CLAUDE.md#before-every-commit).

### Hardening

- **Least privilege:** every workflow defaults to `contents: read`; only `security`
  (`pull-requests: read`, for gitleaks) and `codeql` (`security-events: write`) widen it, per job.
- **Pinned actions:** third-party actions are pinned by full commit SHA with the tag in a comment.
  Dependabot (`github-actions` ecosystem) bumps both.
- **Concurrency:** a new push to a PR cancels its outdated run; runs on `main` are never cancelled.
- **No secrets in PR CI:** fork and Dependabot runs get a read-only token; tests use
  `VOICE_PROVIDER=fake` and `STORAGE_PROVIDER=fake`.

### Dependabot

[`dependabot.yml`](../.github/dependabot.yml) checks npm (root lockfile), pub (`apps/mobile`) and
GitHub Actions weekly. Minor and patch bumps are grouped into one PR per ecosystem; majors arrive as
separate PRs and are reviewed by hand. Commits use `chore(deps): …`, which commitlint allows.
Dependabot PRs run the same `ci.yml` and `codeql.yml`; `pr-title` lets them through because they
carry the `dependencies` label and have no Linear issue.

## Branch protection on `main`

Applied with the GitHub REST API (`gh` authenticated as a repo admin):

- A pull request is required (no direct pushes); no approving review is required because the repo
  has a single maintainer, who cannot approve their own PR.
- Required status checks — every CI job, `codeql` and `pr-title` — all reported by the GitHub
  Actions app (`app_id` 15368), so another integration can't satisfy them with a spoofed status.
  `setup` is required too: when it fails, the jobs that need it are _skipped_, and GitHub counts a
  skipped required check as passing.
- The branch must be up to date with `main` before merging (`strict`).
- Linear history, no force pushes, no deletions; enforced for admins as well.
- Squash-only merges are a repository setting (merge commits and rebase merges disabled), applied
  with the second command.

```sh
gh api --method PUT repos/mahmoudmoo/lamma/branches/main/protection --input - <<'EOF'
{
  "required_status_checks": {
    "strict": true,
    "checks": [
      { "context": "setup", "app_id": 15368 },
      { "context": "lint", "app_id": 15368 },
      { "context": "typecheck", "app_id": 15368 },
      { "context": "unit", "app_id": 15368 },
      { "context": "integration", "app_id": 15368 },
      { "context": "mobile", "app_id": 15368 },
      { "context": "build", "app_id": 15368 },
      { "context": "security", "app_id": 15368 },
      { "context": "codeql", "app_id": 15368 },
      { "context": "pr-title", "app_id": 15368 }
    ]
  },
  "enforce_admins": true,
  "required_pull_request_reviews": { "required_approving_review_count": 0 },
  "restrictions": null,
  "required_linear_history": true,
  "allow_force_pushes": false,
  "allow_deletions": false
}
EOF

gh api --method PATCH repos/mahmoudmoo/lamma \
  -F allow_squash_merge=true -F allow_merge_commit=false -F allow_rebase_merge=false \
  -F delete_branch_on_merge=true
```

Check what is active:

```sh
gh api repos/mahmoudmoo/lamma/branches/main/protection \
  --jq '{checks: [.required_status_checks.checks[].context], strict: .required_status_checks.strict,
         pr_required: (.required_pull_request_reviews != null), admins: .enforce_admins.enabled,
         linear: .required_linear_history.enabled, force_push: .allow_force_pushes.enabled,
         deletions: .allow_deletions.enabled}'
gh api repos/mahmoudmoo/lamma --jq '{squash: .allow_squash_merge, merge: .allow_merge_commit, rebase: .allow_rebase_merge}'
```

When a job is added, renamed or removed, update this list in the same PR — a required check that no
workflow reports blocks every merge.
