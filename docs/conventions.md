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
  - `main` (stable baseline)
  - `develop` (active development integration)
  - `release/1.0` (Sprint 1 release branch)
- Branch hierarchy for implementation work:
  - Parent integration branch: `feature/<feature-area>/main` (created from `develop`)
  - Issue branch: `feature/<feature-area>/<issue-number>-<short-slug>` (created from parent branch)
  - Examples:
    - `feature/avatar-shop-state-packs/main`
    - `feature/avatar-shop-state-packs/89-orion-skin-packages`
- Release branch hierarchy:
  - Release branch: `release/<version-or-sprint>`
  - Example: `release/1.0`
- One implementation issue per issue branch. No mixing unrelated changes.
- Merge path:
  - `issue branch` -> `parent integration branch` -> `develop`
- Commit messages must mention the issue number so it links in GitHub.
  Example: `Issue #19: add conventions document`.
- Merge to `develop` only after the issue is complete and approved.
- If work is abandoned, close the issue and do not merge.
- Issue guard enforces that non-User-Story issues have a linked Development branch matching the naming pattern above.

## 5) Issue Management
- Every issue must have an issue type.

### Automated checks (comment-only)
- Issue guard comments when **Label** or **Milestone** is missing.
- Issue guard comments when **Project (FocusBloom)** or the project planning value is missing.
- Issue guard comments if an issue is linked to any project other than **FocusBloom**.
- For **non-User Story** issues, issue guard comments if **Parent** is missing or not a User Story.
- For **User Story** issues, issue guard comments if extra labels are present.
- On **User Story close**, issue guard comments if any child issues remain open.
- On **child reopen**, issue guard comments on both child + parent if the parent User Story is closed.
- Issue guard runs on issue events and once daily (scheduled). It uses a PAT secret `ISSUE_GUARD_PAT` (classic scopes: `repo`, `read:org`, `project`) to read FocusBloom project data.

### User Story Issues
- Must be labeled `User Story` **only** (no additional labels).
- Must use issue type **Feature**.
- The issue title must be the user story itself.
- Body must use this structure:
  ```
  ## Acceptance Criteria
  - [ ] ...
  - [ ] ...

  ## Notes
  ```
- Include `## Notes` only when there are actual notes.
- Body must start with `## Acceptance Criteria` and include at least one checkbox item.
  Example:
  ```
  ## Acceptance Criteria
  - [ ] When a duplicate task is submitted, the user sees a clear warning.
  - [x] Completing a task updates the daily checklist.
  ```
- User Story issues should have no comments unless explicitly requested.
- If the User Story is **open**, at least one Acceptance Criteria checkbox must be **unchecked**.
- If the User Story is **closed**, **all** Acceptance Criteria checkboxes must be **checked**.
- Do **not** set a parent issue (they are the parent).
- Can have multiple implementation issues linked as sub-issues.
- Must include a milestone and a project planning value.
- Must be in the **FocusBloom** project with one of the current planning values.
- Must not have any Development branch linked.
- If a child issue is reopened, the User Story should be reopened.
- If **any** child issue is still open, the User Story must remain open.
- If **all** child issues are closed, the User Story **may** stay open if more work is expected.

### Implementation Issues (Non-User Story)
- Must have a **User Story** parent issue (and that parent must be labeled `User Story`).
- Must use issue type **Task**.
- Title must be clear and specific.
- Body must use this structure:
  ```
  ## Summary

  ## Scope

  ## Notes
  ```
- Milestone is required.
- Labels are required.
- Must be in the **FocusBloom** project with one of the current planning values.
- Must have **exactly one** linked Development branch.
- Linked Development branch must follow:
  - Parent integration branch: `feature/<feature-area>/main`
  - Issue branch: `feature/<feature-area>/<issue-number>-<short-slug>`
- Must have at least one comment before closing.
- The final/summary comment must end with `Time spent:`.

### Project Values
- The project only uses these planning values:
  - **Sprint 1**
  - **Sprint 2**
  - **Nice to have**

### Updates and Time Tracking
- Implementation issue comments must include time spent at the end of the comment.
- User Story issues should have no comments unless explicitly requested.

### Blocking / Blocked
- If work is blocked, add a **Blocked by:** section in the issue body with links.
- If an issue blocks others, add a **Blocks:** section.
- Create missing issues when needed instead of tracking work in comments only.

## 6) Approvals
- Approval is by the team supervisor or by majority of the team.
- Merge implementation work only after approval.

## 7) Documentation Standards
- Keep docs in `docs/`.
- If a document is required for submission, keep the source in Markdown when possible and export to other formats only if needed by the course.
