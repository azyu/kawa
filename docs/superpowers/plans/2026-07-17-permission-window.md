# Permission Window Implementation Plan

**Goal:** Add a dedicated window that reports Kawa's required macOS permissions
and guides users to the matching System Settings panes.

**Architecture:** Centralize permission checks and requests in
`PermissionManager`. Add storyboard-based window and view controllers following
the existing MVC singleton pattern, then reconcile permission-dependent event
monitors from `AppDelegate`.

**Tech Stack:** Swift 5, AppKit storyboard MVC, CoreGraphics, ApplicationServices

## Tasks

1. Add the permission model and System Settings links.
2. Add the permissions window, two permission rows, and status refresh actions.
3. Show the window at startup when needed and refresh after app activation.
4. Remove automatic prompts from event-monitor startup and gate each tap by its
   required access.
5. Run a Release clean build, deploy the app, perform available smoke tests, and
   record results in `steering.md`.

## Constraints

- Do not add notification authorization to this window.
- Do not add a test target solely for this feature.
- Do not reset TCC or modify system symbolic hotkey settings automatically.
- Do not commit changes unless explicitly requested.
