# Developer Workspace (PT-style)

This directory is the local scratchpad for **Harmony Music**, following the
`North-Abyss/PT` template convention (`workspace/{archive,docs,repos,tmp,audit}`).
Only this README and the `.gitkeep` placeholders are tracked; all working notes,
plans and research files are intentionally git-ignored (see `.gitignore`).

## Layout

| Path | Purpose |
| --- | --- |
| `docs/PLAN.md` | Approved architecture/implementation plan (source of truth for sessions) |
| `docs/CHANGELOG.md` | Rolling record of **every** change made, with rationale and verification |
| `docs/RESEARCH.md` | Context7 / web research notes (lyrics & translation providers) |
| `archive/` | Old plans and superseded notes |
| `repos/` | Local reference clones (e.g. upstream projects) |
| `tmp/` | Throwaway scripts and probes — never place these in app source |
| `audit/` | Generated audit reports |

## Rules

1. Record a short entry in `docs/CHANGELOG.md` **before and after** each change
   (Goal, Files, Rationale, Verification, Follow-ups).
2. Do not put throwaway scripts or logs in `lib/`, `android/`, `linux/`, etc.
3. Keep `docs/PLAN.md` current; move completed sections to `archive/` only after
   the related verification passes.
