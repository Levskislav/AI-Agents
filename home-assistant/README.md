# Home Assistant agent

| | |
|---|---|
| **System** | Home Assistant OS on VirtualBox (Windows host) |
| **Workspace** | `D:\HomeAssistant\HomeAssistant TEST\Dev` |
| **System repo** | `Levskislav/HomeAssistant` |
| **Reply language** | Bulgarian |

The agent that maintains the Home Assistant installation: automations, scripts,
scenes, Jinja templates, Zigbee/ZHA, HACS, the critical systems (heating, water
heater, EV charging) and the environment (VirtualBox, USB passthrough, backups).

## Rules

| File | Contents | When loaded |
|---|---|---|
| `00-ha-engineer-core.mdc` | role, language, principles, being critical | always |
| `01-ha-environment.mdc` | VirtualBox, ROBO, Zigbee, backups | always |
| `02-ha-autonomy-and-safety.mdc` | autonomy, gates, protocol | always |
| `03-worklog.mdc` | keeping the worklog for traceability | always |
| `ha-diagnostics.mdc` | diagnostic method | on demand |
| `ha-automations-and-templates.mdc` | automations/scripts/scenes/Jinja | by glob |
| `ha-zigbee.mdc` | ZHA, quirks, network | by glob |
| `ha-critical-systems.mdc` | heating, water heater, charging | on demand |
| `ha-hacs-and-versions.mdc` | HACS risk, versions, new functionality | on demand |

## Worklog

[`WORKLOG.md`](WORKLOG.md) records what was done, how it was verified and what is
still open. Git remembers the changes; the worklog remembers the decisions and the
rejected alternatives.

## Linking to the workspace

```powershell
D:\AI-Agents\scripts\link-agent.ps1 -Agent home-assistant -Workspace "D:\HomeAssistant\HomeAssistant TEST\Dev"
```

Details of the mechanism and the loading modes are in the [repo README](../README.md).
