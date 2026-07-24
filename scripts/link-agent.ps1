<#
.SYNOPSIS
Links an agent from this repo to a Cursor workspace via a directory junction.

.DESCRIPTION
Cursor reads project rules only from <workspace>\.cursor\rules. This script points
that path at D:\AI-Agents\<agent>\rules, so the rules exist only once - in the repo.

No admin rights needed. Safe to re-run; it just recreates the link.

Messages are in English on purpose: Windows PowerShell 5.1 reads .ps1 files as ANSI
unless they carry a BOM, which mangles Cyrillic and breaks parsing.

.EXAMPLE
.\link-agent.ps1 -Agent home-assistant -Workspace "D:\HomeAssistant\HomeAssistant TEST\Dev"
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$Agent,
    [Parameter(Mandatory)][string]$Workspace
)

$ErrorActionPreference = 'Stop'

$repoRoot  = Split-Path $PSScriptRoot -Parent
$agentPath = Join-Path $repoRoot "$Agent\rules"
$linkPath  = Join-Path $Workspace '.cursor\rules'

if (-not (Test-Path -LiteralPath $agentPath -PathType Container)) {
    $known = Get-ChildItem -LiteralPath $repoRoot -Directory |
             Where-Object { $_.Name -notlike '_*' -and (Test-Path (Join-Path $_.FullName 'rules')) } |
             Select-Object -ExpandProperty Name
    throw "No agent '$Agent' ($agentPath is missing). Available: $($known -join ', ')"
}

if (-not (Test-Path -LiteralPath $Workspace -PathType Container)) {
    throw "Workspace does not exist: $Workspace"
}

$existing = Get-Item -LiteralPath $linkPath -ErrorAction SilentlyContinue
if ($existing) {
    if (-not $existing.LinkType) {
        throw "$linkPath is a real directory, not a link. Move its contents into the repo before replacing it."
    }
    if ($PSCmdlet.ShouldProcess($linkPath, 'Remove existing link')) {
        # .Delete() removes the junction itself; Remove-Item -Recurse risks deleting the target
        $existing.Delete()
    }
}

if ($PSCmdlet.ShouldProcess($linkPath, "Junction to $agentPath")) {
    New-Item -ItemType Directory -Path (Split-Path $linkPath -Parent) -Force | Out-Null
    New-Item -ItemType Junction -Path $linkPath -Target $agentPath | Out-Null

    $rules = @(Get-ChildItem -LiteralPath $linkPath -Filter *.mdc).Count
    Write-Host "OK: $linkPath -> $agentPath ($rules rules)" -ForegroundColor Green
}
