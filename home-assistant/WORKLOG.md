# Worklog

Traceability for work done on the Home Assistant system. A new entry goes **on top**
after a task is finished — what was asked, what was done, how it was verified and what
is still open. The point is that a later session can understand the current state
without reading old conversations.

Changes to the configuration itself are tracked in git. What goes here is the decision
and the context — why it was done this way and what was rejected, which git does not
remember.

---

## 2026-08-17 — AC OFF is intermittent, not broken: the canonical frame was necessary but not sufficient

**Corrects the entry below.** That entry concluded the synthesised stop frame fixed `ac_off` on the
strength of one live success. It did not. The frame is right and it is a real improvement over the
learned capture, but the unit obeys it only part of the time, and the cause of the intermittency is
**still unknown**.

**Task:** continue from the previous entry — `script.ac_off` worked when fired from Developer Tools
but not from the watch, then stopped working from everywhere.

**Evidence** (`ts1201` debug log, 2026-08-17, every emission confirmed by the quirk's
`IR code has been sent` line, so the blaster transmitted in all of them):

| seq | time | code | result |
|---|---|---|---|
| 15 | 00:23:12 | canonical single frame | no effect |
| 16 | 00:32:16 | three frames, 8.1 ms apart | no effect |
| 17–23 | 00:37:26 – 00:38:13 | canonical single frame | **stopped the unit every time** |
| 24–29 | 00:40:41 – 00:42:59 | canonical single frame | no effect, six attempts |

seq 24 was the watch invocation and it carried the **new** code, which kills the theory that the
production `scripts.yaml` still held the old one. seq 24 also shows the blaster re-requesting chunk
position 0 and taking 2.9 s instead of the usual 0.6 s — the Zigbee link to the device is marginal,
though the transfer did complete.

**Cause: not established.** What is established is the shape of the failure. Successes and failures
arrive in **blocks of minutes**, not interleaved, with nothing changing on the Home Assistant side
between blocks. Yet inside a working burst the unit stops after 3–4 s, i.e. the second frame lands
where the first did not. So there is a per-frame random component *and* a longer-lived state in
which nothing is accepted. Both are downstream of the blaster: the code, the compression, the
transfer and the emission are all verified.

**Done:**

- `scripts.yaml` — `ac_off` is now `mode: restart` and fires the same canonical frame **eight times,
  3 s apart**, about 24 s total. Safe to repeat because `0x02` is an absolute stop rather than a
  toggle; once the unit is off the remaining frames are ignored.

**Rejected and why:**

- *Production config out of date.* Disproven — the watch's own invocation logged the new code.
- *Repeating the frame inside one emission.* A synthesised triple frame with the protocol's 8.1 ms
  inter-frame gap, 211 ms airtime against 133 ms for the working `AC ON`, transfer confirmed, was
  ignored every time. A real Fujitsu remote sends one frame per press and the receiver appears to
  treat immediate repeats as noise. Repetition has to be seconds apart, not milliseconds.
- *Marginal signal because the stop frame is short.* 65 ms against 133 ms was the leading theory and
  the triple frame refutes it: more airtime did not help at all.
- *Flap shadowing the receiver when the unit runs.* Proposed to explain why `AC ON` is always
  accepted and `AC OFF` is not. Rejected on the user's direct observation: the flap does not shade
  the sensor and was stationary during the failures.

**Validated:** live, from the watch, against a running unit. The burst stopped the AC after 3–4 s on
consecutive attempts; a later attempt failed outright. So it is a clear improvement over a single
frame and still not reliable. `scripts.yaml` parses, 38 scripts, `ac_off` structure verified.

**Result:** `AC OFF` usually works and takes up to 24 s. Not deterministic. Accepted by the user as
good enough for now.

**Still open:**

- The intermittency itself. Next lead is the Zigbee link to the blaster (the seq 24 retransmission)
  and whether emission quality degrades when the device's own link is poor — nothing else upstream
  is left to check.
- Side effect the user accepted: turning the AC back on with the remote inside the 24 s window gets
  it switched off again.
- The AC beeps when it accepts a command. That is a free discriminator between "frame not decoded"
  and "decoded but not obeyed" and has not been used yet.
- Everything listed as open in the entry below still is: mode scripts untested since the `ac_off`
  prelude was dropped, `logger.set_level` still raised for `ts1201`/`zhaquirks`/`zigpy.zcl` at
  runtime, no `climate` entity or any state feedback, four dead Tuya `scene.ac_*` registry entries.

---

## 2026-08-16 — AC OFF never worked because the blaster's own recording of the code is unusable

**Task:** `script.ac_off` does not switch the living room AC off. `ac_on` and the four mode
scripts work. Review everything related to the AC.

**Scope found:** the AC lives entirely in six scripts in `scripts.yaml`, all sending raw IR
through the Zigbee blaster `d8:7a:3b:ff:fe:d3:ca:e5` (TS1201 / ZS06, mains-powered router,
quirk `custom_zha_quirks/ts1201.py`, cluster `0xE004` command 2). No `climate` entity, no
automation, no dashboard button, no voice exposure. Four disabled Tuya scenes (`scene.ac_off`
and friends) are dead leftovers from the old cloud IR setup.

**Cause:** the unit is Fujitsu, ARRAH2E-compatible. Decoding the codes (Tuya format = FastLZ
level-1 over a little-endian uint16 duration list) shows the five working ones are 128 bit
state frames `14 63 00 10 10 FE 09 30 <temp> <mode> 00 00 00 00 20 <crc>` — mode 4/2/1 for
heat/dry/cool, temp nibble 7 → 23 °C, E → 30 °C, and `crc = 0xD0 - sum(bytes 8..14)` holds for
all five. `ac_off` is the canonical 56 bit short stop frame `14 63 00 10 10 02 FD`
(`0xFD = 0xFF - 0x02`), byte-perfect, and re-learning it twice from the real remote produced
exactly the same bytes.

The code was never the problem. **The blaster's recording of it is.** Learning collapses the
bit mark and the zero space onto a single duration — the clean re-learn gives 411/411, the
stored one 393/440 — where the protocol wants 448 and 390. The 16 byte frames tolerate that
distortion; the 7 byte frame is not accepted at all. The AC does not even beep for it, while
the same bytes from the remote beep and stop the unit.

**Done:**

- `scripts.yaml` — `ac_off` now carries a **synthesised** waveform built from the protocol's
  own timings (3324/1574 header, 448 mark, 1182 one-space, 390 zero-space) instead of a learned
  capture: `B/wMJgbAAYYBgAMBngTgBQfgAxfgGxPgHwPgFzfgCx/gEzPgA7fgCwM=`. Verified to decode back
  to `14 63 00 10 10 02 FD`. The compressor was validated by round-tripping `ac_on`, `cool_23`
  and the learned OFF code to byte-identical duration lists first.
- `scripts.yaml` — dropped the leading `script.ac_off` + 2 s delay from `heat_23`, `heat_30`,
  `dry_23`, `cool_23`. That frame was provably inert, so the AC receives exactly what it did
  before; but with `ac_off` now working the prelude would stop the compressor and restart it
  two seconds later, buying nothing but the unit's own restart delay.

**Rejected and why:**

- *Synthesising a long OFF frame* (`ac_on`'s frame with a power bit cleared). Byte 8 bit 0 is 1
  in `ac_on` and 0 in all four mode frames, and the mode frames demonstrably switch the unit on,
  so bit 0 cannot be power — it reads as a "turn on" flag, and the mode frames mean "keep power,
  apply settings". There is no derivable long off frame; stop exists only as the short frame.
- *Repeating the emission.* Tested live 11 times, including two overlapping transfers 0.6 s
  apart — no effect. A synthesised double frame with the protocol's 8.1 ms inter-frame gap was
  prepared but never needed, since the single canonical frame worked.
- *Blaming the transfer.* Ruled out by debug logs: the quirk chain runs clean every time —
  `frame_00(seq, length=218)` → `frame_01` → four `frame_02`/`frame_03` chunk exchanges, all
  `SUCCESS` → `frame_04` "IR code has been sent" → `frame_05`. 0.67 s, no retries, no errors on
  any of the 11 attempts. This is why nothing in the log ever pointed at the real cause.

**Validated:** the new OFF code was fired live from Developer Tools against the running AC and
switched it off — that is the one runtime confirmation. Everything else is static: YAML parses,
all six codes still decode to well-formed frames with the expected mode, temperature and
checksum bytes, and the step lists are as intended. **The mode scripts without the `ac_off`
prelude have not been run yet**, and `scripts.yaml` still needs a reload to take effect.

**Result:** `AC OFF` works. The mode scripts are 2 seconds shorter and no longer send a frame
that does nothing.

**Still open:**

- Reload scripts, then run each mode script once to confirm the shortened sequence still lands.
- The other five codes carry the same mark/zero-space distortion and work only on the unit's
  tolerance. They can all be regenerated from the decoded bytes with canonical timings, which
  would remove that margin. Not done — they work, and this was a repair, not a rewrite.
- Home Assistant has no idea whether the AC is on. There is no `climate` entity and no
  `input_boolean`; every button is fire-and-forget. A template climate entity over these six
  scripts is the obvious next step if state matters.
- Debug logging was raised at runtime via `logger.set_level` for `ts1201`, `zhaquirks` and
  `zigpy.zcl`. It is **not** in `configuration.yaml`, so a restart clears it, but it should be
  set back to `warning` rather than left running.
- The four disabled Tuya `scene.ac_*` entries could be cleaned out of the registry.

---

## 2026-08-16 — Garage devices on Zigbee2MQTT folded into the battery and offline alerts

**Task:** a second Zigbee network appeared — Zigbee2MQTT with three garage devices (Garage Door
Sensor, Garage Light, Garage Temp) — and it needs the same battery and offline alerting as the ZHA
mesh.

**Findings:** Zigbee2MQTT reaches Home Assistant through the Mosquitto broker config entry. Registry
shows 24 `mqtt` entities on 4 devices: the three garage devices plus `Zigbee2MQTT Bridge`, with the
garage devices linked to the bridge through `via_device_id`. They carry only `mqtt` entities, the
same property that makes the all-entities rule safe for ZHA.

**Done:**

- **Batteries: nothing to change.** `sensor.garage_door_sensor_battery` and
  `sensor.garage_temp_battery` carry `device_class: battery`, and `battery_check_all_devices`
  iterates every `states.sensor` with that device class regardless of integration. They were already
  covered the moment they appeared. Verified the automation is still intact after this evening's
  bulk removal of the offline automations.
- **Offline:** `sensor.zigbee_devices_offline` now scans
  `integration_entities('zha') + integration_entities('mqtt')` instead of ZHA alone.
- The bridge is handled separately: when Zigbee2MQTT drops,
  `binary_sensor.zigbee2mqtt_bridge_connection_state` turns `off` rather than `unavailable`, so the
  device loop would never notice it. An explicit check adds `Zigbee2MQTT Bridge` to the list.

**Rejected and why:**

- *A second sensor for the Zigbee2MQTT network.* Two sensors would mean duplicating the loop and the
  two automations. One list of unreachable Zigbee devices is what the notification wants to say.
- *Restricting the mqtt scan to devices whose `via_device_id` is the bridge.* Correct today but it
  hardcodes a device ID, and everything on this broker is Zigbee2MQTT anyway. If another MQTT device
  is ever added, the all-entities-unavailable rule is a reasonable offline signal for it too.

**Validated:** simulated against the real registry for six cases — everything healthy → 0; the six
ZHA devices down → 5 (Wall LED Light excluded); one garage device down → `[Garage Temp]`; both
networks degraded → 7 names across ZHA and the garage; bridge dead → the three garage devices plus
`Zigbee2MQTT Bridge`; restart → 0.

**Prerequisite confirmed:** availability checks are enabled in Zigbee2MQTT (the default is `false`,
so this had to be verified rather than assumed). Active timeout 10 minutes, passive timeout 1500
minutes. So `Garage Light`, which is mains powered, is flagged about 10 minutes after it stops
answering, while the two battery devices take roughly 25 hours. Left as is: shortening the passive
timeout would only produce false alarms, because sleepy devices legitimately stay quiet for hours.

**Still open:**

- Not yet loaded in PROD; requires a restart together with the `restored` fix from the entry below.
- The 10-minute active timeout has not been observed in practice. If the garage link is marginal,
  `Garage Light` could flap and produce repeated alerts. Worth watching for a few days.

---

## 2026-08-16 — Dishwasher badge shows progress and finish time together

**Task:** the dashboard badge should show both how far the wash has got and when it ends while the
dishwasher is running, and collapse to a plain grey icon when it is not.

**Cause:** the built-in `type: entity` badge renders exactly one entity. Progress
(`sensor.markucho_program_progress`, `%`) and finish time (`sensor.markucho_program_finish_time`,
`device_class: timestamp`) are two separate entities, and no installed custom card provides a
template badge — the HACS frontend resources are button-card, bar-card, stack-in-card,
mini-graph-card, simple-thermostat, spotify-card and flightradar24.

**Done:**

- `configuration.yaml` — template sensor `sensor.dishwasher_progress` joining the two into one
  string, `85% · 22:55`. It degrades to whichever half is known, because during a delayed start
  there is a finish time but no progress yet.
- `.storage/lovelace.living_room_and_kitchen` — the running badge now points at the new sensor; the
  idle badge got `show_state: false` and `color: grey`, so when the appliance is off only a grey
  icon remains.

**Validated:** the state template was rendered in Jinja for running (`85% · 23:40`), delayed start
(`05:00`), progress without a finish time (`42%`) and appliance off (`unknown`). Confirmed live
after the PROD restart: the badge shows `89% · 22:55` in yellow during a wash.

**Still open:** the grey idle state has not been seen yet — the dishwasher was running when the
badge was checked.

---

## 2026-08-16 — Zigbee offline alerting rebuilt around one sensor

**Task:** review every "device offline" automation, add a nightly report of the devices that are
offline at that moment (alongside the 20:00 battery check), and keep an alert at the instant a
device drops off.

**Audit of what was there:** 44 ZHA devices, 29 per-device automations covering 28 device IDs.

- **16 devices had no offline alert at all**, among them `Boiler Rail Switch`, `Hot water Valve`,
  `Cold Water Valve`, `Kids Room Light Switch`, `Livingroom TV Plug` and every smart plug. Coverage
  was 64%, and each newly paired device silently made it worse.
- `Balcony temp offline` was pointed at the **Knob** device (`8ed8328e…`) and its message text said
  "Knob offline". So the balcony sensor was unmonitored and the Knob alerted twice.
- Every automation's `logbook.log` entry was named `Kids room heat Offline` regardless of the
  device — copy-paste that made the logbook useless for this.
- All 29 did nothing but `logbook.log` + notify Jimmy: no conditions, one trigger each, no side
  effects. Verified before removing them.
- The 12 `input_boolean.zigbee_notify_*` helpers in `configuration.yaml` were referenced by nothing
  — leftovers of an abandoned "notify once" design.

**Done:**

- `configuration.yaml` — new template sensor `sensor.zigbee_devices_offline`: state is the number of
  unreachable Zigbee devices, attribute `devices` is their sorted names. A device counts as offline
  when every entity it owns is `unavailable`. Two filters: entities with `restored: true` are
  ignored, and `Wall LED Light` is on an explicit ignore list as a known-dead device still in the
  mesh.
- `automations.yaml` — the 29 per-device automations deleted (−659 lines) and replaced by two:
  - `zigbee_device_went_offline` — fires on any change of the sensor and notifies only about names
    that appear in `devices` and were not in the previous state. Comebacks and attribute-only churn
    stay silent. One notification even when many devices drop at once, so a dead coordinator cannot
    turn into 43 pushes.
  - `zigbee_offline_daily_check` — at 20:00, next to the battery check, one notification listing
    everything currently offline. Also the safety net for anything the instant alert misses, such as
    a device that dropped while Home Assistant was down.
- The 12 dead `input_boolean.zigbee_notify_*` helpers removed. Grep confirmed no automation, script
  or dashboard referenced them.

**Rejected and why:**

- *Writing 16 more per-device automations.* Restores coverage today and breaks again with the next
  device. The pattern is what produced the wrong-device bug and the duplicated Knob alert.
- *Keeping the 29 old automations during a trial period.* Would have meant two notifications per
  event for the 28 covered devices, and notification spam is exactly what was cleaned up earlier
  today. git is the rollback instead.
- *A `for:` debounce on the trigger to ride out restarts.* Unnecessary once `restored: true` is
  filtered, and it would have delayed every genuine alert.
- *Per-device notifications at 20:00, like the battery check.* A coordinator failure would send one
  push per device. Grouped into a single message instead.
- *Watching entity availability across all integrations.* Only ZHA entities are inspected. A TV, a
  media player or the dishwasher going `unavailable` when switched off is not a dead Zigbee device.

**Validated:** static, plus a simulation of the real registry.

- Both files parse; 56 automations remain, no `device_offline` trigger left.
- The sensor template was rendered in a Jinja `NativeEnvironment` against the actual entity and
  device registries with `integration_entities`, `device_id`, `device_entities`, `device_attr`,
  `is_state` and `is_state_attr` stubbed. With the six red nodes from the ZHA map marked
  unavailable it returns `5` and
  `['Balcony temp', 'Bedroom repeater', 'Kids room heat', 'Leak sensor', 'Repeater 1']` — Wall LED
  Light correctly dropped. With every entity marked `restored: true` it returns `0` and `[]`,
  confirming the restart filter.
- The notification templates were rendered for: one new device, two at once, a device coming back,
  no change, a coordinator-scale failure, and a missing `from_state`. Only the first, second and
  fifth produce a notification.
- Checked that all 44 ZHA devices have at least two enabled entities and that none carries entities
  from another integration — this is what makes the all-entities rule safe here.

**Confirmed live** after the PROD restart on 2026-08-16 at 22:35: `sensor.zigbee_devices_offline`
reports `devices: [Balcony temp, Bedroom repeater, Leak sensor, Repeater 1]`. Wall LED Light is
excluded as intended and the network was not reported as offline after the restart, so the
`restored` filter holds against a real startup, not only the simulated one.

**Defect found and fixed the same evening.** The ZHA map showed six red nodes; the sensor reported
four, and `Kids room heat` was missing. The first version skipped a device if *any* of its entities
carried `restored: true`. That is right during startup but wrong afterwards: a quirk change leaves
orphaned registry entries that ZHA never recreates, and they stay restored forever. Confirmed in
Developer Tools → Template — all 14 entities of `Kids room heat` are `unavailable`, and
`sensor.kids_room_heat_pi_heating_demand` and `sensor.kids_room_heat_setpoint_change_source` have
`restored=True`. The Tuya TS0601 TRV has a custom quirk in `custom_zha_quirks/`, which is where
those two came from.

The rule now *skips* restored entities instead of letting them veto: a device is offline when it has
at least one non-restored entity and every non-restored entity is unavailable. During startup a
device has no non-restored entities at all, so the restart protection is unchanged. Re-simulated
against the registry for four cases: six devices down → 5, restart → 0, device down while carrying
orphan restored entities → counted, device online while carrying them → not counted.

The same template output also confirmed that the template engine subscribes to every entity the loop
touches, so the sensor really does recompute on any availability change.

**Still open:**

- The notifications themselves have not fired yet — neither the instant alert nor the 20:00 report
  has had an event to react to.
- ZHA's own availability timing is unchanged: a sleepy end device is only marked unreachable after
  it misses its check-ins, which is hours, not minutes. The instant alert is instant relative to
  ZHA's verdict, not to the moment the device actually died.
- **Both repeaters are offline** — `Bedroom repeater` and `Repeater 1`. On the ZHA map they carry a
  large share of the routes. Two dead routers would explain the sleepy-device problems seen earlier,
  in particular the kids-room window sensor whose battery reading stayed frozen for days. Not
  investigated; worth a separate task.

---

## 2026-08-16 — Bedtime reminder when the dishwasher was not started

**Task:** when the bed switches of Jimmy or Sonya are used to go to bed, both phones should be
notified if the dishwasher has not been started between 17:00 and the moment of the press.

**Done:**

- `configuration.yaml` — new `history_stats` sensor `sensor.dishwasher_run_since_17`, type `time`,
  source `sensor.markucho_operation_state`, counting the states `run` and `delayedstart`. The
  window starts at the *most recent* 17:00
  (`{% set seventeen = today_at('17:00') %}{{ seventeen if now() >= seventeen else seventeen - timedelta(days=1) }}`)
  and ends at `now()`, so a press after midnight still looks back at the same evening instead of
  producing a start time in the future.
- `automations.yaml` — new automation `dishwasher_not_started_at_bedtime`
  (*Dishwasher not started at bedtime*), triggered by a state trigger `off` → `on` on
  `light.jimmy_bed_light` and `light.sonya_bed_light`, the two bed switches. These are the same
  entities the existing bedtime automations use, but written as entity IDs instead of the opaque
  device/entity UUIDs, and with an explicit `from: 'off'` so a Zigbee device coming back online
  does not count as a press. Conditions: time between 17:00 and 05:00, and
  `sensor.dishwasher_run_since_17` is a number **and** equal to 0. Sends the same message to
  `notify.mobile_app_jimmys_iphone` and `notify.mobile_app_sag_gphm65hq2m`, both with
  `tag: dishwasher_not_started` so a double press collapses into one notification per phone.

**Rejected and why:**

- *Adding the check inside the existing automations `All lights OFF` and `Good Night Sonya`.* This
  is what was literally asked for, but `All lights OFF` is also triggered by a double press on the
  entrance button (device `ac89d76d…`), which is a leaving-the-house action, not bedtime. It would
  have produced false reminders, and the same logic would have had to be duplicated in two places.
  A separate automation on the same two bed-switch triggers gives identical behaviour with one copy
  of the logic and no extra trigger.
- *An `input_boolean` flag set when the dishwasher starts and reset daily at 17:00.* Works without
  the recorder, but costs a helper plus two more automations, and loses state on a restart before
  the flag is written. `history_stats` reads the same fact straight out of the recorder.
- *Counting only `run`.* A delayed start that has not fired yet would still be reported as "not
  started". `delayedstart` is therefore counted as started.

**Validated:**

- Static: both files parse as YAML (`yaml.safe_load`, 83 automations, the new sensor present), and
  the `history_stats` schema was checked against the documentation for the installed version —
  `unique_id`, a list of states and templated `start`/`end` are all supported, and the rolling-window
  template follows the documented `today_at` pattern.
- Runtime, after the PROD restart on 2026-08-16 at 22:00: `sensor.dishwasher_run_since_17` reports
  `0.643` h with `device_class: duration`, computed **retroactively** from the recorder for a wash
  that had already finished before the sensor existed. This settles the one real unknown — the state
  string Home Connect actually publishes matches the states the sensor tracks. The automation was
  loaded in the UI with the time condition green and the template condition false, which is the
  correct outcome for an evening when the dishwasher did run.

**Still open:**

- The **negative** path — the reminder actually firing on an evening with no wash — has not been
  observed yet. The logic is the same condition inverted, so the risk is low.
- The sensor only has recorder history from the moment Home Connect was added (2026-08-16).

---

## 2026-08-16 — Notification routing: `notify.notify` broadcast replaced by explicit targets

**Task:** every notification should go to Jimmy's phone; only the water leak and the kids-room
open-window alerts should also reach Sonya's phone.

**Cause:** 32 of the 35 notification calls in `automations.yaml` used `notify.notify`, which is
the mobile_app base service and therefore fans out to **all** registered mobile_app targets.
`.storage/core.config_entries` shows three: `Jimmy's iPhone` (iPhone17,3, user Jimmy),
`SAG-GPHM65HQ2M` (iPhone16,1, user **Sonya**) and `Lenovo P12` (tablet, user Jimmy). So Sonya
and the tablet were receiving every Zigbee `device_offline` alert — about 30 of the 32 calls
are offline notifications.

**Done:**

- `automations.yaml` — all 32 `notify.notify` replaced with `notify.mobile_app_jimmys_iphone`
  (35 total now, including the battery check and two that already targeted it directly).
- A second explicit `notify.mobile_app_sag_gphm65hq2m` action added to exactly three
  automations: `Water leak`, `Kids window opened`, `Good night Kids windows opened`.
- `scripts.yaml` untouched — its three notification calls already targeted Jimmy's iPhone.
- Committed together with the battery rework as `0279fd5` on `main`.

**Rejected and why:**

- *A `notify` group platform in `configuration.yaml` (`notify.jimmy_and_sonya`).* It would
  remove the duplicated message block in the three automations and put the recipient list in
  one place, but legacy notify platforms are set up at startup, so it costs a full Home
  Assistant restart instead of a reload. Not worth it for three call sites. Revisit if the
  shared list grows.
- *Routing the leak-sensor and window-sensor **offline** alerts to Sonya too.* Deliberately
  Jimmy-only: they are maintenance events she cannot act on. The distinction drawn is event
  versus diagnostic, not device.

**Validated:** static only. `automations.yaml` parses (82 automations); occurrence count is 35
Jimmy / 3 Sonya, and the three Sonya targets are the intended aliases. **Not validated at
runtime.** The service name `notify.mobile_app_sag_gphm65hq2m` was derived from the registered
`device_name` "SAG-GPHM65HQ2M" and matches the slug in that device's existing entity IDs
(`sensor.sag_gphm65hq2m_battery_level`), but it was not confirmed against the live service list.

**Result:** Sonya's phone and the tablet stop receiving the Zigbee offline stream; Sonya keeps
the two alerts she can actually act on.

**Still open:**

- Confirm `notify.mobile_app_sag_gphm65hq2m` exists in Developer Tools → Actions. If the app
  was registered under a different device name, the three calls fail silently at runtime.
- Pre-existing defect, not fixed: `Balcony temp offline` sends the message text "Knob offline".
  Now that Jimmy is the only recipient, this is the wrong device name on a real alert.

---

## 2026-08-16 — Low-battery alerts: 15 hardcoded automations replaced by one dynamic check

**Task:** cover *every* battery-powered device with a low-battery alert, keeping the
existing behaviour — a check at 20:00 and one separate notification per device — modelled
on `Battery Check - Bedroom Temp`. Threshold asked for as 5% first, then settled at 10% or
lower after the coarse-reporting problem below was raised.

**Cause / findings:** `automations.yaml` contained 15 near-identical automations, each
hardcoding one `entity_id` at a 10% threshold. Cross-checking them against
`.storage/core.entity_registry` and `.storage/core.device_registry` showed:

- Three pointed at entity IDs that no longer exist — `sensor.laundry_boiler_switch_battery_2`
  (real: `..._battery`), `sensor.bathroom_switch_scene_battery` and
  `sensor.niya_bed_light_battery` (real: `sensor.kids_bed_scene_switch_battery`). Because of
  `| float(default=100)` these failed silently: no alert, no error. Only 12 of the 15
  automations actually worked.
- Five battery devices had no automation at all: `sensor.leak_sensor_battery`,
  `sensor.kids_room_heat_battery_2`, `sensor.kids_bed_scene_switch_battery`,
  `sensor.garage_temp_battery`, `sensor.garage_door_sensor_battery`.

**Done:**

- `automations.yaml` — all 15 `battery_check_*` automations removed, replaced by
  `battery_check_all_devices` ("Battery Check - All Devices"). It triggers at 20:00 and uses
  `repeat: for_each` over a template that walks `states.sensor`, keeps everything with
  `device_class: battery`, drops the exclusion list, requires `is_number` (so
  `unknown`/`unavailable` cannot become 0 and fire a false alert) and keeps what is at or
  below `battery_threshold`, currently 10. Threshold and exclusions are automation-level
  `variables`, so changing either is a one-line edit.
- The comparison is `<=`, not `<`. Some Zigbee devices report battery in coarse steps, so a
  device that goes 20 → 10 → 0 would, with a strict `<`, only ever be reported at 0% — after
  it has already stopped working. The boundary value has to be inside the alert.
- The device label in the message comes from `device_attr(..., 'name_by_user')` with a
  fallback chain to `name` and `friendly_name`, because several ZHA battery entities are
  named just "Battery" (`sensor.tze200_hue3yfsn_ts0601_battery`, `sensor.kidsroom_temp_battery`).
- Each notification carries `data.tag: {{ repeat.item }}`, so tomorrow's alert for a device
  replaces its own previous one instead of stacking a new copy every evening.
- Committed as `0279fd5` on `main`, together with the notification routing change.
- Excluded on purpose: `sensor.i3s_120_remaining_battery_percent` (BMW traction battery — an
  EV at 4% SoC is a driving matter, not a battery to replace, and it would arrive titled
  "Battery Low" among the sensors), the four phone/watch/tablet levels, plus the three
  currently disabled `lenovo_p12_car_*` / `system_monitor_battery` entities so they cannot
  start spamming if someone re-enables them.

**Rejected and why:**

- *Adding five more hardcoded automations and fixing the three broken IDs.* Smallest diff,
  but it leaves 20 copies of the same logic, the same class of silent failure the next time
  an entity is renamed, and every new battery device still has to be wired by hand. The
  workspace rule on notifications explicitly points at centralising near-identical battery
  automations, and these have no per-device criteria that would justify keeping them apart.
- *A binary-sensor branch for `binary_sensor.garage_door_sensor_battery_low`.* Its device also
  exposes the numeric `sensor.garage_door_sensor_battery`, so the loop already covers it;
  adding the binary would double-notify.
- *An `input_number` helper for the threshold.* Overengineering for a value that changes once
  a year, and it would put the alert logic behind mutable runtime state.

**Validated:** static only. `automations.yaml` parses (82 automations, no leftover
`battery_check_*`). The `for_each` template was rendered outside HA with Jinja2 against mocked
state objects: mixed input returned only the two genuinely low sensors; excluded /
`unavailable` / `unknown` / non-battery inputs returned `[]`, i.e. zero notifications; and the
boundary case 9 / 10 / 11 / 0 returned 9, 10 and 0, confirming the `<=`. **Not validated at
runtime** — the automation has not been reloaded or fired.

**Result:** 18 battery devices covered instead of 12, and any battery device added later is
picked up automatically with no config change.

That last property showed itself the same evening: the Yoto integration was added in
production (devices `Bungi` / Yoto Mini and `Yoki Toki` / Yoto Player, 34 entities, Kids room)
and brought `sensor.bungi_battery` and `sensor.yoki_toki_battery` with it, taking the check to
20 devices without anyone touching the automation. These are *rechargeable* devices, the same
category as the phones that were deliberately excluded, so it was raised as a decision.
**Jimmy chose to leave them in scope**, unfiltered. Two alternatives were offered and declined:
adding them to `battery_excluded`, and suppressing the alert while
`binary_sensor.bungi_charging` / `binary_sensor.yoki_toki_charging` is on. If nightly Yoto
alerts become noise, that charging condition is the fix to reach for.

**Still open:**

- Needs *Developer Tools → YAML → Reload Automations*, then a manual **Run** to confirm the
  notification actually reaches the iPhone. Running it manually notifies for whatever is at or
  below 10% right now, which may be nothing.
- The registry still holds orphaned `automation.battery_check_and_notification` and
  `automation.battery_check_debugging` entries from December 2024 with no definition in
  `automations.yaml`. Harmless, untouched.
- How coarsely each device actually reports battery is still unknown — nobody has looked at the
  history. If the TS0601 TRVs turn out to step by 10 or more, even 10% may not give enough lead
  time and the threshold should go to 15-20% for those. That would need a per-device threshold,
  which the current single-variable design does not support.
- The BMW i3s 120 integration is **gone for good** — Jimmy removed it because BMW shut the API
  down. Surfaced by the registry refresh (`f451055`), which showed the config entry and all 26
  of its entities missing. `sensor.i3s_120_remaining_battery_percent` was therefore dropped from
  `battery_excluded`; it could never match again and would only mislead a later reader.
  Nothing in `automations.yaml`, `scripts.yaml`, `sensors.yaml`, `templates.yaml` or
  `groups.yaml` references i3s entities, so nothing else broke. The environment notes still
  list the BMW as a functional area and should be corrected.
  - Leftovers found but not touched: orphaned automation entities in the registry with no YAML
    definition — `automation.set_car_charging_limit` (unique id `set_charge_limit_i3s`) and
    `automation.i3_battery_low`, alongside the older `automation.battery_check_and_notification`
    and `automation.battery_check_debugging`. They surface in the UI as unavailable entities.
    Cleanest removal is via Settings → Entities, filtered to unavailable, not by hand-editing
    the registry.
  - `.storage/lovelace.dashboard_bmw` still exists, but its registered title is "7.Garage", so
    it may well have been repurposed. Not investigated. Note that the DEV copies of
    `.storage/lovelace.*` (Apr 2025) and `.storage/core.config_entries` (23 Jul 2026) are stale
    snapshots — only the two registries were refreshed — so nothing about the live dashboards
    or config entries can be concluded from this workspace.
- **`sensor.kids_windows_sensor_battery` is stuck and will alert every night.** Investigated
  the same day after fresh AAA cells did not move the reading. History for 12-16 Aug is a flat
  line at exactly 5%, unchanged through the battery swap. The `last_changed` of 18:53 on 16 Aug
  is misleading — that is a restart/reload artefact, not a device report, and the
  `battery_voltage: 2.5` attribute is frozen from the same stale report, so it says nothing
  about the new cells. The device (TS0203, `_TZ3000_au1rjicn`, IEEE `a4:c1:38:a4:43:10:10:73`)
  does deliver contact events — confirmed by opening the window — so it is on the network; it
  simply never sends Power Configuration reports. Typical Tuya behaviour: battery reported once
  at pairing, never again.
  - `zha_toolkit.attr_read` on cluster 1 / attribute 33 hangs and does not work. Sleepy Tuya
    end devices of this class do not poll their parent for queued commands, so an on-demand
    read cannot reach them. `tries: 100` only makes the call spin for ~10 minutes. Do not
    retry this route.
  - Next thing to try, deferred by the user to another day: ZHA *Reconfigure device* while
    keeping the sensor awake by repeatedly opening and closing the window. Does not change the
    device ID, so nothing else breaks.
  - **Do not re-pair this device without planning for it.** Re-pairing changes the device ID,
    and `266816fd959d8d84a9d7644a7253a250` is used in three automations — `Kids window opened`,
    `Good night Kids windows opened`, `Kids room Window sensor Offline`. All three would fail
    silently.
  - If Reconfigure does not help, the intended fallback is to add the entity to
    `battery_excluded` and rely on `Kids room Window sensor Offline` to report the eventual
    death. Not done yet — the automation has not been reloaded, so no false alert has fired.
- Offline/unavailable battery devices are not reported by this automation. That is covered
  separately by the per-device ZHA `device_offline` automations, which have their own known
  problem: copy-pasted `logbook.log` names ("Kids room heat Offline" appears in the Bedroom
  Temp, Entrance switch and coordinator automations). Not touched here.

---

## 2026-07-25 — Overview was blank on the iOS app: `mode: yaml` with no `ui-lovelace.yaml`

**Task:** the iOS Companion app showed the Overview dashboard as a single empty heading
reading "New section" over a white screen, plus the message *"The edit UI is not available
when in YAML mode."* On the desktop browser the same dashboard looked perfectly normal.

**Cause:** confirmed. `configuration.yaml` declared `lovelace: mode: yaml`, but
`ui-lovelace.yaml` did not exist anywhere in the configuration. The backend therefore answers
`config_not_found` for the default dashboard.

The reason one client looked fine and the other did not is the frontend's handling of that
error, in `ha-panel-lovelace.ts`:

```javascript
} catch (err: any) {
  if (err.code !== "config_not_found") { ...error screen...; return; }
  if (this.urlPath === "lovelace") {
    const dashboards = await fetchDashboards(this.hass!);
    if (!dashboards.find((d) => d.url_path === "lovelace")) {
      navigate("/home", { replace: true });   // current build takes this
      return;
    }
  }
  conf = this._generateDefaultConfig(this.hass!.localize);  // cached build takes this
}
```

The desktop runs the current 2026.7 frontend, redirects to the new `/home` panel — the URL in
the screenshot was `172.16.0.15:8123/home/overview` — and hides the fault entirely. The iOS
Companion (2026.7.1) serves a WKWebView-cached older bundle without that redirect, so it fell
through to `_generateDefaultConfig`, which produced an empty generated view. YAML mode then
blocked the edit UI, so it could not even be fixed from the app.

Two consequences that were not obvious before this was traced: `.storage/lovelace` held a real
`original-states` strategy with a hand-set order of nine areas that was being ignored, and the
default dashboard was uneditable from the UI on every client, not just the phone.

**Done:**

- `configuration.yaml` — the entire `lovelace:` block removed: `mode: yaml` plus six
  `resources:` entries. Storage mode is the built-in default, so no replacement key is needed.

**Rejected and why:**

- *Creating `ui-lovelace.yaml` with the same strategy block.* It would have fixed the blank
  screen at zero risk, but Overview stays permanently uneditable from the UI and every future
  HACS card still needs a hand-written resource entry. That mechanism is exactly what produced
  the two dead resource URLs described below.
- *Resetting the iOS frontend cache.* It only moves the desktop's masking onto the phone. The
  dashboard would still be generated from nothing on every open.
- *Pre-seeding `bar-card` into `.storage/lovelace_resources` before the restart* to avoid the
  gap described under "Still open". Editing `.storage` by hand was not worth avoiding a
  one-minute window, and the Resources page is hidden by the frontend while YAML mode is on,
  so the UI route was unavailable until after the restart.

**Validated:** `configuration.yaml` parses and no longer contains a `lovelace` key, `logger`
untouched. The 14:22:39 restart produced the same 8 unrelated warnings as before and no
Lovelace configuration error. The owner confirmed the iOS app now renders Overview correctly.
`/hacsfiles/bar-card/bar-card.js` was then added through Settings → Dashboards → Resources —
deliberately without a `?hacstag=`, since the repository is retired and will never update, and
a hand-invented tag would collide if HACS ever registered it itself. Verified visually: the
Heat dashboard renders the bar-card "Room Temperatures" view with all rooms populated, and
mini-graph-card and button-card render on the same dashboard.

**Result:** Overview serves the stored `original-states` configuration with the saved area
order, is editable from the UI again, and renders on both clients. Resources are now managed
by HACS through `.storage/lovelace_resources`.

**Audit findings gathered along the way** — these correct an earlier assumption that HACS
cards were failing to load. Only four custom cards are used anywhere: `button-card` in 7
dashboards, `mini-graph-card` in 3, `stack-in-card` in 2, `bar-card` in 1. All four exist on
disk. All 15 secondary dashboards are registered `mode=storage` and were never affected by
this setting.

**Still open:**

- **The new Overview is what the owner actually wants to land on.** Before this change the
  frontend's `config_not_found` fallback bounced him to `/home`, so the modern 2026.2 Overview
  looked like his default when it was really a symptom. Now `/lovelace` resolves and shows the
  legacy area listing instead. Nothing was lost — `/home` is untouched — but the landing page
  is a per-user profile setting that still needs to be set, and the sidebar's Overview entry
  still points at the legacy panel. Note the trade-off before switching: the new Overview is
  generated and only its Favorites section is editable.
- **The storage resource list needs a clean-up.** `mini-graph-card` is listed twice,
  `spotify-card` points at `/hacsfiles/spotify-card/` while the installed folder is
  `spotify-card-v2`, and `simple-thermostat` is registered but used by no dashboard.
- **`button_card_templates` sits at the top level of `configuration.yaml`** (line ~214,
  template `temperature_bar`) while the Test dashboard references templates 9 times.
  button-card reads that key from the dashboard config root, not from `configuration.yaml`, so
  those cards are most likely already broken. Not verified against the running UI. Another
  leftover from the abandoned YAML-mode attempt.
- **Installed but unused frontend packages:** `apexcharts-card`, `flex-table-card`,
  `lovelace-card-mod` (no `card_mod:` key anywhere), `lovelace-template-entity-row`,
  `vertical-stack-in-card`, `simple-thermostat`.
- **`diagnostics_dashboard.yaml`** in the configuration root is referenced by nothing.
- The two dead resource URLs that were removed with the block, recorded here so they are not
  reintroduced: `/hacsfiles/some-card.js` never existed, and `/local/template-entity-row.js`
  was the wrong path for a card installed at `www/community/lovelace-template-entity-row/`.

---

## 2026-07-25 — 32 `direction` deprecation warnings per restart from the custom quirks

**Task:** every ZHA restart wrote 32 `WARNING [zigpy.zcl] Command '...' has an incorrect
direction, please remove the direction kwarg` lines — the largest single source of warnings
left in the log after `logger.default` was lowered to `warning`.

**Cause:** confirmed by reading zigpy. `ZCLCommandDef` used to take `direction` as its third
positional argument, and 9 of the 18 files in `custom_zha_quirks/` still pass it that way
(`False` in `server_commands`, `True` in `client_commands`). Current zigpy derives the
direction from which collection the command lives in and, in `zcl/__init__.py`, warns on a
mismatch and then **overwrites the supplied value unconditionally**:

```python
direction = (
    foundation.Direction.Client_to_Server
    if defs is cls.ClientCommandDefs
    else foundation.Direction.Server_to_Client
)
if definition.direction is not None and definition.direction != direction:
    LOGGER.warning("Command %r has an incorrect direction, ...")
object.__setattr__(definition, "direction", direction)
```

Note that zigpy's expectation is the inverse of the old boolean convention, so every legacy
value mismatches. Because the value is discarded either way, the argument had no effect on
the wire — the warning was cosmetic, not a live defect. It would have become a real one once
the backwards-compatibility shim is dropped.

Accounting for all 32 lines: 8 files × 3 server commands (`set_data`, `mcu_version_req`,
`set_time`) = 24, `ts0601_temphumid.py` × 1 = 25, the 5 client commands of
`ts0601_trv_maxsmart.py` = 30, plus 2 from `ts1201.py` where the direction is given as a
keyword and the name is still unset at validation time, hence `Command None`.

**Done** — 41 lines deleted across 10 files, nothing else changed:

- `custom_zha_quirks/` — the legacy positional `direction` removed from `trv_saswell.py`,
  `ts0601_temphumid.py`, `ts0601_thermostat_avatto.py`, `ts0601_thermostat_avatto2.py`,
  `ts0601_trv_beca.py`, `ts0601_trv_maxsmart.py`, `ts0601_trv_me167.py`,
  `ts0601_trv_rtitek.py`, `ts0601_trv_rtitek2.py`
- `custom_zha_quirks/ts1201.py` — all 11 `direction=foundation.Direction.*` keywords removed,
  not only the 2 that warned, since zigpy discards all of them and a future flip of the
  convention would simply turn the silent 9 into warnings

The edit was made by an AST-driven script rather than a regex: it locates each
`ZCLCommandDef` call, refuses to touch an argument that is not alone on its own line, and
re-parses the result before writing.

**Rejected and why:**

- *Deleting the 14 quirk files that match no device presently owned.* They contribute most of
  the noise and would have been the shortest fix, but the owner keeps them for hardware that
  may be added later. Correcting them costs nothing and keeps them ready.
- *Replacing the boolean with an explicit `direction=Direction...`.* It removes the warning
  too but re-introduces a value zigpy ignores, and it would break again if the convention
  moves. Omitting the argument is what the warning actually asks for.
- *Muting `zigpy.zcl` through `logger: logs:`.* Rejected in the previous entry and still
  wrong: it hides a genuine forward-compatibility signal.

**Validated:** static — all 18 files parse and compile (`ast.parse` plus `compile`), an AST
sweep confirms zero remaining `direction` arguments, `git diff --stat` shows 41 deletions and
0 insertions, and no line endings shifted. `Direction` no longer appears anywhere in the
folder, and no import became unused because every use was `foundation.Direction.*`.

**Runtime — confirmed** on the 13:59:24 restart after the files were copied to the live
config. Zero `zigpy.zcl` lines, where the 13:41 restart produced 32 of them in the 120 ms
immediately preceding `Loaded custom quirks`. That message is still present at 13:59:33, so
the quirks were imported and none of them raised — the validation window is definitively
past, not merely absent from a truncated log.

**Result:** the startup log dropped from 40 warnings to 8. The remaining 8 are unrelated to
quirks: 5 `custom integration ... not tested` notices, the `Loaded custom quirks` notice
itself, and 2 HACS removed-repository warnings.

Per-device behaviour was not re-checked entity by entity. Since zigpy discarded the removed
values anyway, no change is expected, but the TS1201 IR blaster and the TRVs have not been
exercised since the restart.

**Still open:**

- **Two custom quirks claim the same device.** `ts0601_temperature.py` and
  `ts0601_temphumid.py` both list `("_TZE200_locansqn", "TS0601")` in `MODELS_INFO` with the
  same endpoint signature. That model is Living Room Temp and Bedroom Temp. Which quirk wins
  is decided by registration order, which is not something to depend on.
- **Most likely neither of them is actually in use.** The entity registry for those two
  devices holds entities that only `ts0601_temphumid.py` can create (`switch.*_switch`,
  `number.*_number_temperature_sensivity`) *and* a v2-style set that neither custom file
  defines — Alarm temperature max/min, Alarm humidity max/min, Display unit, Temperature and
  Humidity report interval, Temperature and Humidity alarm. That set points to the upstream
  zha-quirks v2 quirk, which would mean both custom files are redundant and the odd-looking
  entities are orphans left in the registry. This is an indication, not a fact: it has to be
  read off the Quirk field in the ZHA device info.
- **`ts1201.py` may also be redundant.** Zosung/Tuya TS1201 IR blasters have upstream support;
  whether the local copy still adds anything was not checked.
- Everything listed as open in the entry below remains open.

---

## 2026-07-25 — `logger` at INFO buried the real errors

**Task:** a full startup log was handed over for review. Practically all of it was INFO
noise and the few real problems were invisible inside it.

**Cause:** `logger: default: info` in `configuration.yaml`. Every `homeassistant.setup`
line, all of the HACS startup chatter and one block per automation run were being written.

**Done:**

- `configuration.yaml` — `logger.default` from `info` to `warning`

No `logs:` block was added on purpose. Raising a single logger with `logger.set_level`
while investigating is better than keeping the whole system verbose forever.

**Rejected and why:** a `logs:` entry muting `zigpy.zcl`, which emits about 30 `direction`
kwarg deprecation warnings per restart from the custom quirks. The warnings are accurate
and predict a break on a future zigpy release, so the quirks should be fixed instead of
silenced.

**Validated:** static only — `configuration.yaml` parses, the `logger` block resolves to
`{'default': 'warning'}`, and the diff is one line. **Not yet in effect**, because `logger`
is read at startup; `logger.set_default_level` with `level: warning` applies it immediately
without a restart.

**Result:** future logs will carry warnings and errors only.

**Still open** — everything below was found during the review and none of it was touched:

- **`climate.kids_room_heat_thermostat` is unavailable.** `Check Kids Room Heater` fires and
  silently does nothing. Of the 15 `Battery Check` automations, the Kids Room valve is the
  only TRV without one — Bedroom Heat and Living Room Heat are both covered — so a flat
  battery there is never announced. Separately, ZHA `device_offline` triggers do not fire
  for a device that was already offline before Home Assistant started, which is why no
  offline notification arrived either.
- **The Bedroom TRV returned `ZIGBEE_DELIVERY_FAILED`** once and the automation aborted
  with no alert. All three `Check ... Heater` automations use `| float` without a `default`
  and report nothing when a command fails.
- **`led_ble` is a dead end for the MELK controllers.** Two config entries exist for
  `MELK-OA00003` and `MELK-OA0000B` and neither has ever produced an entity. The built-in
  `led_ble` integration does not support the MELK protocol: core issue #121718, support
  added and then reverted in PR #133386. Discovery offering these devices is a known false
  positive, so both entries can only ever fail and should be removed. The working route is
  the HACS integration `dave-code-ruiz/elkbledom`, and even then the measured -98 dBm would
  require an ESP32 Bluetooth proxy. The Christmas lights run on 5V through a MELK
  controller fed from a Zigbee plug; whether that string is analogue RGB or addressable was
  not established, and the owner deferred the whole question. A second Zigbee RGB
  controller — same TS0504B (`_TZ3210_elzv6aia`) already working as `light.wall_led_light`,
  rated DC 5-24V — was the recommendation.
- **Lovelace mode mismatch.** `lovelace: mode: yaml` is configured but `ui-lovelace.yaml`
  does not exist. Consequently the UI resource list in `.storage/lovelace_resources` is
  ignored outright, so `simple-thermostat`, `vertical-stack-in-card` and `spotify-card`
  never load — none of them is used, so nothing visible is broken. Two entries in the
  active YAML resource list point at files that do not exist and 404 on every dashboard
  load: `/hacsfiles/some-card.js` and `/local/template-entity-row.js`, the latter actually
  living in `www/community/lovelace-template-entity-row/`. Only `button-card`,
  `mini-graph-card`, `stack-in-card` and `bar-card` are genuinely in use, and both
  `bar-card` and `simple-thermostat` are abandoned upstream.
- **Dead weight loaded at every start:** `better_thermostat` 1.8.2 with no config entry,
  `custom_components/homeassistant-myskoda-main` which the loader does not recognise at
  all, an empty `ibeacon` entry, `rpi_power` on a virtual machine, and a `smlight` entry
  with no entities.
- **Bluetooth itself is healthy.** Diagnostics show `hci0` scanning, roughly 30 devices
  tracked and a last detection 0.09 s old, stable for 38 minutes. The startup retries and
  the three `habluetooth` tracebacks are the tail of the dongle being attached about two
  minutes after boot by the scheduled task from the entry below. Nothing to fix there.

---

## 2026-08-22 — Disabling IPv6 in HAOS does not disable IPv6, and the BT boot race is real

**Task:** act on the previous entry — stop HA attempting IPv6 on a network that has none —
and verify the Bluetooth passthrough across a host reboot.

### IPv6: attempted, ineffective, and it is worth saying so plainly

Set the interface's IPv6 method to `Disabled` in Settings → System → Network. `ha network
info` then reports `method: disabled` for `enp0s3`, so the setting is stored. The address
did not go away.

Verified the hard way rather than by argument: the VM was shut down cleanly through
`host shutdown`, the host was rebooted, and after the cold boot `fe80::5909:4af0:ec38:1a71`
still answers pings from the host. Confirmed again after a second host reboot.

Supervisor evidently maps its `DISABLED` method onto NetworkManager's link-local mode
rather than a real `ipv6.method=disabled`, so the interface keeps exactly the address it
had before. The runtime state is identical to the starting point, which means HA will keep
resolving AAAA records and failing on them. **This fix does not work and the noise stays.**
The setting is left as `Disabled` because it is equally inert either way.

What would actually cure it: real IPv6 on the LAN, which is a router and ISP matter, not
something configurable here. What must not be done: hiding the errors with a `logger`
filter, which would also swallow genuine connection failures of the same shape.

**Time spent versus value: poor.** The whole class is 28 log lines per 45 hours with no
functional loss. Recorded here so the next session does not repeat the attempt.

### Bluetooth: the passthrough broke on reboot, and the cause is a boot race

After the first host reboot the dongle was `Busy` — Windows had bound it — and Bluetooth
was dead in HA. The `Attach-BT-Dongle.ps1` runs logged the cause correctly at 13:42, 13:45
and 13:50: `dongle is Busy - the global Hold filter is not applying, cannot attach`.

**The mechanism, confirmed by a controlled observation.** With the VM shut down but the
host still running, the dongle sits at `Held` and Windows shows no Bluetooth adapter at
all. So the Hold filter works perfectly once the VirtualBox USB monitor service is up. It
loses at boot, where `BTHUSB` binds the device first, and VirtualBox only ever holds a
device on arrival — never one already bound.

**The race is not deterministic.** Windows won it at the 13:40 boot and VirtualBox won it
at the 14:05 boot, same machine, same configuration, 25 minutes apart. Any explanation
that treats this as a fixed ordering is wrong.

**Change made.** The `Busy` branch of `Attach-BT-Dongle.ps1` no longer just warns. It
cycles the device through `Disable-PnpDevice` / `Enable-PnpDevice` on its hardware ID,
which produces the fresh arrival the Hold filter can catch, then attaches as usual. Two
guards: the cycle needs administrator rights, and it runs at most once every 30 minutes so
a genuinely dead dongle is not cycled six times an hour by the 10-minute task.

A second defect was found while reviewing the task order and fixed before it could bite:
the cooldown marker survives a reboot, so a cycle shortly before a restart would have made
the boot-time run sit out its own cooldown and leave Bluetooth dead for half an hour. The
guard now also passes if the marker predates `LastBootUpTime`.

**Validation is incomplete and this matters.** The happy path is verified — with the dongle
already `Captured` the script exits 0 silently, writes nothing and creates no marker; with
the VM down it exits 0 early. The `Busy` branch, which is the entire point of the change,
**has never executed.** The 14:05 reboot went down the `Held` path because VirtualBox won
the race, so the new code was skipped. A deliberate test — detach the dongle, let Windows
bind it, run the script — was offered and the user chose to leave it. So the branch stays
unproven until a reboot loses the race again. Its manual equivalent is known to work,
having been done twice by hand today.

`D:\Projects\HomeAssistant` is not a git repository, so the script and the documentation
in it have no history and no rollback beyond a manual copy. Worth raising, not fixed.

**Task order was reviewed and is correct.** `Start Home Assistant VM` fires on boot with no
delay; `Attach HA Bluetooth Dongle` fires at boot + 2 minutes and then every 10 minutes,
by which time the VM is running. Noted but not changed: the VM start task authenticates
with a stored password, so changing the Windows account password would silently stop the
VM from starting at boot. The Bluetooth task uses S4U and does not share that dependency.

---

## 2026-08-22 — The "flaky network" errors are three unrelated causes, and mostly IPv6

**Task:** after the heater noise was gone, the largest remaining error group looked like
network instability — Spotify, Yoto and Chromecast all failing across a 45 hour log.

**First reading was wrong and the data corrected it.** The initial impression was bursts
of simultaneous failure across three unrelated cloud services, which would point at the
link. Extracting exact timestamps killed that: 41 separate single-line events spread
evenly, almost always one service alone. In 45 hours there is exactly one coincidence,
and it is 4 minutes wide. Not bursts.

**Measured the paths.** 60 pings each to the router, the internet and the VM: zero loss,
RTT 2.9 / 6.0 / 4.6 ms. DNS 10 of 10. Windows System log over 48 hours holds no link-down,
no WLAN event and no USB re-enumeration. The host network is healthy. Worth stating that
a 60 second sample against a once-per-hour event has under 2 percent chance of catching
one, so this proves the path is clean, not that nothing intermittent exists.

**The error text was the actual evidence.** `Cannot connect to host api.spotify.com:443
ssl:default [Network unreachable]` is ENETUNREACH — a local routing failure, not a
timeout. `api.spotify.com` publishes an AAAA record (`2600:1901:1:7c5::`) and this network
has no IPv6 default route, only a link-local address. So the client resolves both
families, sometimes tries IPv6 first, and fails instantly. It then reaches Spotify over
IPv4, which is why nothing is actually broken.

The group splits into three unrelated causes:

| Cause | Count | Nature |
|---|---|---|
| IPv6 attempted with no route (Spotify) | 28 | Harmless, recovers on IPv4, pure log noise |
| DNS timeouts from the router's resolver (Yoto) | 7 | Real but rare; `api.yotoplay.com` has no AAAA |
| TV asleep or unreachable (Chromecast `Muzikanto`) | 9 | Local and expected |

**No change made.** The Spotify group is cosmetic and the correct fix is either real IPv6
on the network or disabling IPv6 on the HAOS interface — a runtime change that needs the
user, for noise that costs nothing.

**The topology was then confirmed from the host.** IPv6 is fully enabled on the host —
bound on every adapter, `DisabledComponents` unset — and the Wi-Fi adapter still holds
only a link-local `fe80::` address with no IPv6 default route anywhere. A host with IPv6
enabled that never receives a global address proves the router advertises no IPv6 prefix.
The LAN has no IPv6 at all.

HAOS nevertheless has IPv6 up. The host's neighbour table lists
`fe80::5909:4af0:ec38:1a71` against MAC `08-00-27-18-5D-89`, which is the VM's own NIC —
link-local only, no global address. So HAOS resolves AAAA records, tries them, and gets
ENETUNREACH immediately.

`api.yotoplay.com` has 4 A records and no AAAA, so its failures are a different shape:
the resolver asks for a record that does not exist and the router's DNS handles the
empty answer badly. Likely to disappear along with the IPv6 attempts, but that is a
hypothesis, not established.

Nothing in the configuration needs IPv6 — 31 integration domains, and no `matter`,
`thread`, `otbr` or `homekit` among them.

**Two side findings, unrelated to the above.** The Wi-Fi adapter watchdog described in
the environment notes **no longer exists** — the host has only three scheduled tasks
(Bluetooth dongle, VM start, backup sync). And the host logged ephemeral port exhaustion
twice, TCP on 08-20 14:12 and UDP on 08-20 23:07. A later snapshot shows 95 TCP sockets
in total with 10 in `TimeWait` against a 16384 port range, so nothing is leaking — those
were two transient spikes, not a trend. Neither finding affects HA's errors: the VM is
bridged and runs its own IP stack.

**Structural observation for later.** HAOS is bridged over a TP-Link USB nano Wi-Fi
adapter (`nic1="bridged"`, `bridgeadapter1="TP-Link Wireless Nano USB Adapter"`) while
the built-in Intel I219-LM gigabit port sits `Disconnected`. Nothing in this log blames
it, and the last 48 hours were clean, but it is the fragile part of the chain and the
likely reason a Wi-Fi watchdog once existed. Moving the bridge to Ethernet would not
touch HAOS at all — the VM keeps its MAC, so its DHCP reservation and address survive.

---

## 2026-08-21 — Heater automations rewrote a setpoint the valve already held

**Task:** `ZIGBEE_DELIVERY_FAILED` filled 134 of the 243 lines in a 42 hour log — over
half of everything logged. 45 distinct failures from `check_living_room_heater` (18),
`check_kids_room_heater` (14), `check_bedroom_heater` (12) and
`update_bedroom_thermostat_2` (1).

**Cause, proven from the stored values rather than inferred.** Every failing log line
says `choice 2`, the branch that lowers the heating. In August the rooms sit at 26.6,
28.1 and 27.17 against setpoints of 23, 15 and 23, so that branch always wins. It then
writes `desired - 6`:

| Room | desired | writes | already on the valve |
|---|---|---|---|
| Living room | 23.0 | 17.0 | 17.0 |
| Bedroom | 15.0 | 9.0 | 9.0 |
| Kids room | 23.0 | 17.0 | entity `unavailable` |

So the automations rewrote a value the device already held, on every temperature report.
The valves are battery powered and only answer while awake, so a write landing during
sleep returns `ZIGBEE_DELIVERY_FAILED`. The entity still looked available because the
valve keeps sending its own reports; it just does not accept commands while asleep.

**Done:** two conditions per automation in `automations.yaml`. Reachability
(`has_value`) at automation level, so the kids room stops entirely while its valve is
out. Setpoint-differs, with a `> 0.05` tolerance against floating point, inside each
branch, so the living room and bedroom stop only the redundant writes.

The explanation went into the `description` field rather than a YAML comment, because
Home Assistant rewrites `automations.yaml` whenever an automation is edited through the
UI and comments do not survive. `Sync TV ON/OFF` already followed that convention.

**Validated:** the templates were rendered against the real stored values — all three
automations now skip. Rendered again with the living room at 20.0, where the setpoint
genuinely differs, and the write still happens, so winter behaviour is unchanged. The
file is purely additive: 48 lines added, none removed, 56 automations before and after
with no id gained or lost.

**Confirmed live on 2026-08-22.** A log covering 08-20 00:11 to 08-22 12:42 holds 48
distinct heater failures, the last at 08-21 22:17:55 — minutes after the file was
swapped in prod and reloaded. Nothing since, 14.4 hours. That is not a quiet spell: the
failures ran at 1.07 per hour and the largest gap in the whole preceding window was 6.0
hours, so 14.4 hours of silence is 2.4 times the widest normal gap. The kids room, which
was firing every 30 to 60 minutes that evening, stopped mid-cadence. `ZIGBEE_DELIVERY_FAILED`
went from 146 log lines to zero, and the remaining error volume for the last 14 hours is
25 lines total from unrelated causes.

**Worth remembering:** copying the file into the config folder changes nothing on its
own. The automations live in memory until a reload or restart. The fix looked dead for a
few minutes until that was done.

**Still open:** delivery to a sleeping valve is not solved. The same failures can return
in the heating season, when the write is genuinely needed. The retry then comes from the
next sensor report, which is tolerable but not a real answer.

---

## 2026-08-21 — Two July fixes confirmed, and an unnoticed VM hang

**Task:** review a 42 hour log (2026-08-20 00:11 → 2026-08-21 18:31) and close the
items left open in July.

**Not confirmed — IR congestion fix.** `jimmy_home_script` appears zero times in 42
hours, which first looked like proof. It is not: the user reports he has barely used the
script in that period, so the absence of errors is equally explained by the absence of
runs. The reorder still stands on the measurement that made it (604 bytes in 11
acknowledged frames), but it needs a deliberate test. The change is uncommitted in
`scripts.yaml` and has been live for a month.

**Confirmed — Bluetooth boot trigger works.** The host rebooted on 2026-08-20 at
00:09:04 and the task attached the dongle at 00:10:38, verifying `Captured`. This was
the one thing that could not be tested in July. No `adapter not found` anywhere in the
log.

**Incident found that nobody reported.** The recorder logged an unclean shutdown with
an unfinished session from 2026-08-19 20:54:35. Between 22:30 and 00:00 the Bluetooth
watchdog failed every 10 minutes with `busy with a previous request` (E_INVALIDARG)
while the device sat in `Held`, and the dongle's UUID changed three times, meaning it
kept re-enumerating. Everything recovered only after the host reboot.

The host reboot at 00:09 was deliberate — the user restarted for an update. That
explains the recovery but not the three hours before it, during which the VM answered
`VMState="running"` while refusing every attach request. The script's guard passed and
each request queued against a machine that never replied, so the watchdog was a symptom
rather than the fault. Bluetooth was down for roughly three and a half hours.

**Result:** the Bluetooth boot trigger is validated. The IR reorder is not.

**Still open:** the watchdog cannot tell a hung or restarting VM from a healthy one and
will queue attach requests into it indefinitely, which is how it ended up wedged in
`busy with a previous request`. Since VM restarts for updates are routine, checking that
the VM actually answers — a TCP probe against the HA port rather than trusting
`VMState` — would prevent a repeat.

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
