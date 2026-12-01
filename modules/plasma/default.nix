{ pkgs, ... }:

let
  wallpaper = ../../assets/Chants_Of_Sennaar_2023-09-07_17-31-31.jpg;
  gamepadPython = pkgs.python3.withPackages (ps: [ ps.pyudev ]);
  switchProPython = pkgs.python3.withPackages (ps: [
    ps.evdev
    ps.pyudev
  ]);
  switchProCapture = pkgs.writeText "switch-pro-capture.py" ''
    import asyncio
    import errno

    import pyudev
    from evdev import InputDevice, ecodes


    async def watch():
        loop = asyncio.get_running_loop()
        context = pyudev.Context()
        monitor = pyudev.Monitor.from_netlink(context)
        monitor.filter_by(subsystem="input")
        monitor.start()
        controllers = {}
        capture_task = None

        async def capture():
            try:
                spectacle = await asyncio.create_subprocess_exec(
                    "/run/current-system/sw/bin/spectacle", "--background", "--fullscreen"
                )
                await spectacle.wait()
            except OSError as error:
                print(error, flush=True)

        def detach(path):
            controller = controllers.pop(path, None)
            if controller is not None:
                loop.remove_reader(controller.fd)
                controller.close()

        def read(controller):
            nonlocal capture_task
            try:
                for event in controller.read():
                    # The Nintendo kernel driver maps Capture to BTN_Z.
                    if (event.type, event.code, event.value) == (ecodes.EV_KEY, ecodes.BTN_Z, 1):
                        if capture_task is None or capture_task.done():
                            capture_task = loop.create_task(capture())
            except BlockingIOError:
                pass
            except OSError as error:
                if error.errno != errno.ENODEV:
                    print(error, flush=True)
                detach(controller.path)

        def attach(device):
            path = device.device_node
            if not path or path in controllers or not device.sys_name.startswith("event"):
                return
            if device.properties.get("ID_INPUT_JOYSTICK") != "1":
                return
            parent = device.find_parent("hid")
            # Match the physical Nintendo Switch Pro Controller, over USB or Bluetooth.
            if parent is None or not parent.sys_name.partition(".")[0].endswith(":057E:2009"):
                return
            try:
                controller = InputDevice(path)
            except OSError as error:
                print(error, flush=True)
                return
            controllers[path] = controller
            loop.add_reader(controller.fd, read, controller)

        def hotplug():
            while (device := monitor.poll(timeout=0)) is not None:
                if device.action == "add":
                    attach(device)
                elif device.action == "remove":
                    detach(device.device_node)

        loop.add_reader(monitor.fileno(), hotplug)
        for device in context.list_devices(subsystem="input"):
            attach(device)
        await asyncio.Future()


    asyncio.run(watch())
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

  systemd.user.services.switch-pro-capture = {
    Unit = {
      Description = "Take a Plasma screenshot with the Switch Pro Capture button";
      After = [ "graphical-session-pre.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${switchProPython}/bin/python3 ${switchProCapture}";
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
