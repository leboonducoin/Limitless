# Limitless

**Keep your Mac awake. Close the lid. Let the work finish.**

[![CI](https://github.com/leboonducoin/Limitless/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/leboonducoin/Limitless/actions/workflows/ci.yml)
[![Security](https://github.com/leboonducoin/Limitless/actions/workflows/security.yml/badge.svg?branch=main)](https://github.com/leboonducoin/Limitless/actions/workflows/security.yml)
[![MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111111.svg)](docs/distribution.md)

I made Limitless to keep my Mac awake while it works. A small, native macOS
menu-bar app, written in Swift. Free and open source.
I also added Touch ID for sudo because I was tired of typing my long password.

https://github.com/user-attachments/assets/15da3854-5b99-43b1-89f6-534bf4ab5946

Original soundtrack: [MP3 & WAV](assets/music/)

## Install

**[Limitless 1.2.2](CHANGELOG.md) · Intel & Apple Silicon · macOS 14 or later**

[GitHub Releases](https://github.com/leboonducoin/Limitless/releases) is the only
download location.

Upgrading from 1.1 or earlier requires a manual download and installation.
If you use the CLI or AI hooks, follow the
[migration steps](docs/cli.md#upgrading-from-11-or-earlier) before updating.

Unzip the archive, drag **Limitless.app** to **Applications**, then open it.
The icon appears in your menu bar. Click **Enable Limitless** and approve the
macOS administrator prompt. Your password is never stored.
Launch at login turns on with the helper; you can turn it off in the menu.

On first opening, macOS may ask you to allow the app in **System Settings →
Privacy & Security → Open Anyway**. [Apple’s instructions](https://support.apple.com/en-gb/102445).

## Use it

Choose a duration and click **Keep awake**. The orange mark indicates active protection.

Command-click the menu-bar icon to start your favorite duration or add 15 minutes
to your running timer. The menu bar shows remaining time by default, with options
for the end time or the icon alone. Open **Options** for display
sleep, notifications, audio muting, iPhone hotspot fallback and agent setup.
Click anywhere on the **iPhone hotspot** row to expand or collapse its settings.

On macOS 27.3 or later, **Options → Administration → Hide Protection Override icon**
asks macOS to hide the System & App Protection Override Live Activity and its
smaller menu bar icon. **You lose the warning when apps control your Mac.**
Permissions and other Live Activities stay unchanged. If prompted, allow access
to the Control Center **Preferences** folder. Turn the switch off to restore your
previous setting. If the icon reappears when you unlock your Mac, Limitless
refreshes the setting automatically while running. This can take a few seconds.
These [undocumented
settings](docs/architecture.md#protection-override-indicator) may stop working
after a macOS update.

Concurrent eligible requests share one protection session. Each keeps its
own limits. Stop ends the shared session.

[Compatibility and validation](docs/compatibility.md) · [Interactive demo source](docs/demo.html)

- Stop after a timer, at a date, or when all selected processes finish.
- Choose battery, power adapter, or both. Reserve 20% battery by default.
- Keep awake with the lid closed, without an external display on compatible Macs.
- Let Codex, Claude, Cursor or Gemini keep your Mac awake during their tasks.
- Launch at login and automatic updates turn on when you enable the helper; both can be turned off.
- Optionally use Touch ID for sudo, with password fallback.

Right-click the icon to **Check for Updates**, **Quit** or **Uninstall**.

For the terminal and AI integrations, enable **Allow CLI & AI tasks** in the app:

```sh
limitless --help
limitless status
limitless doctor
```

[CLI and one-command AI setup →](docs/cli.md)

## Good to know

Keeping your Mac awake uses battery. Limitless stops at your battery limit;
setting it to 0 disables that protection. Keep the Mac ventilated, especially
with the lid closed.

Closed-lid behavior depends on macOS and your Mac. Forced restarts and company
management policies can interrupt a session. Launch at login never resumes one.

The name was inspired by the film [Limitless](https://en.wikipedia.org/wiki/Limitless_%28film%29).

*No NZT. Just an app. Hopefully, its impact won't be limited to the sidewalk.*

---

By [Arthur Barreau](https://www.linkedin.com/in/arthurbarreau/).
[MIT](LICENSE) · © 2026 Arthur Barreau · [Contribute](CONTRIBUTING.md) · [Security](SECURITY.md)
