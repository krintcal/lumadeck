# GitHub Learning Plan for Software Craft and Frontend Design

Date: 2026-07-12

## Goal

Use high-quality GitHub projects as living textbooks, then turn what we learn into concrete LumaDeck improvements. The target is not copying code; it is learning product structure, UI systems, interaction patterns, verification, release discipline, and design taste.

## Repositories to Study

### 1. Microsoft PowerToys

Use it to study Windows utility product thinking.

Focus areas:

- How a suite of small utilities is organized.
- Settings and feature modules.
- Installer, release notes, issue templates, diagnostics, and support posture.
- How utility features explain themselves without heavy onboarding.

Apply to LumaDeck:

- Add installer/startup integration.
- Improve diagnostics and self-check output.
- Add clearer settings categories and support docs.

### 2. Microsoft Fluent UI

Use it to study design-system discipline.

Focus areas:

- Tokens, components, theme boundaries, accessibility defaults.
- How visual language is documented and reused.
- How design decisions are separated from business logic.

Apply to LumaDeck:

- Turn `Theme.cs` into a clearer token layer.
- Standardize button, input, card, menu, slider, and status styles.
- Improve light/dark/accent behavior with fewer one-off values.

### 3. Storybook

Use it to study component-driven UI development and visual validation.

Focus areas:

- Isolated UI examples.
- Visual regression mindset.
- Documentation as a product surface.

Apply to LumaDeck:

- Extend `verify-visual-regression.ps1` with stronger assertions for profile strip, settings fields, and menu states.
- Add controlled preview commands for more surfaces.
- Treat screenshots as regression artifacts, not decoration.

### 4. shadcn/ui

Use it to study modern frontend ergonomics and component taste.

Focus areas:

- Small composable primitives.
- Accessible components.
- Copy-paste-friendly structure.
- Clear naming and predictable variants.

Apply to LumaDeck:

- Convert ad hoc WPF controls into named local builders or small classes.
- Use explicit variants such as primary, subtle, danger, icon, profile.
- Make settings controls feel like a coherent kit.

### 5. bulletproof-react

Use it to study production app architecture.

Focus areas:

- Feature-based boundaries.
- Shared primitives versus feature logic.
- Testing and maintainability expectations.

Apply to LumaDeck:

- Split product features by responsibility: settings, profiles, tray, flyout, visual verification.
- Keep monitor I/O separate from UI state.
- Reduce large file growth before it becomes expensive.

### 6. design-resources-for-developers

Use it to broaden visual vocabulary.

Focus areas:

- UI references, icons, typography, color tools, templates.
- How to build taste by comparing real examples.

Apply to LumaDeck:

- Improve icon system and empty/error states.
- Build a small visual reference board before major UI changes.

## Weekly Learning Loop

1. Pick one repository and one concrete question.
2. Read only the relevant folder, README, docs, and a few implementation files.
3. Write a short note: what pattern is useful, what is not transferable, and what LumaDeck should adopt.
4. Implement one small LumaDeck improvement.
5. Add or update verification.
6. Update docs only after the behavior exists.

## LumaDeck Next Implementation Ideas

1. Installer and startup integration inspired by PowerToys.
2. A stronger `Theme.cs` token system inspired by Fluent UI.
3. More deterministic visual regression inspired by Storybook.
4. Settings UI components with reusable variants inspired by shadcn/ui.
5. Feature-boundary cleanup inspired by bulletproof-react.

## Rules

- Do not paste third-party code into LumaDeck without checking license and compatibility.
- Prefer learning structure, naming, validation, and product behavior over copying implementation.
- Always convert a GitHub lesson into a small verified LumaDeck improvement.
- Keep screenshots and diagnostics in `runtime/diagnostics`.
- Keep user settings in `runtime/settings`.
