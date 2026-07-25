# AI-Agents

Configurations for every AI agent I maintain — one per system. Only the **agent rules**
are versioned here, not the systems they manage.

## Agents

| Agent | Folder | Workspace it loads into | Scope |
|---|---|---|---|
| Home Assistant | [`home-assistant/`](home-assistant/) | `D:\HomeAssistant\HomeAssistant TEST\Dev` | HA/HAOS, YAML/Jinja, Zigbee/ZHA, VirtualBox, critical systems |

A new agent is added by copying [`_template/`](_template/) — see the instructions there.

## Structure

```
D:\AI-Agents\
├── README.md                 # this index — the only place listing the agents
├── _template\                # skeleton for a new agent
├── scripts\
│   └── link-agent.ps1        # links an agent to a workspace (junction to .cursor\rules)
└── <agent>\
    ├── README.md             # what the agent covers, its environment, where it mounts
    └── rules\*.mdc           # the rules Cursor reads
```

Each agent is a self-contained folder. One agent's rules never load into another
agent's workspace — the separation is by folder, not by conditions inside the files.

## How an agent reaches Cursor

Cursor reads project rules only from `.cursor/rules/` in the workspace root. Each
workspace therefore has a **directory junction** to its agent's `rules` folder:

```
<workspace>\.cursor\rules  →  D:\AI-Agents\<agent>\rules
```

The files exist exactly once, in this repo. The junction is a view onto them, so an
edit here is live in the next conversation without a restart.

Creating or restoring the link (no admin rights needed):

```powershell
D:\AI-Agents\scripts\link-agent.ps1 -Agent home-assistant -Workspace "D:\HomeAssistant\HomeAssistant TEST\Dev"
```

The junction disappears if the workspace is moved, deleted or cloned afresh — just run
the script again.

## Relationship to the system's own repo

This repo is for agent configuration. The systems are versioned separately; the Home
Assistant installation, for example, lives in `Levskislav/HomeAssistant`. In the
system's repo `.cursor\` is in `.gitignore`, to keep the separation clean and give the
rules a single source of truth — this one.

## Rule loading modes

| Frontmatter | When it applies |
|---|---|
| `alwaysApply: true` | every conversation |
| `globs: <pattern>` | when working on matching files |
| `alwaysApply: false` without globs | when the agent decides, based on `description` |

Keep `alwaysApply: true` files short — they enter the context of every session. One
rule, one topic; a long general rule is followed less reliably than several short ones.
