{ pkgs, ... }:

let
  wallpaper = ../../assets/Chants_Of_Sennaar_2023-09-07_17-31-31.jpg;
  gamepadPython = pkgs.python3.withPackages (ps: [ ps.pyudev ]);
  steamOnGamepad = pkgs.writeText "steam-on-gamepad.py" ''
    import subprocess

    import pyudev


    def controller_path(device):
        if not device.sys_name.startswith("event"):
            return None
        if device.properties.get("ID_INPUT_JOYSTICK") != "1":
            return None
        # Ignore virtual controllers created by Steam and other remappers.
        if device.device_path.startswith("/devices/virtual/input/"):
            return None
        parent = device.find_parent("hid") or device.parent
        return parent.device_path


    def open_big_picture():
        # Keep Steam independent of the watcher so restarting it leaves games running.
        subprocess.run(
            [
                "${pkgs.systemd}/bin/systemd-run",
                "--user", "--collect", "--quiet",
                "/run/current-system/sw/bin/steam", "steam://open/bigpicture",
            ],
            check=False,
        )


    context = pyudev.Context()
    monitor = pyudev.Monitor.from_netlink(context)
    monitor.filter_by(subsystem="input")
    monitor.start()

    # Subscribe before enumerating to catch connections during session startup.
    connected = {}
    for device in context.list_devices(subsystem="input"):
        controller = controller_path(device)
        if controller is not None:
            connected[device.device_path] = controller
    if connected:
        open_big_picture()

    for device in iter(monitor.poll, None):
        if device.action == "remove":
            connected.pop(device.device_path, None)
        elif device.action == "add":
            controller = controller_path(device)
            if controller is not None:
                already_connected = controller in connected.values()
                connected[device.device_path] = controller
                if not already_connected:
                    open_big_picture()
  '';
in
{
  programs.plasma.enable = true;
  programs.plasma.workspace.wallpaper = wallpaper;
  programs.plasma.input.keyboard.numlockOnStartup = "on";
  programs.plasma.shortcuts.ksmserver."Lock Session" = [ "Screensaver" ];
  programs.plasma.hotkeys.commands.suspend = {
    name = "Suspend";
    key = "Meta+L";
    command = "${pkgs.systemd}/bin/systemctl suspend";
  };

  systemd.user.services.steam-on-gamepad = {
    Unit = {
      Description = "Open Steam Big Picture when a game controller connects";
      After = [ "graphical-session-pre.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${gamepadPython}/bin/python3 ${steamOnGamepad}";
      Restart = "on-failure";
      RestartSec = 2;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  systemd.user.services.plasma-apply-wallpaper = {
    Unit = {
      Description = "Apply Plasma wallpaper after the graphical session starts";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStartPre = "${pkgs.coreutils}/bin/sleep 3";
      ExecStart = "${pkgs.writeShellScript "plasma-apply-wallpaper" ''
        exec /run/current-system/sw/bin/plasma-apply-wallpaperimage "${wallpaper}"
      ''}";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
