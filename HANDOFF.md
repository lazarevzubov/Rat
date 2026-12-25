# Rat — Current handoff

Updated December 22, 2026. Read [AGENTS.md](AGENTS.md) for working agreements and [ROADMAP.md](ROADMAP.md) for the
single ordered backlog.

## Current checkpoint

- Preserve the local `DEVELOPMENT_TEAM` changes in the two app build configurations and keep them out of commits. Check
  `git status` before relying on this snapshot.
- Numeric fields expose native editable accessibility elements with labels and values, including the suggested weight
  for percentages. Preserve the verified VoiceOver and keyboard behavior when changing these fields.
- `ROADMAP.md` describes current behavior and ranks remaining work at Q4–Q17. New implementation plans and pending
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

Review Q4 in `ROADMAP.md` and choose how to display reminders across program days. Each logged exercise has one manual
“Increase Next Time” switch. The header still looks only at the program's most recent workout, so a Pull day can hide a
reminder from Push. Saving only completed sets remains settled for the later completion task.

D1, the ignored-navigation-tap device retest, can accompany relevant UI verification without blocking unrelated
work. A confirmed navigation failure needs its own scope and impact/effort assessment.

## Verification limits

Physical-device checks require usable signing profiles for the app and test targets. Follow `AGENTS.md` for scoped
verification; simulator results do not establish on-device behavior or migration safety.

## Persistence

`ModelContainerFactory` propagates container-creation failures without deleting store files, and the app offers a
startup retry screen. A schema change must prove that existing programs and workout history survive; a successful app
launch alone cannot prove it. Follow the [on-disk upgrade checks](ROADMAP.md#on-disk-upgrade-checks).

The [migration probe](Verification/DayIdentityMigration/verify.sh) takes a baseline with per-set reminder flags and a
dedicated simulator UDID. It checks upgrades with and without a recorded day UUID. It installs both builds under the Rat
bundle ID and leaves uniquely named probe stores on that simulator. Use a simulator without data you need to preserve.
