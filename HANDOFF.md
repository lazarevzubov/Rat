# Rat — Current handoff

Updated December 30, 2026. Read [AGENTS.md](AGENTS.md) for working agreements and [ROADMAP.md](ROADMAP.md) for the
single ordered backlog.

## Current checkpoint

- Preserve the local `DEVELOPMENT_TEAM` changes in the two app build configurations and keep them out of commits. Check
  `git status` before relying on this snapshot.
- Numeric fields expose native editable accessibility elements with labels and values, including the suggested weight
  for percentages. Preserve the verified VoiceOver and keyboard behavior when changing these fields.
- `ROADMAP.md` ranks the remaining work at Q6–Q17. New implementation plans and pending product decisions need approval.
- Only checked sets enter workout history. Skipped exercises keep their previous reminders. The Save snapshot includes
  proposed changes to reps, warm-up weights, and working maxes. Conflicting weights leave the max unchanged. Save still
  writes only the session, and the program editor saves changes independently.
- New workout sessions retain the day template's UUID. Deleted days use the recorded position modulo the current day
  count, and older sessions without a UUID use position-based cycling.
- Program edits autosave after 500 ms. Editors created by the same program list share the latest in-memory snapshot;
  leaving an editor flushes pending edits, and deletion waits for in-flight saves and blocks later saves for that ID.
- Container creation failures preserve the store and lead to a startup error screen with a retry action. The app does
  not delete or replace unreadable store files.

## Resume from here

The active PR unit-test ruleset on `main` requires pull requests to pass the up-to-date `Unit tests` check from GitHub
Actions. It has no bypass actors and requires no review approvals.

Continue the approved [Q6 plan](ROADMAP.md#5-workout-edits-updating-program-defaults). Route workout saves through the
per-program save queue. Use `WorkoutSessionService.save(_:updating:)` for the matching named program and pass `nil` for
history alone. Publish program changes only after the save succeeds.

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
