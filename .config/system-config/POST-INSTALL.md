# After the install: what no script can do

`~/.config/system-config/setup` restores the desktop, the packages, the system settings and the apps it can
download safely. This page is the rest, in order. Each step says why it's manual.

Before anything: install Arch with an **encrypted disk** (LUKS, ext4 inside), the way this laptop is set
up. Then run the three commands at the top of `setup`.

## 1. AUR apps (by hand, on purpose)

The AUR has had malicious packages (2026), so each one is reviewed before building:

```
yay -G <name>        # get the build script
less <name>/PKGBUILD # read it: sources should be the vendor's own site
yay -S <name>
```

The list is in `~/.config/system-config/packages/aur.txt`: 1password, brlaser (Brother printer driver),
google-chrome, insync, spotify, sublime-text-4, ttf-apple-emoji, yay-bin, zoom.

## 2. Boot (the disk is different on every laptop)

`setup` created `/etc/kernel/cmdline` and `/etc/kernel/cmdline-lts` from the options this laptop booted
with. Check they name the encrypted disk (`cryptdevice=…` or `rd.luks…`), then build the boot images:

```
cat /etc/kernel/cmdline
sudo mkinitcpio -P
```

Start straight from the firmware, without a boot menu (like this laptop): add both entries, newest kernel first.
`/dev/nvme0n1` and partition `1` are the disk and its EFI partition: check with `lsblk`.

```
sudo efibootmgr --create --disk /dev/nvme0n1 --part 1 --label "Arch Linux (LTS)" --loader '\EFI\Linux\arch-linux-lts.efi'
sudo efibootmgr --create --disk /dev/nvme0n1 --part 1 --label "Arch Linux" --loader '\EFI\Linux\arch-linux.efi'
```

The LTS entry is the fallback: if an update ever breaks the main kernel, pick it from the firmware's boot
menu (F12 on a ThinkPad). The rEFInd menu (`~/.config/refind`) is optional, and its `refind.conf` names
this laptop's disk: change the PARTUUID before using it.

## 3. Hibernation (the swap file and its place on the disk)

Until this is done, sleep simply stays sleep: nothing breaks. With 16 GB of memory, a 16 GB swap file:

```
sudo mkswap -U clear --size 16G --file /swapfile
echo '/swapfile none swap defaults,pri=0 0 0' | sudo tee -a /etc/fstab
sudo swapon /swapfile
sudo filefrag -v /swapfile | awk '$1=="0:" {print substr($4, 1, length($4)-2)}'   # → the offset
```

Add `resume=/dev/mapper/root resume_offset=<the offset>` to the end of `/etc/kernel/cmdline` (not the
`-lts` one: the fallback never resumes), then `sudo mkinitcpio -P` and restart.

Test it once with your work saved: `~/.config/hypr/scripts/hibernate`. When it comes back fine:

```
~/.config/hypr/scripts/hibernate --tested
```

From then on, sleep turns into hibernation later, like a Mac (`/usr/local/bin/mac-sleep`), and the
battery rule hibernates at 5 %.

## 4. This laptop's own settings

`~/.config/hypr/local.lua`:
- `LAPTOP`: the built-in screen (`hyprctl monitors` shows its name and mode)
- `KB_LAYOUT`: the keyboard layout (`latam` here)
- the Chrome profiles behind Ctrl + Alt + P (personal) and Ctrl + Alt + W (university)

Wallpaper and colours: `wallpaper ~/path/image.jpg`, then once `wallpaper --setup-login` so the login
screen follows it. Night light follows sunset in Valparaíso; living elsewhere, put your
"latitude longitude" in `~/.config/hypr/location` (e.g. `-33.05 -71.61`).

## 5. Apps to download or sign in to

- **Todoist**: download the AppImage from todoist.com/linux_app/appimage, check its SHA-512 against
  electron-dl.todoist.net/linux/latest-linux.yml, save it as `~/.local/opt/todoist/Todoist.AppImage`
  and `chmod +x` it. It updates itself.
- **Chrome**: sign in to both profiles (university = Default, personal = Profile 1). Outlook, Google
  Docs / Sheets / Slides, Jupyter and WhatsApp open as apps inside them.
- **WhatsApp**: open it, then on the phone: Linked devices → Link a device, and scan the code.
- **1Password, Insync (Google Drive), Spotify, Discord, Zoom, Claude Desktop, Claude Code**: sign in.
- **GitHub**: `gh auth login`, to push the dotfiles.
- **Files sidebar**: once Insync has synced, drag the Google Drive folder (`~/Insync/…/Google Drive`)
  into the Files sidebar. It isn't in the repo because the path contains your email address and the
  repo is public.
- **Printer**: Brother laser printers work through `brlaser` (step 1).

## 6. Check

- `Super + I`: the shortcuts list. `Super + Space`: Spotlight.
- `appup --check`: Claude Desktop, VS Code, MDHero and pandoc are current (update them with `appup`).
- `sudo nft list ruleset | head`: the firewall is on.
- `dotfiles status`: the repo sees your files, and `dotfiles save` pushes changes.
