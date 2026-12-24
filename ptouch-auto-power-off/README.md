# ptouch-auto-power-off

Brother P-touch label printers turn themselves off when idle. The setting that
stops this is not in P-touch Editor for Mac, and the PT-P750W manual says it
can only be changed over USB with a separate utility. This script sends the
setting from a Mac over Wi-Fi. It uses only tools that ship with macOS.

## Use

Switch the printer on, then find its name:

```sh
./ptouch-auto-power-off.sh -l
```

Turn auto power off off:

```sh
./ptouch-auto-power-off.sh BRW0123456789AB.local off
```

Or set a time, in multiples of 10 minutes:

```sh
./ptouch-auto-power-off.sh BRW0123456789AB.local 240
```

This sets the timer for the AC adapter. The battery has its own timer: add
`-b` to set that one. Add `-n` to see the bytes without sending them.

## Status

Tried on one printer, a PT-P750W with firmware 1.17. It accepts the command,
but it does not report the setting back over Wi-Fi, so the script cannot
confirm the change. A test that the printer stays on past its longest timer
is still running.

Other P-touch models with Wi-Fi may use the same command. The script checks
over SNMP that the printer is in the P-touch (PT) series, because QL label
printers use a different format.

## Command format

| Bytes | Meaning |
|---|---|
| `1B 40` | Reset the command parser |
| `1B 69 61 01` | Accept raster commands |
| `1B 69 55 41` | Auto power off setting |
| `00` | Write (`01` reads, over USB) |
| `00` or `01` | AC adapter or battery |
| `00` to `48` | Time in units of 10 minutes; `00` is off |

The bytes go to TCP port 9100. The format comes from the print library in
P-touch Editor 5.3.24 for Mac, and Brother's Printer Setting Tool 1.6 for
Windows builds the same command.

This project is not affiliated with Brother.
