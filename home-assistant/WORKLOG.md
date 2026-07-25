# Worklog

Traceability for work done on the Home Assistant system. A new entry goes **on top**
after a task is finished — what was asked, what was done, how it was verified and what
is still open. The point is that a later session can understand the current state
without reading old conversations.

Changes to the configuration itself are tracked in git. What goes here is the decision
and the context — why it was done this way and what was rejected, which git does not
remember.

---

## 2026-07-25 — Bluetooth dongle not passed through to the VM

**Task:** the Bluetooth integration kept logging `Bluetooth adapter None with address
10:7C:61:2D:18:CA not found`. The adapter never reached Home Assistant.

**Cause:** `VBoxManage list usbhost` reported the ASUS USB-BT500 in state `Busy` — the
Windows class driver `BTHUSB` binds to it during enumeration and does not release it on
request. The machine filter had always been correct; there simply was no free device to
capture. Control observation: the Zigbee stick is also `Busy` while the VM is off, yet
it gets captured fine, because the CH340 serial driver does release the device when
asked. That is the whole difference.

**Done** (all on the host, nothing in the HA configuration):

- Global VirtualBox USB filter index 0, action `Hold`, for `0b05:190e` — Windows no
  longer reaches the device, which settles in `Held` instead of `Busy`
- New script `D:\Projects\HomeAssistant\Scripts\Attach-BT-Dongle.ps1` — attaches when
  `Held`, stays silent when `Captured`, matches the device by VID/PID rather than UUID
- New task `Attach HA Bluetooth Dongle` — 2 minutes after boot, then every 10 minutes

**Rejected and why:**

- `Disable-PnpDevice` on the device — state stays `Busy`, a disabled device is not a
  free device
- Disabling the `BTHUSB` service — would have removed the need for a script, but it
  touches drivers and needs a host reboot; the Hold filter achieves the same thing far
  more reversibly
- A single at-boot task — guesswork about how long boot takes, and it does not cover a
  Home Assistant restart triggered from its own interface

**Validated live:** `Held` instead of `Busy` after release and while the VM is off ·
the script stays silent at `Captured` and creates no log file · it attaches at `Held`
and confirms the result · the task runs through Task Scheduler with `0x0`, which proved
the S4U principal reaches the VirtualBox session — that was the main uncertainty · HA
sees `hci0`.

**Result:** Bluetooth works and comes back on its own after a VM restart.

**Still open:** the boot trigger has not been verified against a real host reboot — it
shows up as an entry in `Attach-BT-Dongle-log.txt` roughly 2 minutes after boot.

**Documentation:** `D:\Projects\HomeAssistant\docs\bluetooth-usb-passthrough.md`,
including how to hand the dongle back to the host and how to remove everything.

---

## 2026-07-25 — IR blaster dropped a code when commands overlapped (`b16d0ba`)

**Task:** `Failed to send request: device did not respond` from `jimmy_home_script` and
`jimmy_home_entrance_button`. Separately, the Spotify entity was refusing `repeat_set`,
`volume_set` and `media_play`.

**Done:**

- `custom_zha_quirks/ts1201.py` — the quirk kept the pending IR message in a single
  slot and a second command overwrote it, which raised `KeyError` inside the Zigbee
  stack. Messages are now held in a queue keyed by sequence number (`queue_ir_msg` /
  `pending_ir_msg` / `release_ir_msg`), capped at 8, with graceful handling of an
  unknown sequence. `ir_msg_to_send` became an instance attribute instead of a class
  attribute.
- `scripts.yaml`, `play_spotify_playlist` — the Spotify entity loses features for a few
  seconds while the TV app takes over the session. Instead of firing into that window
  behind `continue_on_error`, the script now waits for `supported_features` to expose
  `VOLUME_SET` and `REPEAT_SET` before calling them. The `media_play` nudge is
  conditional, gated on the `PLAY` bit.
- `scripts.yaml`, `tv_screen_off` — gaps between IR commands raised from 1 s to 1.5 s.
  The code leaves the blaster in 56 byte frames and one transfer takes over a second.

**Validated:** confirmed live by the user — `tv_screen_off` works at 1.5 s, Spotify
works, `jimmy_home_script` runs `Power Command` cleanly in the log.

**Still open:** zigpy deprecation warnings about the `direction` argument in the quirk ·
corrupted `down_command` IR code, needs re-learning.

---

## 2026-07-25 — Dead Wall LED Green code and flooding TV sync (`9d28c83`)

**Task:** the `Sync TV ON/OFF` automation was flooding the system. Separately the user
asked for everything related to Wall LED GREEN to be removed.

**Done:**

- `automations.yaml` — `Sync TV ON/OFF` fired on every state change of the
  `androidtv_remote` entity, which happens often. Replaced with two triggers carrying
  explicit `to:` values.
- `automations.yaml`, `scripts.yaml` — removed the Wall LED GREEN code

**Validated:** confirmed by the user.

**Note:** later in the same session `tv_screen_off` and its related scene and automation
were reverted to their state on the `Stable` branch at explicit request. The `Stable`
branch is read-only — never write to it.
