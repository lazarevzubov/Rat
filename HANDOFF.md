# Rat — Current handoff

Updated December 18, 2026. Read [AGENTS.md](AGENTS.md) for working agreements and [ROADMAP.md](ROADMAP.md) for the
single ordered backlog.

## Current checkpoint

- Preserve the local `DEVELOPMENT_TEAM` changes in the two app build configurations and keep them out of commits. Check
  `git status` before relying on this snapshot.
- Numeric fields expose native editable accessibility elements with labels and values, including the suggested weight
  for percentages. Preserve the verified VoiceOver and keyboard behavior when changing these fields.
- `ROADMAP.md` describes current behavior and ranks remaining work at Q3–Q17. Other implementation plans and outstanding
  product decisions need approval.
- New workout sessions retain the day template's UUID. Deleted days use the recorded position modulo the current day
  count, and older sessions without a UUID use position-based cycling.
- Program edits autosave after 500 ms. Editors created by the same program list share the latest in-memory snapshot;
  leaving an editor flushes pending edits, and deletion waits for in-flight saves and blocks later saves for that ID.
- Container creation failures preserve the store and lead to a startup error screen with a retry action. The app does
  not delete or replace unreadable store files.

## Resume from here

The active PR unit-test ruleset on `main` requires pull requests to pass the up-to-date `Unit tests` check from GitHub
Actions. It has no bypass actors and requires no review approvals.

Review the proposed Q3 exercise-level reminder plan in `ROADMAP.md`. Resolve the existing-flag migration choice and the
proposed split with the reminder-display task before implementing it. Saving only completed sets remains settled for the
later completion-tracking task.

D1, the ignored-navigation-tap device retest, can accompany relevant UI verification without blocking unrelated
work. A confirmed navigation failure needs its own scope and impact/effort assessment.

## Verification limits

Physical-device checks require usable signing profiles for the app and test targets. Follow `AGENTS.md` for scoped
verification; simulator results do not establish on-device behavior or migration safety.

## Persistence

`ModelContainerFactory` propagates container-creation failures without deleting store files, and the app offers a
startup retry screen. A schema change must prove that existing programs and workout history survive; a successful app
launch alone cannot prove it. Task 1 describes the required on-disk upgrade checks.

The [day identity migration probe](Verification/DayIdentityMigration/verify.sh) takes the pre-change commit and a
dedicated simulator UDID. It installs both builds under the Rat bundle ID and leaves uniquely named probe stores on that
simulator. Use a simulator without data you need to preserve.
