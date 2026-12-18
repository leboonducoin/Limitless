# Compatibility and validation

The universal app targets macOS 14 or later on Intel and Apple Silicon. This
table records the scope of each check separately from that target.

| Environment | Evidence | Scope |
| --- | --- | --- |
| MacBook Pro (MacBookPro18,3), macOS 27.2.1, Xcode 27.2 | Local Swift tests and inert native preview | Session policy, simulated audio and network workflows, Options and keyboard navigation |
| MacBook Pro (MacBookPro18,3), macOS 27.3 (26C62), built-in display, AC power | Installed build 35 at `a7ee7c7`, before the 1.2.1 version bump | The small Protection Override icon disappeared and returned twice without logging out. The expanded Live Activity was not tested. No keep-awake session was started. |
| MacBook Pro (MacBookPro18,3), macOS 27.3 (26C62) | Installed build 37 at `a5a78f2`, before the 1.2.2 version bump | After a manual lock and unlock, the small icon stayed hidden and the switch stayed on. The original settings remained available for restoration. |
| GitHub-hosted macOS 15 Apple Silicon | [Compatibility job](../.github/workflows/ci.yml) | Runs the shipped CLI and verifies its macOS 14.0 deployment targets |
| GitHub-hosted macOS 15 Intel | [Compatibility job](../.github/workflows/ci.yml) | Runs the shipped CLI and full repository checks on Intel |
| macOS 14 Sonoma | Required before release | Run the shipped CLI and qualify the installed app on the minimum supported OS |
| Physical laptop matrix for the next release | Pending | Authenticated helper, lid closed with and without an external display, audio restoration, notifications and iPhone hotspot |

Check the CI and Security gates for the release's exact commit. Record hardware
model, macOS build, source revision, power source and display configuration for
each physical trial. Record whether Limitless restored its owned sleep state
and whether macOS actually entered sleep as separate observations.
[Physical trial procedure](testing.md#test-the-installed-app).
