# OpenRGB

OpenRGB starts in the Plasma system tray. Its native **Profiles** menu loads
saved lighting profiles; **Lights Off** switches the lights off.

Home Manager merges `RGSwap = true` for the four exposed ASRock headers into
OpenRGB's writable JSON settings. This corrects the observed red/green inversion
without changing the RAM colors. Quit OpenRGB before rebuilding, then reopen it
so it reads the updated settings. Profiles should use normal RGB colors, not
manually swapped colors.

The popup-only visibility setting targets the current tray containment
(`Containments/2/Applets/7`). If the panel is recreated, update this path from
`~/.config/plasma-org.kde.plasma.desktop-appletsrc`.

`profiles/Lights on.orp` is a snapshot of the saved lighting profile. Home Manager
copies it into `~/.config/OpenRGB/` only when missing, keeping it writable and
preserving subsequent changes made in OpenRGB.

After editing the profile, refresh the repository snapshot with:

```sh
cp ~/.config/OpenRGB/'Lights on.orp' modules/openrgb/profiles/
```

Run this command from the repository root. New profiles also need a corresponding
copy step in `default.nix` to restore them on a fresh installation.
