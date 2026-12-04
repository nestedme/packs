---
name: user-journey
description: >-
  Walk an existing product job from the person's goal to a visible done
  state before changing its UX. Use when improving or reviewing a multi-step
  flow, wizard, creation path, review surface, or sign-in handoff. When the
  workspace has .agents/skills/user-journey/journeys.md, use those done-states.
  Use before ux-quality or visual polish on that flow.
---

# User journey

A polished screen can still leave the job unfinished. Walk the job before
editing the interface. Then hand the screen to `ux-quality`.

## Use this skill

- The change touches an existing flow: create, review, connect, configure,
  sign in, or a wizard.
- The person has to cross more than one screen, or leave and come back,
  to finish.

## Use a different skill

- One control's states, focus, or form behavior: `ux-quality`.
- A new surface's look: `frontend-design`.
- Spacing, type, or motion on a screen whose job already completes: `ui-polish`.

## 1. Name the job

Write one sentence before editing:

> When [situation], the person wants [outcome], so they can [next job].

**Done** means the outcome is visible and the next job has an obvious start.
Name the object that should be selected when they finish.

If the workspace contains `.agents/skills/user-journey/journeys.md`, that
file's done-state for this job wins over a guess. Read it before walking.

The only split worth making is first use versus return, and only when the
screen already treats them differently (an empty list versus a list with rows).

## 2. Walk

Walk the live interface, not a memory of it.

Walk three paths:

1. The happy path.
2. The missing prerequisite (permission, connection, secret, or empty required data).
3. The interruption (leave and return, a prompt that pauses the job, or a failure mid-step).

At each step, answer these only where the answer is no:

1. Will they know this step is needed for the goal?
2. Will they see the action?
3. Will they know this action produces that result?
4. After it, will they see progress toward done?

## 3. Score

Score each step for effort, not for click count:

| Score | Meaning |
|-------|---------|
| 1 | Easy. Low effort, or a familiar pattern. |
| 2 | Doable, with noticeable effort. |
| 3 | Likely abandon. Some people never finish this step. |

The journey's score is the worst step. One 3 means the journey fails.

Fewer steps is not automatically better. A removed step that hides a real
choice, or a merged step that raises effort to 3, is a worse journey.

## 4. Fix in this order

1. Remove a step that does not change the outcome. Skip a step when only one choice is valid.
2. Make the next action the obvious one.
3. Keep what they already entered, and which object they were on, across the interruption.
4. On failure, keep their input. Say what failed and the one way to recover.

Then change the screen with `ux-quality`. A visual redesign does not fix a journey that still fails.

## 5. Leave a short note

Put this in the change summary:

- Job and done state
- Steps scored 2 or 3, and any "no" from the four questions
- The one break fixed first
- What done looks like (which object is selected, what they can do next)

## 6. Verify the job

Do the job in the running product, through done, including the break you fixed.
A screenshot of the edited screen is not a passed journey.

When the product has more than one shell, walk the job in each shell that can start it.
