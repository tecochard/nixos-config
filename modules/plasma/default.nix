{ pkgs, ... }:

let
  wallpaper = ../../assets/Chants_Of_Sennaar_2023-09-07_17-31-31.jpg;
  gamepadPython = pkgs.python3.withPackages (ps: [ ps.pyudev ]);
  steamLibraryPython = pkgs.python3.withPackages (ps: [ ps.pygobject3 ]);
  steamLibrary = pkgs.writeText "steam-big-picture-library.py" ''
    import re
    import time
    from collections import deque

    import gi

    gi.require_version("Atspi", "2.0")
    from gi.repository import Atspi, GLib


    def descendants(root, max_depth):
        nodes = deque([(root, 0)])
        while nodes:
            node, depth = nodes.popleft()
            yield node
            if depth < max_depth:
                for index in range(node.get_child_count()):
                    child = node.get_child_at_index(index)
                    if child is not None:
                        nodes.append((child, depth + 1))


    def big_picture_document():
        for app in descendants(Atspi.get_desktop(0), 1):
            if app.get_name() != "Chromium":
                continue
            for node in descendants(app, 3):
                if node.get_role() == Atspi.Role.DOCUMENT_WEB:
                    name = " ".join(node.get_name().casefold().split())
                    if name in ("steam big picture mode", "steam : mode big picture"):
                        return node
        return None


    def all_games_tab(document):
        for node in descendants(document, 24):
            if node.get_role() == Atspi.Role.PAGE_TAB and node.get_state_set().contains(
                Atspi.StateType.SHOWING
            ):
                name = " ".join(node.get_name().casefold().split())
                if re.fullmatch(r"(all games|tous vos jeux)( [\d .,]+)?", name):
                    return node
        return None


    current_document = None
    deadline = 0
    next_library_request = 0


    def open_library_on_start():
        global current_document, deadline, next_library_request

        try:
            document = big_picture_document()
            now = time.monotonic()
            if document != current_document:
                current_document = document
                deadline = now + 30
                next_library_request = now

            if document is None or now >= deadline:
                return GLib.SOURCE_CONTINUE

            tab = all_games_tab(document)
            if tab is not None:
                if tab.get_state_set().contains(Atspi.StateType.SELECTED):
                    deadline = 0
                else:
                    tab.do_action(0)
            elif now >= next_library_request:
                # This URI opens the library; the accessible tab selects All Games.
                GLib.spawn_async(
                    [
                        "/run/current-system/sw/bin/steam",
                        "steam://open/library/collection/all-games",
                    ]
                )
                next_library_request = now + 5
        except GLib.Error:
            # Steam may close or rebuild the window while its tree is being read.
            pass

        return GLib.SOURCE_CONTINUE


    Atspi.init()
    GLib.timeout_add_seconds(1, open_library_on_start)
    GLib.MainLoop().run()
  '';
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

  systemd.user.services.steam-big-picture-library = {
    Unit = {
      Description = "Select All Games when Steam Big Picture opens";
      After = [ "graphical-session-pre.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Environment = "GI_TYPELIB_PATH=${pkgs.at-spi2-core}/lib/girepository-1.0:${pkgs.gobject-introspection}/lib/girepository-1.0";
      ExecStart = "${steamLibraryPython}/bin/python3 ${steamLibrary}";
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
