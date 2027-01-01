# Rat — Design and remaining work

Updated January 1, 2027. This is the maintained backlog of current behavior, ordered remaining work, and pending
decisions. Recommendations and unresolved decisions are labeled explicitly.

## Current product and model

Rat is a native iOS/iPadOS gym workout tracker, replacing a paper notebook. It uses SwiftUI, SwiftData,
Swift Concurrency, and Swift Testing, with an iOS 18.0 deployment target and Swift 6 language mode.

- `Program` → `DayTemplate` → `ExerciseTemplate` → `SetTemplate` defines a plan. Days cycle in position order;
  exercise names are free text, with autocomplete from exercise templates used across programs.
- New sessions identify the day by UUID, so cycling follows its current position after edits. If that day was deleted,
  the next day uses the recorded position modulo the current day count. Older sessions use the recorded position and
  restart at the first day when that position is absent.
- A set template is warm-up (a fixed weight) or working (a percentage of the exercise's working max), with target
  reps and position. Units are kg for v1.
- `WorkoutSession` → `LoggedExercise` → `LoggedSet` snapshots the workout separately from templates, so later
  program edits do not rewrite history.
- Each logged exercise has one “Increase Next Time” switch for its working max. It starts off in every new workout and
  never changes weights automatically. A tinted “Increase today – flagged last time” row appears above the sets when any
  occurrence of that exact exercise name was flagged in the last workout that included it in this program. Other days
  leave the reminder intact. Logging the exercise again with its switch off clears it. Upgrading from per-set reminders
  clears those flags and preserves programs and history.
- The active workout groups sets by exercise. Each set has a completion button with an accessible exercise name, set
  number, kind, and state. Checked sets stay editable. Save requires at least one checked set and records only those
  sets, preserving their original positions. Logged set IDs link to their original templates in memory. The Save
  snapshot includes proposed changes to target reps, warm-up weights, and working maxes. The workout screen still saves
  only the session.
- “Increase Next Time” is enabled once the exercise has a checked set. Unchecking its last set disables the switch but
  keeps the draft choice. Save omits exercises with no checked sets. Skipping every occurrence of a name preserves its
  previous reminder.
- A day with no sets stays next in the cycle. The workout explains how to return to the program editor to add sets.
- Save accepts one in-flight session snapshot, disables editing, and shows “Saving…”. Repeated saves through the shared
  persistence actor replace the same session ID atomically; failure preserves history and allows retry. Serialization
  relies on that shared actor; there is no database uniqueness constraint across service instances.
- The workout service can persist a session and its named program in one SwiftData save. It rejects a mismatched program
  ID or blank name before writing either record. Omitting the program leaves stored defaults unchanged.
- Container creation failures propagate without deleting store files. Startup shows the error details and a retry
  action; it does not replace an unreadable store with a new empty one.
- A seeded workout blocks swipe dismissal. Cancel clears keyboard focus and asks before discarding; keeping the workout
  preserves edits. Saving blocks cancellation, and successful Save or confirmed discard dismisses the sheet.
- Programs can be created blank and edited with debounced autosave (500 ms). Editors created by the same program list
  share the latest in-memory snapshot; leaving an editor flushes pending edits, and deletion waits for in-flight saves
  and fences later saves for that program ID. An exit-time save failure appears in the program list. Done dismisses the
  new-program sheet; Start Workout is in the program editor toolbar. Program cloning is not implemented.

## PR unit-test checks

The `.github/workflows/unit-tests.yml` on `main` runs the `Unit tests` check when a PR is opened and whenever its
commits change (`opened` and `synchronize` events). Title/description edits and status changes do not trigger a run.
It can also be started manually. The job runs the `RatTests` target on a dedicated iOS simulator using GitHub's
`macos-26` runner, Xcode 26.6, and iOS 26.5. Test results and the build log are retained for 14 days. Pin changes need
the runner's installed-tool inventory checked again. The workflow makes no app, accessibility, localization, telemetry,
or schema changes. The active `Require unit tests` branch ruleset targets `main`, requires pull requests and the
up-to-date `Unit tests` check from GitHub Actions, and has no bypass actors or review approval requirement.

## Proposed implementation queue

The requested order is high-impact/easier work, high-impact/complex work, lower-impact/easier
work, then lower-impact/complex work. High impact means protecting user data, making workout records reliable,
or preserving core editing and accessibility. Convenience and internal cleanup have lower current user impact.
This proposal assumes reliable everyday use is the next goal; R11 becomes a release gate before distribution.

Effort includes regression coverage, UI/device checks where relevant, Release builds, and on-disk proof when
needed. **Small** means a contained change without a schema migration or broad workflow redesign; **medium**
means several coordinated changes, product decisions, or migration/interaction verification; **large** means
cross-feature behavior or a substantial design/harness requirement. These are estimates, not time commitments.
Re-estimate uncertain items after a scoped plan. Grouped entries can require several branches; each implementation
task still follows the change-size limits and verification rules in `AGENTS.md`.

**Q6–Q18 give the proposed order of work.** Product task and review IDs stay stable. K2–K6 identify additional backlog
items below. The Q6 plan is approved. Later plans and pending product decisions need approval.

### High impact, more complex or dependency-bound work

| Rank | Work | Effort | Why here / dependency |
| --- | --- | --- | --- |
| Q6 | Product task 5 — Update program defaults from workouts | Large | Keep autosave and discard safe. |

### Lower current user impact, easier improvements

| Rank | Work | Effort | Why here / dependency |
| --- | --- | --- | --- |
| Q7 | R10 — Refresh autocomplete within an open editor | Small | Removes repeated typing; manual entry already works. |
| Q8 | K2 — Toolbar labels and Start Workout | Small | Clarify actions and hide Start Workout for empty programs. |
| Q9 | R7/R8/R12 and K3 — UI tests | Small tasks | Fix navigation, hierarchy and deletion checks, and test placement. |
| Q10 | R11 — Release versions and app icon | Small, choices pending | Required before distribution. |
| Q11 | R14 — Share the production schema | Small | Keep schema lists in sync across app, previews, and tests. |
| Q12 | R13 — Domain ownership and API contracts | Small | Clarify access control, organization, and documentation. |
| Q13 | R16 — Remove redundant preview guards | Small | Simplify declarations while preserving runtime behavior. |
| Q14 | R15 — Simplify bindings and helpers, fix heading | Small | Preserve numeric accessibility and focus. |

### Lower current user impact, more complex work

| Rank | Work | Effort | Why here / dependency |
| --- | --- | --- | --- |
| Q15 | K4 — Program cloning | Medium, scope pending | Define the copy flow and assign new IDs throughout the copy. |
| Q16 | K5 — Dismiss keyboard on headers and titles | Medium, uncertain | Check SwiftUI gestures on a device. |
| Q17 | K6 — Refactor unit tests and improve testability | Large | Review setup, responsibilities, and assertions. |
| Q18 | Post-v1 statistics, charts, workout dates and frequency | Large, deferred | Design still needs approval. |

### Verification preparation and dependencies

- Keep explicit on-disk persistence and migration harnesses on disk.
- Repair R7's navigation queries before relying on affected UI tests. R7/R8/R12/K3 work stays at Q9.
- R14 may be a small preparation task if a schema-owning change actually needs it, but it must not block unrelated
  data-safety fixes or substitute for migration proof.
- Run D1, the ignored-navigation-tap device retest below, alongside the next relevant UI verification when a
  device is available. It is an investigation, not an assumed gesture fix or a global blocker. If reproduced as
  a core navigation failure, prioritize the resulting fix by its observed impact and estimated effort.
- Real-device, older-runtime, accessibility, and on-disk checks belong in each relevant plan. They are not
  duplicate feature rows. A UI change needs accessible labels/state and current English text; the app still
  has no localization or telemetry, so any need for those should be explicit in the scoped plan.

### On-disk upgrade checks

For schema changes, create an on-disk store with the baseline build on a dedicated simulator. Save a program and
workout, verify the stored values, then install the changed build over it on the same simulator. Reopen the same store
and verify the program hierarchy, workout history, and intended migration behavior. Ordinary UI tests use `TEST` and an
in-memory store. If migration fails, preserve the store and revise the strategy before proceeding.

## Product task details (stable IDs)

Execution order comes from Q6–Q18 above. Resolve each plan's outstanding decisions before implementation.

### 5. Workout edits updating program defaults

The approved Q6 plan applies only changed values from checked sets when Save succeeds. Reps and warm-up weights update
their own templates. Preserve exact logged weights, independent reminders, and the original percentages. Discard and
failed saves must leave program defaults unchanged. No schema change is planned.

Only changed working weights with positive percentages contribute to an exercise's proposed working max. For example, 84
kg at 80% implies a 105 kg max, so the next 60% set would suggest 63 kg. Multiple edits must agree after rounding
suggestions to 0.5 kg. If no max fits them all, keep the existing max and explain the conflict. Reps still update.

Each remaining change includes focused tests and a Release device build.

1. Merge workout edits into the latest program through the per-program save queue. Use the combined save for named
   programs, preserving newer edits and deletion safeguards. For unnamed drafts, save history alone and keep updated
   defaults in memory. Publish changes to the editor and list only on success.
1. Connect the editor and workout screen. Explain changes to future weights in accessible English. Verify Save, retry,
   discard, and reopening, including immediate restart. No localization infrastructure or telemetry is planned.

## Parallel device retest: ignored navigation taps

**D1:** Some taps on newly added day/exercise rows were reported ignored. The issue was not reproduced in the simulator.
Retest on a device. If it persists, capture reproduction details and plan a separate bugfix branch; otherwise
close it as no longer reproducible.
The row `simultaneousGesture` is a suspect, not a confirmed cause or an approved replacement design.

## Project review findings

The proposed queue assigns execution ranks using user impact, effort, and dependencies. These implementation plans and
product decisions need approval. Priority labels record severity; they are distinct from Q-ranks and effort estimates.

Each follow-up needs its own scoped plan, branch, regression coverage, and verification under `AGENTS.md`. Schema
changes also require the [on-disk upgrade checks](#on-disk-upgrade-checks). Suggested remedies below remain open for
discussion.

### R7. Replace positional Back-button queries in UI tests

[ProgramEditorUITests.swift](RatUITests/Tests/ProgramEditorUITests.swift) still has five positional Back queries.
Replace them with the intended native control and wait for each destination. A positional query can tap Edit and
prevent the test from reaching the behavior it intends to verify.

### R8. Verify the saved program hierarchy after reopening

The hierarchy-saving UI test in [ProgramEditorUITests.swift](RatUITests/Tests/ProgramEditorUITests.swift) should inspect
the saved hierarchy after reopening it, rather than checking only the program's list label. Repair its positional
navigation queries as tracked in R7. R12 covers the separate deletion-disappearance expectation.

### R10. Refresh autocomplete within an open program editor

[ProgramEditorViewModel.swift](Rat/UI/ProgramEditor/ProgramEditorViewModel.swift) keeps an immutable suggestions
snapshot. Autosave refreshes the parent list's names, but the open editor retains its original list. Newly saved
exercise names remain unavailable as suggestions until the editor is reopened.

Consider merging names from the current editable program or refreshing suggestions after saves. Cover reuse of
a newly saved exercise name within the same editor, preserving filtering, deduplication, and the suggestion limit.

### R11. Complete release version metadata and the app icon

The generated Release app's Info.plist has neither `CFBundleVersion` nor `CFBundleShortVersionString`; the
[project settings](Rat.xcodeproj/project.pbxproj) define no build or marketing version. The
[AppIcon catalog](Rat/Assets.xcassets/AppIcon.appiconset/Contents.json) declares an icon slot without an image.

Choose version/build values and supply the icon before distribution. Inspect the generated Release metadata and assets
after configuration, then perform the relevant Release build and distribution validation. An unsigned build does not
establish distribution readiness.

### R12. Wait for disappearance in the program-deletion UI test

[ProgramListUITests.swift](RatUITests/Tests/ProgramListUITests.swift) uses
`XCTAssertFalse(waitForExistence(...))` immediately after deletion. If the row still exists during its removal
animation, the wait returns true immediately instead of allowing removal to finish.

Use `waitForNonExistence` for this expectation and rerun the affected deletion scenario.

### R13. Clarify domain ownership and enforce existing API contracts

Group these small domain cleanups:

- In [SetTemplate.swift](Rat/BusinessLogic/Domain/SetTemplate.swift), make `kind` externally read-only so callers
  change it through `setKind(to:)`, which clears/defaults the kind-dependent weight and percentage fields. The UI
  already uses that transition method. Keep the existing initializer and optional-field semantics; working sets
  with no percentage are deliberately supported and tested.
- Move [SetKind.swift](Rat/Service/Models/SetKind.swift) into `BusinessLogic/Domain`, because it is a plain domain
  concept used by templates, logged sets, and views. Retain its type name, cases, raw values, and Codable
  conformance; no second enum or mapping layer is needed.

Verify the existing set-kind transitions and weight suggestions with their scoped tests and a Release build.
This grouping concerns API enforcement, ownership, and documentation; it does not propose a stored-model change.

### R14. Share the production schema definition

The identical seven-entity list appears in [RatApp.swift](Rat/RatApp.swift),
[PreviewSupport.swift](Rat/UI/PreviewSupport.swift),
[ProgramPersistenceServiceTests.swift](RatTests/Tests/ProgramPersistenceServiceTests.swift), and
[WorkoutSessionPersistenceServiceTests.swift](RatTests/Tests/WorkoutSessionPersistenceServiceTests.swift).
Upcoming model changes otherwise require keeping four lists synchronized manually.

Consider one small service-layer schema definition shared by runtime, previews, and those test fixtures. Keep
each caller's store configuration, in-memory/on-disk choice, and recovery policy explicit. This does not call for
a general repository/container abstraction.
Verify that the shared definition preserves the current schema, both build configurations, previews, and scoped
persistence tests; centralizing the list alone must not be treated as migration proof.

### R15. Simplify UI binding and helper APIs

Group these small simplifications while preserving current behavior:

- [SetRowView.swift](Rat/UI/ProgramEditor/SetRowView.swift) wraps numeric bindings around other bindings that
  merely read and write fields. Each weight/percentage field can use one direct binding while retaining the
  focused-zero presentation and nil-to-zero conversion. Keep `kindBinding` routed through `setKind(to:)`.
- [NumberFieldValueStrategy.swift](Rat/BusinessLogic/NumberFieldValueStrategy.swift) has no state, configuration,
  or replaceable implementation, yet views store and accept concrete instances. Consider a static operation or
  otherwise removing constructor parameters that offer no configuration or substitution. Do not introduce a
  generic field framework for this cleanup.
- [ActiveWorkoutViewModel.swift](Rat/UI/ActiveWorkout/ActiveWorkoutViewModel.swift)'s `sortedDayTemplates`
  computed property performs a sort and returns `nil` for an empty collection. Prefer a local sorted array and
  explicit empty guard, or a clearly named method. This makes the work and the nonempty precondition visible without
  introducing an optional collection.
- Correct the properties section heading in
  [View+ScrollsToTarget.swift](Rat/UI/Extensions/View+ScrollsToTarget.swift) during this helper cleanup.

Verify the affected number-field and workout-seeding behavior with scoped tests and a Release build. Preserve the
settled focus, keyboard-dismissal, autoscroll, and direct numeric accessibility behavior.

### R16. Remove redundant guards around previews

[ContentView.swift](Rat/ContentView.swift),
[ProgramListView.swift](Rat/UI/ProgramList/ProgramListView.swift),
[ProgramEditorView.swift](Rat/UI/ProgramEditor/ProgramEditorView.swift), and
[ActiveWorkoutView.swift](Rat/UI/ActiveWorkout/ActiveWorkoutView.swift) wrap their `#Preview` blocks in explicit
`#if DEBUG` guards. Remove those wrappers; the other four preview blocks already follow the desired convention.

`AGENTS.md` records the convention to leave `#Preview` blocks unguarded. Keep dependency setup in `PreviewSupport`
and check its conditional compilation alongside these callers so both configurations compile. Verify Debug
previews and a Release device build when implementing this cleanup.

### Verification limits

Physical-device checks require usable signing profiles for the app and test targets. Simulator UI checks cannot
establish on-device behavior or migration safety. Schema changes require on-disk upgrade checks.

## Other backlog details and known limits

K2–K6 identify the additional proposals in the queue. Their implementation plans remain unapproved.

- **K2 — Toolbar affordances:** remove misleading Edit-button accessibility labels and hide Start Workout for a
  program with no days. Verify the changed labels and empty/nonempty states in affected UI tests.
- **K3 — UI test organization:** move the autocomplete and working-max UI tests from `ProgramEditorUITests` to
  `ExerciseEditorUITests`, alongside the relevant R7/R8 test maintenance.
- **K4 — Program cloning:** define the copy flow and which values are copied; copied programs and all descendants
  need independent identities. The feature remains a proposal, not an approved implementation plan.
- **K5 — Remaining keyboard dismissal:** address section headers/navigation titles while preserving the settled gesture
  constraints. Real-device and older-runtime behavior remain unverified. Estimate again after a supported SwiftUI
  approach and reproduction are established.

### K6. Refactor unit tests and improve testability

Review `RatTests` for tests that require extensive setup to exercise a single behavior. For example, the checked-set
save test in [ActiveWorkoutViewModelTests.swift](RatTests/Tests/ActiveWorkoutViewModelTests.swift) starts with three
empty days, builds two exercises, edits a checked set, and waits for a save. Its single `#expect` checks eight outcomes.

Trace the setup to its cause. Can the test exercise the rule directly where it lives? Does one production type own too
many responsibilities? Compare moving tests, redistributing responsibilities among existing types, and introducing a
new layer only if it would isolate a distinct responsibility. Keep genuine integration coverage, including on-disk
failure and retry, separate from unit tests.

Each unit test should need only the setup relevant to its behavior and assert one independently observable outcome.
Split independent checks into separately named tests with specific failure messages. A compound Boolean inside one
`#expect` still counts as multiple assertions, even when hidden in a helper such as `storedValuesMatch` in
[WorkoutSessionPersistenceServiceTests.swift](RatTests/Tests/WorkoutSessionPersistenceServiceTests.swift).
Preserve coverage of every outcome and verify each change with the affected tests.

## Post-v1

Statistics, progression charts, and workout dates/frequency remain deferred at Q18. No implementation plan is approved.
