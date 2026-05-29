# FocusBloom Team Conventions

This document defines the team’s working conventions for the FocusBloom project.
It is written in English and kept in the repo to stay versioned with the code.

## 1) General
- Keep communication and documentation in English.
- Keep requirements and design decisions documented under `docs/`.
- Prefer small, focused changes instead of large mixed changes.

## 2) Repository Structure
- App code lives under `apps/focusbloom_app/`.
- Project documentation lives under `docs/`.
- Images, icons, and sounds live under `assets/`.
- Utility scripts live under `scripts/`.

## 3) Coding Conventions
- Use consistent formatting and linting for Dart/Flutter code.
- Keep names clear and descriptive.
- Avoid dead code and commented-out blocks in committed code.
- Add brief comments only where logic is not self-explanatory.

## 4) Git Workflow
- Main branches:
  - `main` (stable/integration baseline)
  - `dev` (active development integration)
  - `sprint-1`, `sprint-2` (sprint branches)
- GitFlow-style branch types:
  - `feature/<title>` for new functionality
  - `bugfix/<title>` for non-urgent fixes
  - `hotfix/<title>` for urgent production/stable fixes
  - `release/<title>` for release preparation/stabilization
- Branch hierarchy for implementation work:
  - Parent integration branch: `<type>/<title>/main` (created from `dev`)
  - Issue branch: `<type>/<title>/<issue-number>-<short-slug>` (created from parent branch)
- One implementation issue per issue branch. No mixing unrelated changes.
- Merge path:
  - `issue branch` -> `parent integration branch` -> `dev`
- Use direct `issue branch` -> `dev` only for simple standalone work.
- Commit messages must mention the issue number so it links in GitHub.
  Example: `Issue #19: add conventions document`.
- Merge to `dev` only after the issue is **Done** and approved.
- If an issue is **Canceled**, close it and do not merge.
- Issue guard enforces that non-User-Story issues have a linked Development branch matching the naming pattern above.

## 5) Issue Management
### Automated checks (comment-only)
- Issue guard comments when **Label** or **Milestone** is missing.
- Issue guard comments when **Project (FocusBloom)** or **Status** is missing.
- Issue guard comments if an issue is linked to any project other than **FocusBloom**.
- For **non-User Story** issues, issue guard comments if **Parent** is missing or not a User Story.
- For **User Story** issues, issue guard comments if extra labels are present.
- On **User Story close**, issue guard comments if any child issues remain open.
- On **child reopen**, issue guard comments on both child + parent if the parent User Story is closed.
- Issue guard comments if **Status** is Done/Canceled while the issue is open, or if the issue is closed while **Status** is not Done/Canceled.
- Issue guard runs on issue events and once daily (scheduled). It uses a PAT secret `ISSUE_GUARD_PAT` (classic scopes: `repo`, `read:org`, `project`) to read FocusBloom project data.

### User Story Issues
- Must be labeled `User Story` **only** (no additional labels).
- Describe the user value in plain language.
- Body must start with `## Acceptance Criteria` and include at least one checkbox item.
  Example:
  ```
  ## Acceptance Criteria
  - [ ] When a duplicate task is submitted, the user sees a clear warning.
  - [x] Completing a task updates the daily checklist.
  ```
- If the User Story is **open**, at least one Acceptance Criteria checkbox must be **unchecked**.
- If the User Story is **closed** and Status is **Done**, **all** Acceptance Criteria checkboxes must be **checked**.
- Do **not** set a parent issue (they are the parent).
- Can have multiple implementation issues linked as sub-issues.
- Must still include milestone, status, and time-tracked updates.
- Must be in the **FocusBloom** project with a **Status** value.
- Must not have any Development branch linked.
- If a child issue is reopened, the User Story should be reopened.
- If **any** child issue is still open, the User Story must remain open (cannot be Done/Closed).
- If **all** child issues are closed, the User Story **may** stay open if more work is expected.

### Implementation Issues (Non-User Story)
- Must have a **User Story** parent issue (and that parent must be labeled `User Story`).
- Title and body must be clear and specific.
- Milestone is required.
- Labels are required.
- Must be in the **FocusBloom** project with a **Status** value.
- Must have **exactly one** linked Development branch.
- Linked Development branch must follow:
  - Parent integration branch: `<type>/<title>/main`
  - Issue branch: `<type>/<title>/<issue-number>-<short-slug>`
- Time-tracked updates are required on every progress comment.

### Status Usage (Project)
- **Backlog**: not yet prioritized into Sprint 1, Sprint 2, or Nice to have.
- **Sprint 1**: planned for Sprint 1 scope.
- **Sprint 2**: planned for Sprint 2 scope.
- **Doing**: actively being worked on.
- **Candidate**: finished, waiting approval.
- **Done**: finished and approved (merge to `dev`). Non-User Story issues moved to Done must have an assignee.
- **Canceled**: canceled (close the issue). Assignee not required.
- **Nice to have**: optional work that is not committed to Sprint 1 or Sprint 2.

### Issue Type Usage (Project)
- Every issue should have **Issue Type** set in the FocusBloom project.
- Allowed values:
  - **Feature**: user-facing capability (default for User Story issues).
  - **Task**: implementation/engineering work.
  - **Bug**: defect fix.
  - **Docs**: documentation-only work.

### Updates and Time Tracking
- Every update comment must include time spent (e.g., `Time spent: ~2 hours`).

### Blocking / Blocked
- If work is blocked, add a **Blocked by:** section in the issue body with links.
- If an issue blocks others, add a **Blocks:** section.
- Create missing issues when needed instead of tracking work in comments only.

## 6) Approvals
- Approval is by the team supervisor or by majority of the team.
- Issues move from Candidate -> Done only after approval.

## 7) Documentation Standards
- Keep docs in `docs/`.
- If a document is required for submission, keep the source in Markdown when possible and export to other formats only if needed by the course.
