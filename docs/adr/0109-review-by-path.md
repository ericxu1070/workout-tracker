# 109. Review by path: protected paths need an independent reviewer, the rest merges on green CI

Status: Accepted (Eric, 2026-12-20). Amends ADR 102 and the `lean-fleet` skill: the reviewer worker is now required only for protected paths.

## Context

Every normal-tier PR got a reviewer worker after its author, then CI. Most of those PRs change screens, tests or docs, where CI (the full Flutter suite, goldens, analyze, the comment ratchet) already catches what a reviewer would, and a mistake is fixed by the next PR. A few paths are different: a mistake there loses or exposes user data, or ships a bad build to every phone, and no test can be trusted to catch all of it. The review was also invisible to GitHub: every agent pushes as the same account, so no PR had a recorded review, and nothing stopped a merge without one.

## Decision

- **`.github/protected-paths` lists the paths that need an independent reviewer.** One path per line; an entry ending in `/` covers everything under it. It holds three kinds of path:
  - Supabase migrations (`supabase/migrations/`): they change the live database and cannot be rolled back by a revert.
  - Code that stores the user's data and photos on the phone or in the backup: the log file, its store, events and mirror, the preference store and carryover, onboarding, food memory, the gym pass, the backup and the Supabase client, progress photos and linked photos, meal photos and the gallery, and the Android `Files`, `Gallery` and `LegacyPrefs` channels and the iOS `Channels.swift`.
  - Release and CI: `.github/workflows/`, the release signing config in `flutter/android/app/build.gradle.kts`, `tools/release-cert.sh`, the Android manifest and backup rules, `supabase/config.jsonc`, the comment ratchet (`scripts/comments.py`, `tools/pre-push`), and the gate itself (`.github/protected-paths`, `tools/review-gate.sh`), so a PR cannot unprotect a path and merge on green.
- **`tools/review-gate.sh` decides**, like `tools/tier.sh`: it prints `review` or `green` with the reason, for a change against a base. A rename counts as both its paths, so moving a file out of a protected folder still needs review. The list is read from the base, so a PR that edits the list is judged by the list it started from. `tools/test_review_gate.sh` covers both sides.
- **CI posts the verdict as the `independent-review` commit status on the PR head** (`.github/workflows/review-gate.yml`). Green paths get `success`. Protected paths get `pending`, never `failure`, because every failed run emails Eric and a PR waiting for its reviewer is not broken. The workflow runs on `pull_request_target`, so the base branch's workflow, script and list judge the PR (its tip, `github.sha`, not the PR's `base.sha`, which keeps the base as it was when the PR was opened and can predate the gate), and no code from the PR runs: it fetches the head as a ref, never checks it out, and only reads the diff (`review-gate.sh --head`). File names print escaped, inside `::stop-commands::`, so a name cannot start a workflow command. A base retarget (`edited`) re-judges the PR: the gate keeps a reviewer's `success`, but replaces its own (description `green:`). A run never fails: a fetch or script error posts `pending` with the error.
- **The reviewer worker signs off by setting the status to `success` on the head it reviewed.** A new push is a new head, which gets `pending` again, so a sign-off never covers code the reviewer did not see. Every agent shares one GitHub account, so GitHub approvals cannot show who reviewed; independence is kept by who the lead dispatches: a reviewer is a worker that did not write the PR.
- **Everything else merges on green CI with no reviewer worker.** The author's own checks (`tools/check.sh`, driving the change, stills for a visible change) still apply.

## Consequences

- `independent-review` blocks a merge only once the `main` ruleset requires it. Eric adds it after v4.0.0 ships, so the release PR, opened before the check existed, is not left waiting on it.
- `pull_request_target` runs the workflow file from the base, so a PR that adds or changes `review-gate.yml` is judged by the old one. The PR that added it got no status and was reviewed by hand.
- A protected PR sits at `pending` until its reviewer signs off. A lead checks `tools/review-gate.sh` before dispatching, so it knows up front whether a reviewer is needed.
- The list is kept short on purpose. A path joins it when a mistake there cost data or a release, not because it is important.
- A sign-off posted while a gate run for the same head is in flight can be overwritten with `pending`. The reviewer re-signs after that run finishes.
- Any workflow job with `statuses: write` could set `independent-review`, so independence rests on convention (who the lead dispatches and what `.github/workflows/` allows), not on GitHub.
- GitHub blocks `pull_request_target` in public repositories unless an Actions policy allows it; without one every gate run ends in `startup_failure`. The repository policy "Allowed workflow events" (id 37064, added 2026-12-20 with Eric's approval) allows `push`, `pull_request`, `pull_request_target` and `workflow_dispatch`. It is an allowlist: a workflow on any other event (`schedule`, `workflow_run`) does not start until its event is added (`gh api -X PATCH repos/ericxu1070/workout-tracker/actions/policies/37064 --input <file>`). Undo: `gh api -X DELETE repos/ericxu1070/workout-tracker/actions/policies/37064`, which brings the default block back.
