# MacUp

Open **MacUp** from `~/Applications` to toggle **Keep awake**, read how it works, add it to the menu bar (optionally showing only when active), open Control Center settings to add the widget, or enable **Activate at startup**. You can also open Control Center, choose Edit Controls, search for MacUp and add **Keep awake**.

By default, the login agent starts with normal sleep enabled unless **Activate at startup** is checked. When Keep awake is on, the Mac stays awake even with its lid closed. Closing the lid explicitly locks the session and sleeps the display. This uses a private login API, so verify locking and network access with a physical lid test after OS updates.

At 10% or less on battery, Keep awake turns off and stays off until you enable it again. Turn it off before putting the Mac in a bag.

## Build and install

Use macOS 26 or later, full Xcode and an Apple Development signing identity. Point DEVELOPER_DIR at Xcode's Contents/Developer directory if needed. The agent needs passwordless sudo for exactly these commands, already configured on the original Mac by Power Protect.

```sh
/usr/bin/pmset -a disablesleep 1
/usr/bin/pmset -a disablesleep 0
```

Run `make test` for the agent checks and `make app` to build and verify the signed app. For updates run `./control stop` first. Run `make install` and then `./control start`. The app lives in ~/Applications and the helper in ~/Library/Application Support/LidLock.

- `./control status` shows the agent and system sleep setting. SleepDisabled 1 means awake.
- `./control stop` restores normal sleep and disables the agent until restarted.
- `./control start` starts the agent and enables it at login.

The extension posts Darwin notifications to the agent. To test without the gallery, run `notifyutil -p com.osbyrne.macup.on` or `notifyutil -p com.osbyrne.macup.off` and check status after a second.
