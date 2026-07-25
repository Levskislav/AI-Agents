# <Agent name>

| | |
|---|---|
| **System** | <what the agent manages> |
| **Workspace** | `<path to the workspace in Cursor>` |
| **System repo** | `<owner/repo or "none">` |
| **Reply language** | <Bulgarian / English> |

<Two or three lines on what the agent covers and where its boundary is.>

## Rules

| File | Contents | When loaded |
|---|---|---|
| `00-core.mdc` | role, language, principles | always |

## Linking to the workspace

```powershell
D:\AI-Agents\scripts\link-agent.ps1 -Agent <agent-folder> -Workspace "<path to the workspace>"
```

---

## How to add a new agent

1. Copy this folder under the name of the system, lowercase letters and hyphens only:

   ```powershell
   Copy-Item "D:\AI-Agents\_template" "D:\AI-Agents\<agent-folder>" -Recurse
   ```

2. Fill in the table above and delete this "How to add a new agent" section.
3. Write the rules in `rules\`. Start with `00-core.mdc` alone and add specific files
   when a real need shows up — not in advance.
4. Link it to the workspace with the script above.
5. Add a row for the agent to the table in the [repo README](../README.md). That index
   is the only place that has to be kept current.
