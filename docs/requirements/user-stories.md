# FocusBloom User Stories

## Scope
This document defines user stories for FocusBloom based on the current workflow (`docs/requirements/workflow.md`).

## Story Format
Each story follows:
`As a <user>, I want <goal>, so that <benefit>.`

## Sprint 1 Stories

### US-S1-A1 Login
As a returning user, I want to log in, so that I can access my tasks and progress.

Acceptance criteria:
- User can log in with valid credentials.
- Invalid credentials show clear error feedback.
- On successful login, user is routed to Home.

### US-S1-A2 Sign Up
As a new user, I want to create an account, so that my data is saved across sessions.

Acceptance criteria:
- User can sign up with required fields.
- Validation errors are shown clearly.
- On successful sign-up, user is routed to Home.

### US-S1-A3 Session Persistence (Auto-Login)
As a logged-in user, I want to re-open the app without logging in again, so that I can continue quickly.

Acceptance criteria:
- App stores authenticated session securely.
- If session is valid on app launch, user is routed directly to Home.
- If session is invalid/expired, user is routed to Login.

### US-S1-H1 Home Layout and Navigation
As a user, I want Home to show key actions and my tasks clearly, so that I can start work quickly.

Acceptance criteria:
- Home is vertically scrollable.
- Home shows animated avatar centered near top.
- Home shows today's checklist under the avatar.
- Home shows icons/buttons for Shop, Gold/Credits, Timer, History, Calendar, and Profile/Settings.

### US-S1-H2 Task Actions from Home
As a user, I want quick actions on each task, so that I can execute tasks with minimal friction.

Acceptance criteria:
- Tapping a task shows `Mark Complete` and `Start Timer` actions.
- Starting timer from a task can optionally enable Focus Mode.

### US-S1-T1 Add Task
As a user, I want to add tasks with optional details, so that I can plan what I need to do.

Acceptance criteria:
- User can add task title.
- User can optionally add category and deadline.
- Added task appears in the relevant day task list.

### US-S1-T2 AI Intake Questions
As a user, I want AI clarifying questions for vague tasks, so that generated plans are more accurate.

Acceptance criteria:
- App asks short clarifying questions (for example: subject, type, amount, deadline).
- User can answer or skip questions.
- Answers are used in AI plan generation.

### US-S1-T3 AI Draft Plan (Subtasks + Suggested Order)
As a user, I want AI to generate subtasks and a suggested order, so that I can start faster.

Acceptance criteria:
- AI returns a draft with subtasks.
- AI returns suggested ordering for tasks/subtasks.
- Draft is shown in review screen before anything is committed.

### US-S1-T4 Review, Edit, and Confirm
As a user, I want to edit AI draft freely before applying it, so that final tasks match my intent.

Acceptance criteria:
- User can edit, delete, add, and reorder tasks/subtasks.
- Tasks/subtasks are added to Home checklist only after explicit confirmation.
- If user cancels, unconfirmed changes are not applied.

### US-S1-T5 Task Metadata Tracking
As a user, I want timeline metadata on tasks, so that I can understand planning and completion history.

Acceptance criteria:
- Task stores created/added timestamp.
- Task can store deadline.
- Completing task/subtask stores completion timestamp.

### US-S1-F1 Task-Linked Focus Timer
As a user, I want to run a timer for a task/subtask, so that I can focus in short sessions.

Acceptance criteria:
- Timer can start from selected task/subtask.
- Timer supports pause/resume/end.
- If linked to task/subtask, elapsed time is accumulated for that task.

### US-S1-F2 Standalone Focus Timer
As a user, I want to run a timer without selecting a task, so that I can focus even before organizing tasks.

Acceptance criteria:
- Home has quick access to standalone timer.
- User can start/pause/resume/end standalone timer.
- Standalone timer may optionally enable Focus Mode.

### US-S1-R1 Completion Reward Feedback
As a user, I want visible reward feedback when I finish tasks, so that progress feels motivating.

Acceptance criteria:
- Completing a task/subtask grants configured gold/credits.
- Completion triggers on-screen avatar reward animation.
- Gold/credits balance updates immediately.

### US-S1-R2 Timer-End Reward Feedback
As a user, I want feedback when a timer ends, so that focus sessions feel rewarding.

Acceptance criteria:
- Timer end triggers on-screen avatar animation.
- Timer end grants configured gold/credits (per reward rules).
- Updated balance is visible immediately.

### US-S1-HI1 History View
As a user, I want to review completed work history, so that I can track my progress over time.

Acceptance criteria:
- Home includes History icon/button.
- History shows completed tasks/subtasks.
- Each item shows added date, deadline, completion date, and total focus time until completion.

### US-S1-C1 Calendar Day View
As a user, I want to open calendar and pick a day, so that I can view tasks by date.

Acceptance criteria:
- Home includes Calendar icon/button.
- Calendar view allows selecting a date.
- Clicking/tapping a day opens that day's task list.

### US-S1-C2 Reschedule Tasks by Day
As a user, I want to move tasks between days, so that I can adapt when plans change.

Acceptance criteria:
- User can reschedule a task to another date from calendar/day view.
- Task appears in target day list after reschedule.
- Home checklist reflects selected day updates.

### US-S1-P1 Profile/Settings Basics
As a user, I want to manage core account and app defaults, so that behavior matches my preferences.

Acceptance criteria:
- Settings supports change password and logout.
- Settings supports theme mode (light/dark/system).
- Settings supports default focus timer and break duration.
- Settings supports notification preferences.

### US-S1-P2 Avatar Customization Entry
As a user, I want a dedicated avatar customization area in settings, so that I can personalize my pet.

Acceptance criteria:
- Profile/Settings contains avatar customization block.
- User can apply owned accessories.
- Updated avatar appearance is reflected on Home.

## Sprint 2 Stories

### US-S2-FM1 Timer-Linked App Blocking
As a user, I want selected apps blocked during focus timer sessions, so that I reduce distractions.

Acceptance criteria:
- User can choose apps to block before starting timer.
- Blocking is active only while timer is running.
- Blocking ends automatically when timer/session ends.

### US-S2-FM2 Optional Strict Phone Restriction
As a user, I want an optional stricter focus mode, so that I can avoid switching away from study/work.

Acceptance criteria:
- Strict mode requires explicit user opt-in.
- Restriction ends automatically when timer ends or session is stopped.
- User has clear emergency exit path.

### US-S2-AI1 Advanced Adaptive Suggestions
As a user, I want smarter adaptation over time, so that suggested task size/order and focus duration fit my behavior.

Acceptance criteria:
- System uses historical behavior to tune suggestions.
- User can view/reset adaptation preferences.
- Adaptation never overrides explicit user choices silently.

### US-S2-AV1 Expanded Avatar Content
As a user, I want more avatar cosmetics and richer animations, so that rewards remain engaging long-term.

Acceptance criteria:
- Shop includes expanded cosmetic catalog.
- Avatar supports richer animation states for key events.
- Cosmetic changes remain visual-only (no gameplay advantage).

### US-S2-P1 Optional Personalization Questionnaire
As a user, I want an optional personalization questionnaire, so that recommendations better match my routine and challenges.

Acceptance criteria:
- Questionnaire can be opened from Home/Settings.
- Captures routine, challenges, preferred focus duration, preferred task size.
- Saved preferences are used in recommendation logic.

## Sprint Summary
- Sprint 1: core end-to-end app loop (auth -> home -> tasks/timers -> rewards/history/calendar/settings).
- Sprint 2: advanced focus control, adaptation intelligence, and richer personalization.
