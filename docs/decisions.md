# Implementation decisions

- Build from scratch; no existing source or preferences.
- Permanent bundle identifier: `com.saivenkat.agentmonitor` (user owns saivenkat.com).
- No legacy migration or legacy preference keys.
- Product baseline 0.13.1, initial build 1.
- Future distributable macOS app; channel undecided. No publishing authorized.
- Native macOS 13+ SwiftUI/AppKit; screenshot in `docs/design/board-reference.png`.
- Current directory has no Git metadata/upstream; implementation and tests can proceed, real update workflow remains blocked until configured.
