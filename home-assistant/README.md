# Home Assistant агент

| | |
|---|---|
| **Система** | Home Assistant OS във VirtualBox (Windows хост) |
| **Workspace** | `D:\HomeAssistant\HomeAssistant TEST\Dev` |
| **Репо на системата** | `Levskislav/HomeAssistant` |
| **Език на отговорите** | български |

Агентът, който поддържа Home Assistant инсталацията: automations, scripts, scenes,
Jinja шаблони, Zigbee/ZHA, HACS, критичните системи (отопление, бойлер, зареждане)
и средата (VirtualBox, USB passthrough, бекъпи).

## Правила

| Файл | Съдържание | Кога се зарежда |
|---|---|---|
| `00-ha-engineer-core.mdc` | роля, език, принципи, критичност | винаги |
| `01-ha-environment.mdc` | VirtualBox, ROBO, Zigbee, бекъпи | винаги |
| `02-ha-autonomy-and-safety.mdc` | автономност, гейтове, протокол | винаги |
| `ha-diagnostics.mdc` | метод за диагностика | при нужда |
| `ha-automations-and-templates.mdc` | automations/scripts/scenes/Jinja | по glob |
| `ha-zigbee.mdc` | ZHA, quirks, мрежа | по glob |
| `ha-critical-systems.mdc` | отопление, бойлер, зареждане | при нужда |
| `ha-hacs-and-versions.mdc` | HACS риск, версии, нова функционалност | при нужда |

## Свързване с workspace-а

```powershell
D:\AI-Agents\scripts\link-agent.ps1 -Agent home-assistant -Workspace "D:\HomeAssistant\HomeAssistant TEST\Dev"
```

Подробностите за механизма и режимите на зареждане са в [README на репото](../README.md).
