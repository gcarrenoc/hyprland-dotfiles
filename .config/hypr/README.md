# Hyprland — "Balcony" setup

Look based on [1amSimp1e/dots](https://github.com/1amSimp1e/dots) (balcony branch), rebuilt for
Hyprland 0.57. This is the only desktop now (GNOME was removed); the login screen is SDDM with a theme that matches the lock screen.

**Super** = the Windows key. One shortcut per action. Press **Super + I** any time to see this list on screen.

## Shortcuts

Super + I lists the shortcuts Hyprland really has, each with the description it has in the config (`KEY("Section", "What it does")` in `hyprland.lua`, `local.lua`, `snap.lua`). The tables below say the same with more detail; before every commit a test checks that they list the same keys with the same words, so **a new or changed shortcut needs its row here too**.

### Apps

| Keys | Action |
|---|---|
| `Super + T` | Terminal (Alacritty + Fish) |
| `Alt + Enter` | Floating terminal |
| `Super + Tab` | Window switcher: most recent first, previous window pre-selected (`Super + Tab` → `Enter` flips back) |
| `Super + Space` | **Spotlight** (opens as a search bar; type and the rest unfolds, or press `↓` for apps and recent files; wildcards find files: `*.pdf`, `week_?.ipynb`, `*report*`, `calculus *.pdf`, `inf285/*.ipynb`; results update as you type, in sections): **Top Hit** (a calculation like `100-36` or `5 km to mi`, else what you picked before for a similar search — it learns — else the best match) · **Applications** (also found by what they do, e.g. "browser") · **System** (lock, sleep, restart, shut down, log out, Wi-Fi, Bluetooth, Night Light, Do Not Disturb, Keep Awake, power mode, screenshot, empty trash, displays, notifications, clipboard, shortcuts) · **Documents · Folders · Images · Files** · **Search** the web / inside documents. **Quick Look** on the right: PDF first page, images, text, folder contents, details. **Enter** = open / go to the app / copy the result / run the action (restart, shut down, log out and empty trash ask for a second Enter) · **Shift + Enter** = app: new window · file: show in folder · **Ctrl + Enter** = search inside documents · **Esc** or Super + Space again closes |
| `Super + E` | Files (Nautilus) |
| `Ctrl + Alt + P` | Chrome — personal profile |
| `Ctrl + Alt + W` | Chrome — University profile |
| `Super + .` | Emoji picker (Smile) |
| `Super + V` | Clipboard history (`Enter` copy · `Alt + Delete` clear) |
| `Super + I` | This list of shortcuts (type to filter, `Esc` closes) |

### 1Password

| Keys | Action |
|---|---|
| `Ctrl + Shift + Space` | Quick Access |
| `Super + Shift + P` | Show / hide 1Password |
| `Super + Alt + P` | Lock 1Password |

### Windows

| Keys | Action |
|---|---|
| `Super + Q` | Close window |
| `Super + Shift + Q` | Quit the app, like Cmd + Q on a Mac: closes all its windows and stops it in the tray too (an app asking to save is left alone) |
| `Super + Enter` | **Adjustment mode**, like Pop!_OS (the window gets a white border, the others dim): `H J K L` / arrows move the window (halves, then corners) · `Shift` + direction resizes · `Ctrl` + direction swaps with the neighbour · `0` resets sizes · `Enter` done · `Esc` undo. Finishes by itself after 10 s without a key |
| `Super + Ctrl + ← / →` | Snap to the left / right half |
| `Super + O` | Side by side ↔ stacked (windows that aren't snapped, this workspace) |
| Drag a window to a screen edge | **Snap it, like Magnet:** left / right edge = half, corner = quarter, top = whole screen, bottom = a third (under the pointer). A preview shows where it goes. **The other windows re-fit into the space that's left.** Dragged away from its zone, a window joins the others again |
| `Super + H / J / K / L` | Focus left / down / up / right |
| `Super + G` | Float / tile |
| `Super + M` | Maximize (keeps the bar) and back, from anywhere: a snapped window returns to its zone |
| `Super + Shift + F` | Real fullscreen |
| `Super + P` | Displays: Extend · Mirror · External only · Laptop only (also pops up when you plug in a monitor / projector; unplug the last one and the laptop's screen comes back) |
| `Super + left-drag` | Move window with the mouse (works on any window, also those without a title bar, like the terminal) |
| Drag the gap between two windows | Resize: moves that divider, both sides follow (like split view on a Mac) |
| `Super + right-drag` | Resize: the edges nearest the pointer follow it (floating windows: their own size) |

### Workspaces

| Keys | Action |
|---|---|
| `Super + 1 … 9, 0` | Go to workspace 1 … 10 (past the last one: a new workspace at the end) |
| `Super + Shift + H / L` | Send the window to the previous / next workspace |
| `Super + Shift + 1 … 9, 0` | Send window to workspace 1 … 10 (past the last one: one new workspace; stay here) |
| `Super + Ctrl + H / L` | Previous / next workspace (next at the end = add a new one) |
| `Super + +` | New empty workspace right after this one, and go there (on the last one: at the end) |
| `Super + Ctrl + Q` | Remove the current workspace (its windows move to the previous one; the rest shift down) |
| `Super + scroll` | Next / previous workspace (same rule) |
| 4-finger swipe ← → | Next / previous workspace (same rule) |
| Drag a file to a screen edge | Go to the previous / next workspace (hold ½ s at the left / right edge; also text, images, links). Drop it in an app there, like macOS. Keep holding to go on. Only existing workspaces; edges shared with another screen aren't used |
| Drag a file onto a bar number | Go to that workspace (hold ½ s over its button on the bar; it lights up). Drop it in an app there |

### Screenshots & tools

| Keys | Action |
|---|---|
| `Print` | **Screenshot tool** (like GNOME): the screen freezes; choose **Selection** (drag; move or resize it; remembered), **Screen** or **Window** (click one; saved with its rounded corners), **photo or video**, pointer on/off; the round button, Enter or Space captures, **Ctrl + C** copies only (no file), Esc closes. Keys inside: S · C · W · V (video) · P (pointer) · **arrows** move the selection 1 px (Shift: 10 px), **Alt + arrows** resize it. Video: **sound** buttons for the computer's sound and/or the microphone (both are mixed); hardware-encoded (light on battery). No coloured window borders in the pictures. Recording: red dot **with the elapsed time** on the bar, click it or press Print to stop (`~/Videos/Screencasts`) |
| `Shift + Print` | Whole screen at once (saved and copied) |
| `Alt + Print` | The active window at once, with its rounded corners |
| `Super + Shift + A` | Select an area → annotate / save in Swappy (`Esc` cancels) |
| `Super + Shift + C` | Colour picker (copies the hex code) |

### Session

| Keys | Action |
|---|---|
| `Super + Escape` | Lock screen |
| `Super + Shift + E` | Power menu (lock, suspend, hibernate, log out, restart, shut down) |
| `Super + N` | Notification Center (open / close) |
| `Super + Shift + N` | Clear all notifications |

### Panels

| Keys | Action |
|---|---|
| `Super + Ctrl + W` | Wi-Fi panel |
| `Super + Ctrl + B` | Bluetooth panel |
| `Super + Ctrl + S` | Sound panel |
| `Super + Ctrl + D` | Brightness and night light panel |
| `Super + Ctrl + P` | Battery, power mode and Caffeinate panel |

### Laptop keys

Volume, mute, mic mute, brightness and media (play/pause/next/previous) keys work as usual and
show a small pop-up. They also work on the lock screen.

### PDF viewer (Zathura)

Inside Zathura (`~/.config/zathura/zathurarc`).

| Keys | Action |
|---|---|
| `j` / `k` or `↓` / `↑` | Scroll down / up |
| `J` / `K` | Next / previous page |
| `Space` / `Shift + Space` | One screen down / up |
| `gg` / `G` | First / last page |
| `25G` | Go to page 25 (any number) |
| `Ctrl + o` / `Ctrl + i` | Jump back / forward (after a link or jump) |
| `+` / `-` or `Ctrl + scroll` | Zoom in / out |
| `=` | Actual size (100 %) |
| `s` / `a` | Fit width / fit whole page |
| `w` | Single page / continuous |
| `d` | Two pages side by side |
| `r` | Rotate |
| `Ctrl + r` | Dark reading mode (images keep their colours) |
| `F11` / `F5` | Fullscreen / presentation mode |
| `/` or `?` | Search forward / backward |
| `n` / `N` | Next / previous match |
| `Tab` | Table of contents (`Enter` opens a chapter) |
| `f` | Follow a link (type its number) |
| `m` + letter / `'` + letter | Set a mark / jump back to it |
| `Ctrl + c` | Copy the text selected with the mouse |
| `R` | Reload the file |
| `q` | Quit |

## The bar (Waybar)


Icons: [Font Awesome 7](https://fontawesome.com) (Arch package `otf-font-awesome`), also in the panels, menus, Spotlight and lock screen. Icon size = 94.7 % of the text size (17 px in 18 px text), so icons and digits share one centre. App icons next to the workspace numbers are the apps' own logos where a font has one (Font Awesome Brands, else the Nerd Font).

| Item | Click |
|---|---|
| Telescope | Spotlight (`Super + Space`) |
| 1 · 2 · 3 … | Workspaces, each with icons of the apps running on it — the current one is highlighted; click to switch, scroll to move |
| + | Add a new empty workspace at the end and go there |
| Amber icons | Shown only when something isn't as usual: crossed-out bell = do not disturb, cup = Caffeinate, leaf = power saver, rocket = performance. Click: Battery panel |
| Wi-Fi | **Wi-Fi panel:** on / off, networks (click to join; type the password if it is new — university networks like eduroam, USM or DI-Alumnos ask for your **user name and password** right there; "Advanced…" for other sign-in methods); **Other network…** joins a hidden network (name, security, password); networks with a **login page** (hotels, airports) open it by themselves, like macOS, with a notification to reopen it, details, disconnect, forget, cable, VPN, network settings. Click again, click outside or Esc closes. Middle-click opens `nmtui` |
| Bluetooth | **Bluetooth panel:** on / off, your devices (click to connect; `…` to disconnect or forget; battery when known), nearby devices (click to pair, codes are shown there), blueman. Muted = off |
| Speaker | **Sound panel:** output and microphone (volume, mute, device), now playing, volume of each app. Click again, click outside or Esc closes · `m` mutes. Right-click mutes · scroll changes volume · middle-click opens the full mixer |
| Sliders | Only while the **Moondrop Dawn Pro** DAC is plugged in. Click: **DAC panel** — **gain** (low / high), the DAC's own **volume**, its **light** on / off and the five **digital filters**. The DAC forgets its settings when unplugged, so gain, filter and light are **sent back on every plug-in** (volume isn't, so it never comes back loud). Terminal: `~/.config/hypr/scripts/dawn` (`dawn gain high`, `dawn filter 2`, `dawn led off`…). Dim = plugged in but not answering |
| Sun | **Brightness panel:** screen brightness and **night light** (on / off, warmth). Night light **turns on at sunset and off at sunrise automatically** (Valparaíso, or `latitude longitude` in `~/.config/hypr/location`; recalculated daily); what you choose by hand stays until the next one. Scroll changes the brightness |
| Battery | Always shows the percentage (the icon fills as it charges; bolt while charging, plug when plugged in but not charging). Click: **Battery panel** — time left, **Charge to 100%** (turns the 80 % charge limit off until you switch it back), **power mode** (power saver · balanced · performance), **Caffeinate** (keep awake: until turned off, 30 min … 5 h), power in use, health and cycles, charge limit. Click again, click outside or Esc closes |
| Date | Today's date · hover for a calendar |
| Time | The time · click: **Notification Center** — **do not disturb** on top, then your notifications as cards, one per notification or one stack per app (click a stack to expand it; ✕ dismisses; `Super + Shift + N` clears all). While do not disturb is on, notifications skip the pop-up and go silently to the Center, and they stay there when you turn it off; volume / brightness pop-ups and critical alerts (low battery) still show |
| Power | Power menu |

App indicators (1Password, Insync, ZapZap…) are hidden behind the **‹** arrow on the right of the bar: click it to show or hide them.

## Automatic behaviour

- **Empty workspaces disappear:** as soon as you're not on an empty workspace it's removed and the ones after it shift down (like GNOME). The one you're on stays even when empty, so you can open something there.
- **Idle:** screen dims (to half of what it is, never brighter) at 4.5 min, locks at 5 min, turns off at 5.5 min, sleeps at 15 min **on battery only**: on the charger it keeps working
 . Videos and `caffeinate` prevent it.
- **Lid / sleep:** music and videos are paused and the screen is locked before sleeping (they stay paused when you wake up). **Sleep → hibernate:** like a Mac, after 24 h asleep (battery above 50 %), 3 h (50 % or less), 30 min (20 % or less) or at once (5 % or less) everything is saved to the disk and the laptop turns off, so a long sleep can't empty the battery or lose your work; opening the lid then shows the disk password, and your windows come back without a second password (`/usr/lib/systemd/system-sleep/one-password`; plain sleep still shows the lock screen). On the charger it just stays asleep. Same for the lid, a short press of the power button (`/etc/systemd/logind.conf.d/20-power-button.conf`), the idle timer, the power menu and Spotlight's sleep (`/usr/local/bin/mac-sleep`: the timings are at the top; `/etc/systemd/logind.conf.d/10-lid-hibernate.conf`; log: `journalctl -t mac-sleep`).
- **Touchpad:** tap = click. **Right click = two fingers** (tap or press with two fingers); a one-finger press is a left click anywhere on the pad, including the bottom-right corner. Three-finger tap = middle click. Scrolling is natural (content follows your fingers).
- **Workspaces are a row** (like GNOME / macOS Spaces): workspaces 1 … N (up to 10) always exist, **empty ones disappear** once you leave them, there are never gaps, and N is remembered across logins. Add one with **+** or by going past the end. Keys, Super+scroll, the 4-finger swipe and the bar all follow the same rule. Logic: `~/.config/hypr/workspaces.lua`. With several screens each workspace stays on its screen and nothing is renumbered.
- **Night light:** on at sunset, off at sunrise (timer `nightlight-auto.timer`, checks every 5 min). Location for the sun times: `LAT/LON` in `~/.config/hypr/scripts/suntimes`.
- **Battery:** power saver plan at 20 % (your previous plan comes back when you plug in, unless you changed it yourself), notification at 15 %, urgent one at 8 % (both also in do not disturb), hibernates at 5 % (tested and on since 2026-12-07) (`power-watch.timer`, every minute). On battery the blur is lighter (1 pass) to save power; on the charger it's back to 3.
- **App activation:** clicking a notification or link takes you to that app's window, switching workspace if needed.
- **If something crashes:** the bar, Spotlight, the panels, wallpaper, idle/lock and clipboard history are systemd user services and restart by themselves (`systemctl --user status waybar`).
- **Hibernation:** everything is saved to `/swapfile` on the encrypted disk (16 GB; zram is still used first) and the laptop turns off; on start, unlock the disk as usual and it all comes back. Power menu or Spotlight. The LTS boot entry never resumes: it is the fallback. Don't start Windows and change the shared boot partition with it hibernated if you can avoid it (it is unmounted first, just in case).
- **Firewall:** nothing from the network gets in unless this laptop started it (`/etc/nftables.conf`; mDNS allowed so printers and TVs are found; for a hotspot see the notes in the file).
- **App updates:** Claude Desktop, VS Code, MDHero and pandoc update only when you run `appup` (`appup --check` only looks); every download is verified first. Claude Desktop and VS Code use the new version from their next start. System apps: `pacman -Syu`; AUR: `yay`; Flatpak: `flatpak update`.
- **Apps at login:** Everything in `~/.config/autostart` (1Password, Insync,
  Bluetooth, network applet).

## Terminal (colours follow the wallpaper)

Alacritty with Fish. Each `Super + T` opens a new terminal window.

| Keys | Action |
|---|---|
| `Ctrl + Shift + C` / `V` | Copy / paste |
| `Ctrl + Shift + F` | Search the output |
| `Ctrl + +` / `-` / `0` | Bigger / smaller / normal text |

## Wallpaper & colours

Everything follows the wallpaper's colours: bar, window borders, launcher & menus,
notifications, lock screen, password dialog, PDF viewer and terminal.

| Command | What it does |
|---|---|
| `wallpaper ~/path/image.jpg` | Set the wallpaper and recolour the whole theme from it, login screen included |
| `~/.config/hypr/scripts/theme --show` | See the colours taken from the wallpaper (swatches in the terminal), without changing anything |
| `~/.config/hypr/theme-overrides.json` | Your own colour for one wallpaper: `{ "image.jpg": { "menus": "#5c97ae" } }` gives Spotlight, the panels, menus and notifications that colour (tint and buttons); the bar and borders stay automatic. Then `wallpaper ~/.local/share/backgrounds/image.jpg` |
| `wallpaper --setup-login` | Once: let the login screen follow the wallpaper too (asks for your password once; afterwards every `wallpaper` updates it) |
| `wallpaper` | Show the current wallpaper |

How the colours are picked: the image's most vivid colour sets the **main hue** (dark tinted
bar, tinted light menus, terminal background); its **complementary colour** is the accent
(window border, "on" states of caffeinate / night light). Changing the wallpaper in any other
way is picked up at the next login. Generator: `~/.config/hypr/scripts/theme`.

## Backup (dotfiles)

Your config is versioned in Git (`~/.dotfiles`, files stay in place) and pushed to the **public** GitHub repo **gcarrenoc/hyprland-dotfiles**. New machine: `~/.config/system-config/setup`, then the manual steps in `~/.config/system-config/POST-INSTALL.md` (boot entry, hibernation, AUR apps, sign-ins).

| Command | What it does |
|---|---|
| `dotfiles save "message"` | Save every change (with copies of system files and the package lists), **scan for secrets**, **check and test**, and push to the public GitHub repo; stops if something looks private or broken |
| `dotfiles-scan --all` | Check every tracked file for secrets (your own private words: `~/.config/dotfiles-private`, never tracked) |
| `dotfiles-check` | What runs before every commit: syntax of every script, `shellcheck`, `ruff` (rules: `~/.config/ruff/ruff.toml`) and the tests in `~/.config/hypr/tests` (snapping, workspaces, and this README against the shortcuts) |
| `dotfiles status` / `dotfiles diff` | What changed since the last save |
| `dotfiles log` | History |
| `dotfiles restore <file>` | Undo changes to a file |
| `dotfiles add <file>` | Start tracking a new file |

**Sharing it:** someone else installs it with `~/.config/dotfiles/install` from a normal clone; they choose parts (core desktop, terminal, PDF, my apps…) and never get my personal files. The parts and their files are listed in `~/.config/dotfiles/components`: **when you add a new app or config, add it there too** so others can get it. Everything about my laptop or me (screen, keyboard, my own shortcuts) goes in `~/.config/hypr/local.lua`, not `hyprland.lua`.

## Files

`~/.config/hypr/local.lua`: this laptop and my own shortcuts (screen, keyboard layout, Chrome profiles, 1Password, emoji picker). `hyprland.lua` loads it; the installer for other people (`~/.config/dotfiles/install`) never copies it.

| What | Where |
|---|---|
| Hyprland (keys, look, rules) | `~/.config/hypr/hyprland.lua` — saved changes apply instantly; no-gap workspace logic in `~/.config/hypr/workspaces.lua` |
| Wallpaper & colours | `wallpaper <image>`; generated colour files: `waybar/colors.css`, `hypr/colors.lua`, `rofi/colors.rasi`, `swaync/colors.css`, `hypr/hyprlock-colors.conf`, `hypr/hyprtoolkit.conf` (password dialog), `zathura/colors` (PDF viewer), `alacritty/wallpaper-colors.toml` |
| Lock screen / idle timings | `~/.config/hypr/hyprlock.conf`, `~/.config/hypr/hypridle.conf` |
| Screen scale | Laptop at **1.25** (fractional, 1536×960 logical): `LAPTOP` in `~/.config/hypr/local.lua` (`scripts/display` uses it too). XWayland apps aren't upscaled (that blurs them): rofi menus get the screen's dpi from `scripts/menu` |
| Boot menu | **rEFInd** (graphical: Arch · Windows 11 · reboot / shut down / firmware), [Brad's rEFInd theme](https://github.com/toptensoftware/brads-refind-theme) (copy in `~/.config/refind/themes/`). Menu: `~/.config/refind/refind.conf`; after editing either run `refind-theme` (installs to the EFI partition, asks for the password). Arch submenu (F2): LTS kernel, boot messages. Fallback: F12 → *Linux Boot Manager* (systemd-boot). |
| Helper scripts | `~/.config/hypr/scripts/` (spotlight, launcher (app library), windows, keybinds, display, power-watch, nightlight + suntimes, osd, screenshot, clipboard, powermenu, dawn (DAC)) |
| Bar | `~/.config/waybar/config.jsonc`, `~/.config/waybar/style.css` |
| Launcher / power menu | `~/.config/rofi/` |
| Notifications | `~/.config/swaync/config.json` + `style.css` (swaync: pop-ups + Notification Center) |
| Terminal (Hyprland only) | `~/.config/alacritty/balcony.toml` (frosted window) + colours generated from the wallpaper by `~/.config/hypr/scripts/terminal-colors` (runs at login; run it by hand after changing the wallpaper) |
| Session environment | `~/.config/uwsm/env-hyprland` |
| Login screen (SDDM) | theme source `~/.config/hypr/sddm-theme/` (installed to `/usr/share/sddm/themes/hyprlock-match`), config `/etc/sddm.conf.d/10-hyprlock.conf` |

Check the Hyprland config for errors: `Hyprland --verify-config -c ~/.config/hypr/hyprland.lua`
