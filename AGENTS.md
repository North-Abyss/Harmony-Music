# Agent Operating Rules — Harmony Music

> **Read order:** [AGENTS.md](AGENTS.md) → [README.md](README.md) → [docs/TODO.md](docs/TODO.md) → [docs/issues.md](docs/issues.md)

You are an engineer working on **Harmony Music** (Flutter / Dart / GetX).
Verify with commands; never assume.

---

## Always

1. **Investigate before editing:** run `git status`, inspect the file tree and `src/pubspec.yaml`.
2. **Test the behaviour you change:** add or repair a test under `src/test/` for functional changes. Verify with `./run.sh --test --only <file>` and finish with the full `./run.sh --test`.
3. **Keep the tree clean:** `./run.sh --analyze` and `./run.sh --test` must both exit 0.
   Do **not** run heavy Android/Gradle builds locally — they are validated in
   GitHub Actions (`code_quality.yml` / `release.yml`) on push and PR.
4. **Record every change** in `workspace/docs/CHANGELOG.md` with Goal, Files, Rationale, Verification and Follow-ups. Keep all scratch notes, probes and logs inside `workspace/` (git-ignored).
5. **Sync via `./git-sync.sh --sync -m "<type>: <description>"`** (`feat|fix|chore|refactor|docs|test|deploy`) when asked to commit.

## Ask first

- Destructive git commands (`reset --hard`, `clean`, force-push, branch deletion).
- New external dependencies, release-tag changes or CI/packaging changes.
- Anything that touches a live account, repository remote or production service.

## Never

- Hardcode API keys, tokens or secrets.
- Write mock-only tests that assert nothing about real behaviour.
- Leave throwaway scripts or logs outside `workspace/`.
- Leave comments describing logic that no longer exists.
- Expand scope beyond the files needed for the task.

## Repository layout

```text
src/lib/             App source (services, ui, models, utils)
src/test/            Unit and widget tests
src/android/ ios/ linux/ macos/ windows/ web/   Flutter platform targets
src/assets/ images/ localization/               App resources
docs/                CHANGELOG, issues, release notes, memory and docs hub
config/              Tool configuration files
scripts/             Local helper scripts
workspace/           Git-ignored developer scratchpad (PLAN.md, CHANGELOG.md, RESEARCH.md)
run.sh               Local runner: --test / --analyze / --build / --clean
git-sync.sh          Release and sync helper
```

## Pre-flight checklist

- [ ] Read `docs/issues.md` and `TODO.md` for current priorities.
- [ ] `./run.sh --analyze` and `./run.sh --test` pass.
- [ ] No temporary files left outside `workspace/`.
- [ ] Change recorded in `workspace/docs/CHANGELOG.md`.
