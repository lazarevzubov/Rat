# Rat — Current handoff

Updated December 15, 2026. Read [AGENTS.md](AGENTS.md) for working agreements and [ROADMAP.md](ROADMAP.md) for the
single ordered backlog.

## Current checkpoint

- Preserve the local `DEVELOPMENT_TEAM` changes in the two app build configurations and keep them out of commits. Check
  `git status` before relying on this snapshot.
- Numeric fields expose native editable accessibility elements with labels and values, including the suggested weight
  for percentages. Preserve the verified VoiceOver and keyboard behavior when changing these fields.
- `ROADMAP.md` describes current behavior and ranks remaining work at Q2–Q17. Other implementation plans and
  outstanding product decisions need approval.
- Program edits autosave after 500 ms. Editors created by the same program list share the latest in-memory snapshot;
  leaving an editor flushes pending edits, and deletion waits for in-flight saves and blocks later saves for that ID.
- Container creation failures preserve the store and lead to a startup error screen with a retry action. The app does
  not delete or replace unreadable store files.

## Resume from here

The active PR unit-test ruleset on `main` requires pull requests to pass the up-to-date `Unit tests` check from GitHub
Actions. It has no bypass actors and requires no review approvals.

Review the proposed Q2/R4 plan in `ROADMAP.md` for stable day identity and fallback behavior. Obtain approval before
implementing it. Saving only completed sets remains settled for the later completion-tracking task.

D1, the ignored-navigation-tap device retest, can accompany relevant UI verification without blocking unrelated
work. A confirmed navigation failure needs its own scope and impact/effort assessment.

## Verification limits

Physical-device checks require usable signing profiles for the app and test targets. Follow `AGENTS.md` for scoped
verification; simulator results do not establish on-device behavior or migration safety.

## Persistence

`ModelContainerFactory` propagates container-creation failures without deleting store files, and the app offers a
startup retry screen. A schema change must prove that existing programs and workout history survive; a successful app
launch alone cannot prove it. Task 1 describes the required on-disk upgrade checks.
