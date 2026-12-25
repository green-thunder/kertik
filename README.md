<p align="center">
  <img src="docs/hero.png" width="900" alt="Kertik open at the top of the screen: a pixel clock, the song, a to-do list, and a snow leopard cub walking through a valley at dawn">
</p>

<h1 align="center">Kertik</h1>

<p align="center">
  <b>A tiny snowy valley in your Mac's notch.</b><br>
  Claude limits, music, files, a timer and a small game, one hover away. No notch on your Mac? Kertik draws one.
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-16324F?logo=apple&logoColor=white">
  <img alt="Swift, no dependencies" src="https://img.shields.io/badge/Swift-no%20dependencies-16324F?logo=swift&logoColor=white">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-8CCCFF"></a>
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#whats-inside">What's inside</a> ·
  <a href="#privacy">Privacy</a> ·
  <a href="#good-to-know">Good to know</a> ·
  <a href="README.uz.md">O'zbekcha</a>
</p>

---

<img src="docs/closed.png" alt="The closed notch: the cub, Claude's 5-hour and weekly limits, processor, memory and free disk space">

Closed, it sits in the middle of the menu bar with the numbers you keep checking. Hover and it opens. Leave and it closes. The cub does the rest: it walks, dances to your music, and falls asleep when your Claude limit runs out.

## Install

You need macOS 14 or later and Apple's Command Line Tools (`xcode-select --install`). No Xcode.

```bash
git clone https://github.com/green-thunder/kertik.git && cd kertik
```

```bash
./build.sh && ./install.sh
```

That builds the app for your Mac, checks it, puts it in `~/Applications` and opens it at every login. To remove it, quit Kertik from the notch and run:

```bash
launchctl bootout gui/$(id -u)/app.kertik.Kertik; rm -rf ~/Applications/Kertik.app ~/Library/LaunchAgents/app.kertik.Kertik.plist
```

## What's inside

### Every Claude limit, one press to switch

<img src="docs/limits.png" alt="The Claude tab: the account in use at 92% of its 5 hours, and three more accounts with their limits, reset times and a Switch button each">

All your Claude Code accounts with their 5-hour and weekly use, how long until each starts again, and at what time. The white mark on a ring is an even pace: past it, you run out early. **Switch** changes the account. **Auto-switch** does it for you, in the order you set.

This tab needs [ccs](https://github.com/green-thunder/claude-code-account-switcher), which keeps the logins. Without it Kertik simply leaves the tab out.

### Music, from any player

<img src="docs/music.png" alt="The Music tab: the cover, the song, a seek bar and the player's buttons">

Whatever the Mac plays, in an app or a browser tab. The buttons stay in the closed notch, and <kbd>⌃</kbd><kbd>⌥</kbd><kbd>⌘</kbd> with <kbd>J</kbd> <kbd>K</kbd> <kbd>L</kbd> goes back, pauses and skips from any app. No Spotify app? Sign in once in Kertik's own Spotify window. After that <b>Play Spotify</b> in the notch goes on with your last song, with no window and no browser open.

### The Touch Bar, if you have one

<img src="docs/touch-bar.png" alt="Three Touch Bar strips: accounts with the cub on its way to the limit, the auto-switch, resets and player buttons, and the auto-switch sliders">

A small button in the Control Strip always shows your 5-hour use. Tap it for the accounts, switching, auto-switch and the player. The cub walks towards a flag, and the flag is your limit.

### A break

| Snow run | Breathe |
|---|---|
| <img src="docs/snow-run.png" alt="The cub jumps over a pine in the Snow run game"> | <img src="docs/breathe.png" alt="The breathing exercise: a circle that grows and shrinks, with a countdown"> |

Jump over pines, catch fish, or slow down for a minute with one of three breathing patterns.

### And the small things

- **Home:** a pixel clock, the song and a to-do list.
- **Shelf:** drop files on the notch, drag them out when you need them.
- **Clipboard:** the last 50 texts you copied.
- **Timer:** the cub runs until time is up.
- **A valley that keeps time:** dawn, day, dusk and night follow your clock.
- **A duck:** every key you press can quack. Turn it down, or off, with the speaker button.

## Privacy

- No account, no analytics, no server of ours.
- Copied text stays in memory, and what password managers mark as private is skipped.
- The quack counts key presses. It never reads which keys.
- Claude logins stay with `ccs` in the Keychain. Kertik never touches them.
- When a player gives no cover, Kertik asks Apple's iTunes search for one. That sends the song's and artist's names, nothing else.

## Good to know

- **Light:** about 1% of one processor core while closed and 40 MB of memory, measured on a 2018 MacBook Pro.
- **Respects Reduce Motion:** the snow and the cub stay still.
- **Scriptable:** `~/Applications/Kertik.app/Contents/MacOS/Kertik --status` prints the numbers and the song as JSON. `--player previous|toggle|next` controls the music.
- **Private macOS calls:** the player and the Touch Bar use some, because macOS has no public ones for this. A future macOS may break those two parts.
- **Tested on one Intel Mac** with macOS 15 and no real notch. The build targets Apple silicon and real notches too, but I haven't tried them. [Tell me](https://github.com/green-thunder/kertik/issues) if something looks off.

## Thanks

The idea of the gauges comes from [Claude-Usage-Tracker](https://github.com/hamed-elfayome/Claude-Usage-Tracker) by Hamed Elfayome. Kertik is not made by or connected with Anthropic, Apple or Spotify.

[MIT](LICENSE)
