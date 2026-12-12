# Implementation decisions

- Build from scratch; no existing source or preferences.
- Permanent bundle identifier: `com.saivenkat.agentmonitor` (user owns saivenkat.com).
- No legacy migration or legacy preference keys.
- Product baseline 0.13.1, initial build 1.
- Future distributable macOS app; channel undecided. No publishing authorized.
- Native macOS 13+ SwiftUI/AppKit; screenshot in `docs/design/board-reference.png`.
- GitHub connected: `git@github.com:vnkt996/agent-monitor.git`. Local `main` tracks `origin/main`; verified in sync at `ff73430` after the user pushed the initial implementation. The real update/start workflow remains unverified; Xcode 27.2 is now installed and 56 XCTest tests pass when selected via DEVELOPER_DIR. System xcode-select still points to Command Line Tools; select full Xcode before normal startup.
