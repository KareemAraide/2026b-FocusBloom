# FocusBloom

FocusBloom is an Android application designed to help students with attention variability (including ADHD-like traits) plan tasks, start work more easily, stay focused, and build consistent routines with less stress.

## Why This Project

Students often struggle with:
- overwhelming or vague tasks
- poor time estimation
- frequent distractions
- stress and avoidance loops

Most productivity apps solve only one part of this (lists, timers, or blockers). FocusBloom combines planning, focus, and motivation into one system.

## Core Concept

When a user adds a large task, FocusBloom uses AI to break it into small, actionable subtasks and supports execution with short focus sessions, optional distraction blocking, and clear visual progress.

## Key Features

- AI-assisted task breakdown from vague tasks into concrete subtasks
- User-defined categories (academic, personal, or custom)
- Task-based focus timers
- Optional focus mode:
  - block selected distracting apps
  - optionally restrict broader phone usage during focus sessions
- Graph-based progress visualization with task/subtask nodes that fill and change color
- Reward system with in-app credits for cosmetic avatar customization
- AI-suggested short breaks and reflections after progress
- Adaptive behavior over time (task sizing, timer length, ordering suggestions)

## User Flow

1. Initialization / Sign-Up
   - User creates an account and completes a short onboarding questionnaire.
   - AI learns routines, preferences, challenges, and preferred focus length.

2. Daily Start
   - Home screen shows only today's tasks to reduce overwhelm.
   - Overall progress is visible through the task graph.

3. Add Task
   - User adds a task and optionally sets or creates a category.
   - AI asks brief clarifying questions and generates subtasks.

4. Execute Task
   - User selects a subtask and starts a focus timer.
   - User chooses optional focus restrictions.

5. Completion and Reward
   - Completed nodes change color in the graph.
   - User gets credits and avatar feedback.

6. Break and Reflection
   - App suggests short breaks after several completed tasks.
   - AI offers brief, non-judgmental reflection.

7. Long-Term Adaptation
   - System tunes task sizes, session lengths, and ordering suggestions based on user behavior.

## Project Status

This repository currently contains early project setup and documentation for the FocusBloom concept.

## Firebase Config (Required)

`google-services.json` is intentionally **not tracked** in git, so teammates will not get it from `git pull`.

After pulling the repo, get `google-services.json` from the app's shared Google Drive (the drive under the app Gmail account), then place it at:

`apps/focusbloom_app/android/app/google-services.json`
