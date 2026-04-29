# FocusBloom App Workflow (v1)

## Purpose
Define the end-to-end user workflow for the first usable version of the Android app.

## Main Flow
1. Auth Entry (`Login / Sign Up`)
2. Home (`Today` view)
3. Add Task + AI Intake
4. Task Breakdown Review (edit/reorder subtasks)
5. Focus Session (timer + optional focus mode)
6. Completion + Reward Feedback
7. Break Suggestion + Reflection
8. Task History
9. Profile / Settings
10. Optional Personalization Questionnaire

## Screen-by-Screen Behavior

### 1. Auth Entry
- User chooses `Login` or `Sign Up`.
- On success, go directly to Home.
- If a valid logged-in session already exists, skip Auth Entry and open Home immediately.

### 2. Home (Today)
- Display user's avatar ("pet") as the main center element on the page.
- Avatar is animated/non-static and reacts to progress/events.
- Home is vertically scrollable.
- Show today's checklist under the avatar.
- Show daily progress summary.
- Show current gold/credits indicator.
- Show a Shop icon for quick access to cosmetics.
- Show a Profile/Settings icon for account and preferences.
- Show a Timer icon for standalone timer sessions (without selecting a task first).
- Show a History icon for completed task records.
- Show a Calendar icon for day-based task planning.
- Primary actions:
  - `Add Task`
  - `Open Task`
  - `Start Focus` (from a selected subtask)
  - `Open Calendar` (view/change tasks by day)
- Task tap behavior:
  - `Mark Complete` action
  - `Start Timer` action
  - optional `Focus Mode` toggle for that timer session

### 3. Add Task + AI Intake
- User enters parent task title.
- User can optionally set category and deadline.
- AI asks short clarifying questions (subject/type/amount/deadline).
- System generates a draft plan:
  - suggested subtasks
  - suggested order of tasks/subtasks

Fallback:
- If AI is unavailable, user can continue with manual subtasks.

### 4. Task Breakdown Review
- Display AI-generated draft (subtasks + suggested order).
- User can:
  - edit subtask text
  - delete subtasks
  - add more subtasks manually
  - add tasks manually
  - reorder subtasks
- User confirms final list.
- Only after confirmation, tasks/subtasks are added to the Home checklist.
- User then returns to Home or starts a focus session directly.

### 5. Focus Session
- User selects a subtask and starts timer.
- User sets/accepts duration.
- User can start a standalone timer from Home without creating/selecting a task.
- Optional focus mode:
  - block selected distracting apps while timer is active
  - stricter phone restriction (future phase)
- Controls: pause, resume, end.
- If session is linked to a task/subtask, elapsed focus time is accumulated for that task.

### 6. Completion + Reward
- On subtask completion:
  - mark subtask complete
  - store completion timestamp
  - update progress graph node visual state
  - grant credits
  - show avatar reward animation on screen
  - show quick positive feedback
- On timer end:
  - show avatar animation on screen
  - grant configured reward gold/credits (according to timer reward rules)

### 7. Break Suggestion + Reflection
- After configured completion threshold, suggest short break.
- User can accept/snooze/dismiss.
- Optional short non-judgmental reflection.

### 8. Task History
- User can open History from Home.
- History shows completed tasks/subtasks and key metadata:
  - created/added timestamp
  - deadline
  - completion timestamp
  - total focus timer duration spent until completion

### 9a. Calendar Planning
- User can open Calendar from Home.
- User can view tasks by selected day.
- Clicking a day opens that specific day's task list view.
- User can move/reschedule tasks to another day.
- Changes are reflected in the Home checklist for each day.

### 9. Profile / Settings
- Account settings (change password, logout).
- Appearance settings (dark mode, light mode, system default).
- Default focus settings (default timer duration, default break duration).
- Default task settings (default category, show/hide completed tasks).
- Notification settings (reminders, session end alerts, break suggestions).
- Manage categories.
- Manage avatar cosmetics (credits).
- Avatar customization block (change avatar look and accessories).
- Manage adaptation preferences and reflection settings.

### 10. Optional Personalization Questionnaire
- User can open personalization setup from Home or Settings.
- Collect baseline preferences:
  - daily routine
  - common focus challenges
  - preferred focus duration
  - preferred task size
- Save preferences for better suggestions and adaptation.

## Sprint Breakdown

### Sprint 1
- Auth Entry -> Home
- Home (scrollable layout, avatar center, today's checklist)
- Add Task + AI intake + review/confirm
- Focus timer (task-linked + standalone)
- Completion tracking + credits
- Task history with metadata
- Profile/Settings basics

### Sprint 2
- App blocking tied to active timer sessions
- Optional stricter phone restriction mode
- Advanced adaptation engine
- Expanded avatar catalog and richer animations
- Additional personalization refinements

## Implementation Order (Recommended)
1. Auth Entry + navigation guard
2. Home shell (scrollable, avatar center, checklist, top icons)
3. Add Task (manual first)
4. AI intake integration + review/confirm flow
5. Focus timer (task-linked + standalone)
6. Completion, credits, and task metadata timestamps
7. Task history page
8. Profile/Settings + avatar customization block
9. Optional personalization questionnaire
