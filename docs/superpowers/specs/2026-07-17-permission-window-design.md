# Permission Window Design

## Goal

Show a dedicated, non-blocking permissions window when Kawa starts without
Input Monitoring or Accessibility access.

## Permissions

- Input Monitoring status uses `CGPreflightListenEventAccess()`.
- Accessibility status uses `AXIsProcessTrusted()`.
- Notification authorization is optional and is not shown.
- Spotlight keeps its operation-boundary `CGPreflightPostEventAccess()` check.

## UI

The storyboard-based `Kawa Permissions` window shows one row per permission.
Each row contains a short purpose, `Granted` or `Not Granted`, and an Open
System Settings button when access is missing. The window can always be closed
and does not close automatically after approval.

## Lifecycle

Kawa shows the window at launch when either permission is missing. It refreshes
visible status when the app becomes active after a System Settings round trip.
The app does not force the window open again during the same run, but shows it
again on a later launch if access is still missing.

Permission request prompts are removed from event-monitor startup. Input
Monitoring gates the modifier event tap, while Accessibility additionally gates
the Shift+Space consuming tap.

## Verification

Run a Release clean build and manually verify all four permission combinations,
System Settings round trips, relaunch behavior, preference toggles, input-source
shortcuts, both modifier toggles, and Spotlight Clipboard History.
