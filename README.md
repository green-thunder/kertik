<p align="center">
  <img src="docs/hero.png" width="900" alt="Kertik open at the top of the screen: a pixel clock, the weather, the song, a to-do list, and a snow leopard cub walking through a valley at dawn">
</p>

<h1 align="center">Kertik</h1>

<p align="center">
  <b>A tiny snowy valley in your Mac's notch.</b><br>
  Claude limits, music, files, nine small tools and seven games, one hover away. No notch on your Mac? Kertik draws one.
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

<img src="docs/closed.png" alt="The closed notch: the cub, the time left to the next prayer, Claude's 5-hour and weekly limits, processor, memory and free disk space">

Closed, it sits in the middle of the menu bar with the numbers you keep checking. Hover and it opens. Leave and it closes. The cub does the rest: it walks, dances to your music, and falls asleep when your Claude limit runs out.

## Install

You need macOS 14 or later and Apple's Command Line Tools (`xcode-select --install`). No Xcode.

```bash
git clone https://github.com/green-thunder/kertik.git && cd kertik
```

```bash
./build.sh && ./install.sh
```

That builds the app for your Mac, checks it, puts it in `~/Applications` and opens it at every login. To remove it, quit Kertik in its settings (the gear) and run:

```bash
launchctl bootout gui/$(id -u)/app.kertik.Kertik; rm -rf ~/Applications/Kertik.app ~/Library/LaunchAgents/app.kertik.Kertik.plist
```

## What's inside

### Every Claude limit, one press to switch

<img src="docs/limits.png" alt="The Claude tab: the account in use at 92% of its 5 hours, and three more accounts with their limits, reset times and a Switch button each">

All your Claude Code accounts with their 5-hour and weekly use, how long until each starts again, and at what time. The white mark on a ring is an even pace: past it, you run out early. **Switch** changes the account. **Auto-switch** does it for you, in the order you set.

This tab needs [ccs](https://github.com/green-thunder/claude-code-account-switcher), which keeps the logins. Without it Kertik simply leaves the tab out.

### Music, from any player

<img src="docs/music.png" alt="The Music tab: the cover, the song, a seek bar, the player's buttons with shuffle, repeat and like, and the Mac's volume">

Whatever the Mac plays, in an app or a browser tab. Shuffle, repeat and like show up when the player has them. The buttons stay in the closed notch, and <kbd>⌃</kbd><kbd>⌥</kbd><kbd>⌘</kbd> with <kbd>J</kbd> <kbd>K</kbd> <kbd>L</kbd> goes back, pauses and skips from any app. No Spotify app? Sign in once in Kertik's own Spotify window. After that <b>Play Spotify</b> in the notch goes on with your last song, with no window and no browser open. It is also there while a video or another player has the notch, and pauses that one first.

### Nine small tools

<img src="docs/tools.png" alt="The Tools tab: nine tiles with pixel pictures, for Prayer times, Currency, World clock, Calculator, Color, Countdown, Teleprompter, Stats and Screen time">

Each tile already tells you something: the time to the next prayer, today's dollar, the days left. Open one, and the others stay a click away in the strip above it.

<img src="docs/prayer.png" alt="Prayer times: a mosque under the sun's path through the day, six times below it, and the time left to the next prayer">

| World clock | Countdown |
|---|---|
| <img src="docs/world.png" alt="Six cities, each under its own sky, and a ruler of the day with the cub walking on it"> | <img src="docs/countdown.png" alt="Days left until New Year, with the cub on its way to a flag, and three more days to wait for"> |

- **Prayer times:** how long until the next prayer, here and in the closed notch. Choose the city, one of ten calculation methods and how Asr is counted. The sky follows the real sun of that place.
- **Currency:** up to seven currencies side by side, at the day's rates of the Central Bank of Uzbekistan.
- **World clock:** every city under its own sky. Pull the day along to find an hour when everyone is awake.
- **Calculator:** type a whole sum, keep the last ones.
- **Color:** pick any color on the screen, copy it as HEX, RGB or HSL.
- **Countdown:** the days left until what you wait for. The calendar tells how far off each day is before you pick it.
- **Teleprompter:** your speech rolls right under the camera, at your pace.
- **Stats:** processor, graphics, memory, disk, network, battery and your headphones' charge.
- **Screen time:** which apps took your day.

### The Touch Bar, if you have one

<img src="docs/touch-bar.png" alt="Three Touch Bar strips: accounts with the cub on its way to the limit, the auto-switch, resets and player buttons, and the auto-switch sliders">

A small button in the Control Strip always shows your 5-hour use. Tap it for the accounts, switching, auto-switch and the player. The cub walks towards a flag, and the flag is your limit.

### A break

<img src="docs/break.png" alt="The Break tab: the cub with its food, mood and energy, and tiles for seven games and the breathing exercise">

The cub gets hungry, bored and tired. Feed it, throw it a ball of yarn, let it rest. Games and finished focus time earn the treats.

| 2048 | Breathe |
|---|---|
| <img src="docs/2048.png" alt="A game of 2048 in the notch"> | <img src="docs/breathe.png" alt="The breathing exercise: a circle that grows and shrinks, with a countdown"> |

Snow run, Fish catch, 2048, Blocks, Minesweeper, Typing and Darts, or a minute of slow breathing in one of three patterns. Close the notch in the middle of 2048, Blocks or Minesweeper and the game waits for you.

### And the small things

- **Home:** a pixel clock, the weather, the song and three to-do lists.
- **Shelf:** drop files on the notch, then drag them out, share them or send them by AirDrop.
- **Clipboard:** the last 50 texts you copied, with search. Pin the ones you use every day.
- **Timer:** a countdown, a pomodoro with focus and breaks as long as you like, and a stopwatch. The cub runs until time is up.
- **Yours to arrange:** tabs at the top, at the bottom or on the left, in any order, and only the ones you want.
- **A valley that keeps time:** dawn, day, dusk and night follow your clock.
- **A duck:** every key you press can quack. Turn it down, or off, with the speaker button.

## Privacy

- No account, no analytics, no server of ours.
- Copied text stays in memory. Only what you pin is saved, on this Mac. What password managers mark as private is skipped.
- Screen time is counted by Kertik itself and stays on this Mac.
- The quack counts key presses. It never reads which keys.
- Claude logins stay with `ccs` in the Keychain. Kertik never touches them.
- When a player gives no cover, Kertik asks Apple's iTunes search for one. That sends the song's and artist's names, nothing else.
- The weather comes from Open-Meteo, which gets the name and place of the city you chose (at first the one your time zone is named after). The rates come from cbu.uz, which gets nothing. Both are asked only while you look at them.
- Prayer times are worked out on this Mac, for the same city as the weather.

## Good to know

- **Light:** about 1% of one processor core while closed and 40 MB of memory, measured on a 2018 MacBook Pro.
- **Respects Reduce Motion:** the snow and the cub stay still.
- **Scriptable:** `~/Applications/Kertik.app/Contents/MacOS/Kertik --status` prints the numbers and the song as JSON. `--player previous|toggle|next` controls the music.
- **Permissions:** none. Kertik asks for no camera, microphone, screen recording or accessibility access.
- **Private macOS calls:** the player and the Touch Bar use some, because macOS has no public ones for this. A future macOS may break those two parts.
- **Tested on one Intel Mac** with macOS 15 and no real notch. The build targets Apple silicon and real notches too, but I haven't tried them. [Tell me](https://github.com/green-thunder/kertik/issues) if something looks off.

## Thanks

Weather data by [Open-Meteo.com](https://open-meteo.com/) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). Rates by the [Central Bank of Uzbekistan](https://cbu.uz/).

The idea of the gauges comes from [Claude-Usage-Tracker](https://github.com/hamed-elfayome/Claude-Usage-Tracker) by Hamed Elfayome. Kertik is not made by or connected with Anthropic, Apple or Spotify.

[MIT](LICENSE)
