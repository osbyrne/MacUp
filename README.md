# Wake Mac

LidLock runs as a macOS LaunchAgent. It locks the session and turns off the display on lid closure. While running, it disables system sleep even with the lid open, except on battery at 10% or below.

## Build and run

Use the Xcode command line tools. The service needs passwordless sudo for exactly these two commands, already configured on the original Mac by Power Protect.

```sh
/usr/bin/pmset -a disablesleep 1
/usr/bin/pmset -a disablesleep 0
```

Run `make test` to compile and check the battery policy, control script and launch configuration. For an update, run `./control stop` before `make install`, then `./control start`. Installation copies the runtime files into Application Support and the agent into LaunchAgents.

- `./control status` shows the service and system sleep setting.
- `./control stop` restores normal sleep and disables automatic startup until restarted.
- `./control start` starts the service and enables it at login.

Stop the service before carrying the Mac in a bag. The lock function uses a private macOS API. After OS updates, verify locking and network access with a physical lid test.
