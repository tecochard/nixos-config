{ config, lib, pkgs, ... }:

let
  # Upstream ORs the saved RGSwap flag with the hardware flag, so false cannot
  # override a controller reporting true. Honor explicit per-zone settings.
  openrgb = pkgs.openrgb.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace Controllers/ASRockPolychromeUSBController/ASRockPolychromeUSBController.cpp \
        --replace-fail \
          '((configtable[8] >> zonecnt) & 1) || rgswapconfig[zonecnt]' \
          '(device_settings.contains(json_rgswap) && device_settings[json_rgswap].contains(polychrome_USB_zone_names[zonecnt])) ? device_settings[json_rgswap][polychrome_USB_zone_names[zonecnt]].get<bool>() : ((configtable[8] >> zonecnt) & 1)'
    '';
  });
in

{
  home.packages = [ openrgb ];

  # Merge into OpenRGB's writable settings, preserving its other preferences.
  home.activation.openrgbColors = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${pkgs.python3}/bin/python3 ${./configure-colors.py} \
      ${lib.escapeShellArg "${config.xdg.configHome}/OpenRGB/OpenRGB.json"}
  '';

  programs.plasma.configFile."plasma-org.kde.plasma.desktop-appletsrc".
    "Containments/2/Applets/7/General".hiddenItems = "openrgb";

  # Seed writable profiles on a new installation without replacing local edits.
  home.activation.openrgbProfiles = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -e ${lib.escapeShellArg "${config.xdg.configHome}/OpenRGB/Lights on.orp"} ]; then
      run ${pkgs.coreutils}/bin/install -Dm644 \
        ${lib.escapeShellArg (toString ./profiles + "/Lights on.orp")} \
        ${lib.escapeShellArg "${config.xdg.configHome}/OpenRGB/Lights on.orp"}
    fi
  '';

  # OpenRGB's native tray menu includes all saved profiles.
  xdg.configFile."autostart/openrgb.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=OpenRGB
    Comment=RGB lighting profiles in the system tray
    Exec=${openrgb}/bin/openrgb --startminimized --noautoconnect
    Icon=OpenRGB
    Terminal=false
  '';
}
