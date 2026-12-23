<#
.SYNOPSIS
    BluOrc v1.0.0 - Unified Installer for the blu Ecosystem (Windows PowerShell 5.1+ & Core)

.EXAMPLE
    irm https://raw.githubusercontent.com/YotaGod/bluorc/main/install.ps1 | iex
    .\install.ps1 --skills recommended --scope global --agent all
    .\install.ps1 -Skills bluarc,blupaw -Scope project -DryRun
#>

function Install-Bluorc {
    [CmdletBinding()]
    param(
        [string]$Skills = "",

        [ValidateSet("project", "global", IgnoreCase = $true)]
        [string]$Scope = "global",

        [ValidateSet("all", "codex", "claude", "antigravity", IgnoreCase = $true)]
        [string]$Agent = "all",

        [switch]$DryRun,
        [switch]$Upgrade,
        [switch]$NoPrompt,
        [switch]$Help
    )

    $ErrorActionPreference = "Stop"

    $RepoUrl = "https://github.com/YotaGod/bluorc"
    $BluorcRawBase = if ($env:BLUORC_RAW_BASE) { $env:BLUORC_RAW_BASE.TrimEnd('/') } else { "https://raw.githubusercontent.com/YotaGod/bluorc/main" }
    $Scope = $Scope.ToLowerInvariant()
    $Agent = $Agent.ToLowerInvariant()
    $SkillsExplicit = -not [string]::IsNullOrWhiteSpace($Skills)

    if ($Help) {
        Write-Output @"
BluOrc v1.0.0 - Unified Installer for the blu Ecosystem (Windows PowerShell)

Usage:
  irm $BluorcRawBase/install.ps1 | iex
  .\install.ps1 [options]

Options:
  --skills, -Skills <recommended|all|none|bluarc,blupaw,...>
      Skills to install alongside bluorc.
      If omitted, installs bluorc first and suggests recommended/optional blu skills.
      'recommended' installs bluorc + all recommended skills (skips optional like bluwus).
      'all' installs bluorc + all active skills (recommended + optional).
  --scope, -Scope <project|global>
      Install into current project or user home (default: global)
  --agent, -Agent <all|codex|claude|antigravity>
      Target AI agent skill directory (default: all)
  --dry-run, -DryRun
      Preview registry resolution, skill selection, and target paths without writing
  --upgrade, -Upgrade
      Overwrite existing blu* skill directories and clean stale files
  --no-prompt, -NoPrompt
      Skip interactive follow-up prompt (useful for CI/automation)
  --help, -Help, -h
      Show this help message

Available Skills:
  [recommended] bluarc  - Memetakan struktur & arsitektur proyek agar AI paham konteks tanpa membaca ulang seluruh file (hemat token).
  [recommended] bluger  - Mencari akar masalah (root cause) saat ada bug atau tes gagal dan memperbaikinya tanpa merusak fitur lain.
  [recommended] blupaw  - Menguji tampilan, tombol, dan alur pengguna secara otomatis (Web, Desktop, Mobile).
  [recommended] bluapi  - Menguji seluruh endpoint backend/API, validasi input, dan keamanan autentikasi.
  [optional]    bluwus  - Menjaga database Supabase free-tier tetap aktif otomatis setiap hari via GitHub Actions.

Repository:
  $RepoUrl
"@
        return
    }

    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    } catch {
        Write-Verbose "Unable to set TLS 1.2: $($_.Exception.Message)"
    }

    function Resolve-PSPathSafe {
        param([string]$RelOrAbs)
        return $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($RelOrAbs)
    }

    function Write-PreservingEncoding {
        param([string]$FilePath, [string]$Content)
        $UseBom = $false
        if (Test-Path $FilePath) {
            $Bytes = [System.IO.File]::ReadAllBytes($FilePath)
            if ($Bytes.Length -ge 3 -and $Bytes[0] -eq 0xEF -and $Bytes[1] -eq 0xBB -and $Bytes[2] -eq 0xBF) {
                $UseBom = $true
            }
        }
        $Encoding = [System.Text.UTF8Encoding]::new($UseBom)
        [System.IO.File]::WriteAllText($FilePath, $Content, $Encoding)
    }

    $TempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("bluorc-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $TempRoot -Force | Out-Null

    try {
        # 1. Resolve registry.json (local first unless BLUORC_FORCE_REMOTE=1)
        $RegistryPath = $null
        $RegistrySource = $null
        if ($env:BLUORC_FORCE_REMOTE -ne "1") {
            $RegCandidates = @()
            if ($PSScriptRoot) { $RegCandidates += (Join-Path $PSScriptRoot "registry.json") }
            $RegCandidates += (Resolve-PSPathSafe ".\registry.json")
            foreach ($cand in $RegCandidates) {
                if ($cand -and (Test-Path $cand)) {
                    $RegistryPath = $cand
                    $RegistrySource = "local ($cand)"
                    break
                }
            }
        }

        if (-not $RegistryPath) {
            $RegistryPath = Join-Path $TempRoot "registry.json"
            $RegUrl = "$BluorcRawBase/registry.json"
            Invoke-WebRequest -Uri $RegUrl -OutFile $RegistryPath -UseBasicParsing
            $RegistrySource = "remote ($RegUrl)"
        }

        $Registry = ([System.IO.File]::ReadAllText($RegistryPath)) | ConvertFrom-Json
        $Orchestrator = $Registry.orchestrator
        $AllSkills = @($Registry.skills)

        $SkillMap = @{}
        $ActiveIds = @()
        $RecommendedIds = @()
        $OptionalIds = @()

        $SkillMap[$Orchestrator.id] = $Orchestrator
        foreach ($s in $AllSkills) {
            $SkillMap[$s.id] = $s
            if ($s.status -eq "active") {
                $ActiveIds += $s.id
                if ($s.recommendation -eq "recommended") {
                    $RecommendedIds += $s.id
                } else {
                    $OptionalIds += $s.id
                }
            }
        }

        # 2. Build selected skill list (always includes bluorc orchestrator)
        $script:SelectedIds = @($Orchestrator.id)

        function Add-SelectedSkills {
            param([string]$Spec)
            $Norm = $Spec.Trim().ToLowerInvariant()
            if ($Norm -eq "all") {
                foreach ($id in $ActiveIds) {
                    if ($script:SelectedIds -notcontains $id) { $script:SelectedIds += $id }
                }
            } elseif ($Norm -eq "recommended") {
                foreach ($id in $RecommendedIds) {
                    if ($script:SelectedIds -notcontains $id) { $script:SelectedIds += $id }
                }
            } elseif ($Norm -in @("none", "bluorc", "")) {
                # Orchestrator only
            } else {
                $Requested = $Spec -split '[,\s]+' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ }
                foreach ($item in $Requested) {
                    if (-not $SkillMap.ContainsKey($item) -or $SkillMap[$item].status -ne "active") {
                        throw "Unknown skill '$item' in -Skills. Available skills: $($ActiveIds -join ', ')"
                    }
                    if ($item -eq $Orchestrator.id) { continue }
                    if ($script:SelectedIds -notcontains $item) { $script:SelectedIds += $item }
                }
            }
        }

        if ($SkillsExplicit) {
            Add-SelectedSkills -Spec $Skills
        } else {
            Add-SelectedSkills -Spec "bluorc"
        }

        Write-Output ""
        Write-Host "BluOrc v1.0.0 - Ecosystem Installer" -ForegroundColor Cyan
        Write-Output "[info] Registry: $RegistrySource"
        Write-Output "[info] Scope:    $Scope | Agent: $Agent | DryRun: $([bool]$DryRun) | Upgrade: $([bool]$Upgrade)"
        Write-Output "[info] Selected: $($script:SelectedIds -join ', ')"
        Write-Output ""

        function Get-TargetsForSkill {
            param([string]$SkillId)
            $Targets = @()
            if ($Scope -eq "project") {
                switch ($Agent) {
                    "all" {
                        $Targets += ".agents\skills\$SkillId"
                        if (Test-Path (Resolve-PSPathSafe ".codex")) { $Targets += ".codex\skills\$SkillId" }
                        if (Test-Path (Resolve-PSPathSafe ".claude")) { $Targets += ".claude\skills\$SkillId" }
                        if (Test-Path (Resolve-PSPathSafe ".agent")) { $Targets += ".agent\skills\$SkillId" }
                    }
                    "codex"       { $Targets += ".codex\skills\$SkillId" }
                    "claude"      { $Targets += ".claude\skills\$SkillId" }
                    "antigravity" { $Targets += ".agent\skills\$SkillId" }
                }
            } else {
                $HomeDir = $env:USERPROFILE
                switch ($Agent) {
                    "all" {
                        $Targets += (Join-Path $HomeDir ".agents\skills\$SkillId")
                        $Targets += (Join-Path $HomeDir ".codex\skills\$SkillId")
                        $Targets += (Join-Path $HomeDir ".claude\skills\$SkillId")
                        $Targets += (Join-Path $HomeDir ".gemini\antigravity\skills\$SkillId")
                    }
                    "codex"       { $Targets += (Join-Path $HomeDir ".codex\skills\$SkillId") }
                    "claude"      { $Targets += (Join-Path $HomeDir ".claude\skills\$SkillId") }
                    "antigravity" { $Targets += (Join-Path $HomeDir ".gemini\antigravity\skills\$SkillId") }
                }
            }
            return $Targets
        }

        function Find-LocalSkillDir {
            param($Entry)
            if ($env:BLUORC_FORCE_REMOTE -eq "1") { return $null }

            $RelPath = ($Entry.path -replace '/', '\')
            if ($Entry.id -eq $Orchestrator.id) {
                $Cands = @()
                if ($PSScriptRoot) { $Cands += (Join-Path $PSScriptRoot $RelPath) }
                $Cands += (Resolve-PSPathSafe ".\$RelPath")
                foreach ($cand in $Cands) {
                    if ($cand -and (Test-Path (Join-Path $cand "SKILL.md"))) {
                        return $cand
                    }
                }
                return $null
            }

            $Aliases = if ($Entry.local_aliases) { @($Entry.local_aliases) } else { @($Entry.id) }
            $Roots = @()
            if ($env:BLUORC_LOCAL_ROOT) { $Roots += $env:BLUORC_LOCAL_ROOT }
            if ($PSScriptRoot) { $Roots += (Split-Path -Parent $PSScriptRoot) }
            $Roots += (Split-Path -Parent (Resolve-PSPathSafe "."))

            foreach ($root in ($Roots | Select-Object -Unique)) {
                if (-not $root) { continue }
                foreach ($alias in $Aliases) {
                    $cand = Join-Path (Join-Path $root $alias) $RelPath
                    if (Test-Path (Join-Path $cand "SKILL.md")) {
                        return $cand
                    }
                }
            }
            return $null
        }

        function Stage-SkillFiles {
            param($Entry)
            $SkillId = $Entry.id
            $StageDir = Join-Path $TempRoot "stage-$SkillId"
            if (Test-Path $StageDir) { Remove-Item -Path $StageDir -Recurse -Force }
            New-Item -ItemType Directory -Path $StageDir -Force | Out-Null

            $LocalDir = Find-LocalSkillDir -Entry $Entry
            if ($LocalDir) {
                Get-ChildItem -Path $LocalDir -Force | Copy-Item -Destination $StageDir -Recurse -Force
                if (-not (Test-Path (Join-Path $StageDir "SKILL.md"))) {
                    throw "Local skill directory missing SKILL.md: $LocalDir"
                }
                return @{ StageDir = $StageDir; Source = "local ($LocalDir)" }
            }

            $Repo = $Entry.repo
            $Branch = if ($Entry.branch) { $Entry.branch } else { "main" }
            $RawBase = if ($SkillId -eq $Orchestrator.id -and $env:BLUORC_RAW_BASE) { $BluorcRawBase } else { $Entry.raw_base }
            $RelPath = $Entry.path
            $RelPathWin = $RelPath -replace '/', '\'

            if (($env:BLUORC_PREFER_RAW -ne "1") -and (Get-Command git -ErrorAction SilentlyContinue) -and $Repo) {
                $CloneDir = Join-Path $TempRoot "clone-$SkillId"
                if (Test-Path $CloneDir) { Remove-Item -Path $CloneDir -Recurse -Force }
                & git clone --depth 1 --branch $Branch --quiet $Repo $CloneDir 2>$null
                if ($LASTEXITCODE -eq 0 -and (Test-Path (Join-Path $CloneDir "$RelPathWin\SKILL.md"))) {
                    Get-ChildItem -Path (Join-Path $CloneDir $RelPathWin) -Force | Copy-Item -Destination $StageDir -Recurse -Force
                    return @{ StageDir = $StageDir; Source = "git ($Repo)" }
                }
            }

            if ($RawBase -and $Entry.files) {
                foreach ($rf in $Entry.files) {
                    $DestFile = Join-Path $StageDir ($rf -replace '/', '\')
                    $DestParent = Split-Path -Parent $DestFile
                    if (-not (Test-Path $DestParent)) {
                        New-Item -ItemType Directory -Path $DestParent -Force | Out-Null
                    }
                    $Url = "$($RawBase.TrimEnd('/'))/$RelPath/$rf"
                    Invoke-WebRequest -Uri $Url -OutFile $DestFile -UseBasicParsing
                }
                if (Test-Path (Join-Path $StageDir "SKILL.md")) {
                    return @{ StageDir = $StageDir; Source = "remote ($RawBase)" }
                }
            }

            throw "Could not fetch skill '$SkillId' from local or remote sources."
        }

        function Test-SkillOwnedDir {
            param([string]$Dir, [string]$SkillId)
            $AbsDir = Resolve-PSPathSafe $Dir
            $SkillFile = Join-Path $AbsDir "SKILL.md"
            if (-not (Test-Path $SkillFile)) { return $false }
            $Raw = [System.IO.File]::ReadAllText($SkillFile)
            return ($Raw -match "(?m)^name:\s*$([regex]::Escape($SkillId))\s*$")
        }

        function Test-DirHasEntry {
            param([string]$Dir)
            $AbsDir = Resolve-PSPathSafe $Dir
            if (-not (Test-Path $AbsDir)) { return $false }
            return ((Get-ChildItem -Path $AbsDir -Force | Measure-Object).Count -gt 0)
        }

        function Install-OneSkill {
            param([string]$SkillId)
            $Entry = $SkillMap[$SkillId]
            $Targets = @(Get-TargetsForSkill -SkillId $SkillId)

            $SkillDesc = if ($Entry.description) { $Entry.description } else { "" }

            if ($DryRun) {
                $LocalDir = Find-LocalSkillDir -Entry $Entry
                $SourceDesc = if ($LocalDir) { "local ($LocalDir)" } else { "remote ($($Entry.repo))" }
                Write-Output "[info] Skill '$SkillId' - $SkillDesc"
                Write-Output "       source: $SourceDesc"
                foreach ($TargetDir in $Targets) {
                    if ((Test-SkillOwnedDir -Dir $TargetDir -SkillId $SkillId) -and (-not $Upgrade)) {
                        Write-Output "[skip]   $TargetDir already installed (use --upgrade to overwrite)"
                    } else {
                        Write-Output "[dry]    install $SkillId -> $TargetDir"
                    }
                }
                return
            }

            $Staged = Stage-SkillFiles -Entry $Entry
            $StageDir = $Staged.StageDir
            Write-Output "[info] Skill '$SkillId' - $SkillDesc"
            Write-Output "       source: $($Staged.Source)"

            foreach ($TargetDir in $Targets) {
                $AbsTarget = Resolve-PSPathSafe $TargetDir
                if ((Test-Path $AbsTarget) -and (-not (Test-Path $AbsTarget -PathType Container))) {
                    throw "Target '$TargetDir' exists and is not a directory."
                }
                if ((Test-SkillOwnedDir -Dir $AbsTarget -SkillId $SkillId) -and (-not $Upgrade)) {
                    Write-Output "[skip]   $TargetDir already exists (use --upgrade to overwrite)"
                    continue
                }
                if ((Test-DirHasEntry -Dir $AbsTarget) -and (-not (Test-SkillOwnedDir -Dir $AbsTarget -SkillId $SkillId))) {
                    throw "Refusing to overwrite non-empty directory '$TargetDir' not owned by '$SkillId'."
                }

                $BackupDir = Join-Path $TempRoot ("backup-$SkillId-" + [guid]::NewGuid().ToString("N"))
                $HadExisting = Test-Path $AbsTarget
                if ($HadExisting) {
                    New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
                    Get-ChildItem -Path $AbsTarget -Force | Copy-Item -Destination $BackupDir -Recurse -Force
                    Remove-Item -Path $AbsTarget -Recurse -Force
                }

                try {
                    New-Item -ItemType Directory -Path $AbsTarget -Force | Out-Null
                    Get-ChildItem -Path $StageDir -Force | Copy-Item -Destination $AbsTarget -Recurse -Force
                } catch {
                    if (Test-Path $AbsTarget) { Remove-Item -Path $AbsTarget -Recurse -Force -ErrorAction SilentlyContinue }
                    if ($HadExisting -and (Test-Path $BackupDir)) {
                        New-Item -ItemType Directory -Path $AbsTarget -Force | Out-Null
                        Get-ChildItem -Path $BackupDir -Force | Copy-Item -Destination $AbsTarget -Recurse -Force
                    }
                    throw
                }
                Write-Output "[ok]     installed -> $TargetDir"
            }
        }

        function Show-InstalledSummary {
            Write-Output ""
            Write-Output "Summary of Selected Skills:"
            foreach ($id in $script:SelectedIds) {
                $desc = if ($SkillMap[$id].description) { $SkillMap[$id].description } else { "" }
                Write-Output ("  - {0,-10} - {1}" -f $id, $desc)
            }
        }

        function Show-EcosystemSuggestions {
            $RemRec = @($RecommendedIds | Where-Object { $script:SelectedIds -notcontains $_ })
            $RemOpt = @($OptionalIds | Where-Object { $script:SelectedIds -notcontains $_ })
            if ($RemRec.Count -eq 0 -and $RemOpt.Count -eq 0) { return }

            Write-Output ""
            Write-Output "Suggested blu Ecosystem Skills:"
            foreach ($id in $RemRec) {
                $note = if ($SkillMap[$id].recommendation_note) { $SkillMap[$id].recommendation_note } else { $SkillMap[$id].description }
                Write-Output ("  [recommended] {0,-10} - {1}" -f $id, $note)
            }
            foreach ($id in $RemOpt) {
                $note = if ($SkillMap[$id].recommendation_note) { $SkillMap[$id].recommendation_note } else { $SkillMap[$id].description }
                Write-Output ("  [optional]    {0,-10} - {1}" -f $id, $note)
            }
        }

        function Show-FollowupCommands {
            $ScopeFlag = if ($Scope -ne "global") { " --scope $Scope" } else { "" }
            $AgentFlag = if ($Agent -ne "all") { " --agent $Agent" } else { "" }
            $RemRec = @($RecommendedIds | Where-Object { $script:SelectedIds -notcontains $_ })
            $RemOpt = @($OptionalIds | Where-Object { $script:SelectedIds -notcontains $_ })

            Write-Output ""
            Write-Output "Install next with:"
            if ($RemRec.Count -gt 0) {
                Write-Output "  # Recommended skills ($($RecommendedIds -join ', ')):"
                Write-Output "  .\install.ps1 --skills recommended$ScopeFlag$AgentFlag"
                Write-Output "  # Or pick specific skills (e.g. add optional bluwus if you use Supabase):"
                Write-Output "  .\install.ps1 --skills bluarc,bluger,bluwus$ScopeFlag$AgentFlag"
            } elseif ($RemOpt.Count -gt 0) {
                Write-Output "  # Optional skills (only if needed, e.g. bluwus for Supabase):"
                Write-Output "  .\install.ps1 --skills $($RemOpt -join ',')$ScopeFlag$AgentFlag"
            }
        }

        # 3. Install selected skills
        foreach ($SkillId in $script:SelectedIds) {
            Install-OneSkill -SkillId $SkillId
        }

        # 4. Sync AGENTS.md / CLAUDE.md on project scope
        function Sync-BluorcBlock {
            param([string]$FilePath, [string]$SkillRef)
            $Block = @"
<!-- bluorc:start -->
## BluOrc - Ecosystem Orchestrator
- Before non-trivial coding, debugging, API, UI, or Supabase tasks, read ``$SkillRef`` and follow its 4-step routing rules.
- Skip ``blu*`` skills for minor typo, text, or styling edits, and never call a ``blu*`` skill that is not installed.
<!-- bluorc:end -->
"@
            if ($DryRun) {
                Write-Output "[dry]  sync bluorc block in $FilePath ($SkillRef)"
                return
            }

            $AbsPath = Resolve-PSPathSafe $FilePath
            if (Test-Path $AbsPath) {
                $Raw = [System.IO.File]::ReadAllText($AbsPath)
                if ($Raw -match [regex]::Escape("<!-- bluorc:start -->")) {
                    $Updated = [regex]::Replace($Raw, "(?s)<!-- bluorc:start -->.*?<!-- bluorc:end -->", $Block)
                    Write-PreservingEncoding -FilePath $AbsPath -Content $Updated
                } else {
                    $Sep = if ($Raw.EndsWith("`n")) { "`n" } else { "`n`n" }
                    Write-PreservingEncoding -FilePath $AbsPath -Content ($Raw + $Sep + $Block + "`n")
                }
            } else {
                $ParentDir = Split-Path -Parent $AbsPath
                if ($ParentDir -and (-not (Test-Path $ParentDir))) {
                    New-Item -ItemType Directory -Path $ParentDir -Force | Out-Null
                }
                Write-PreservingEncoding -FilePath $AbsPath -Content ($Block + "`n")
            }
            Write-Output "[ok]   synced $FilePath"
        }

        if ($Scope -eq "project") {
            Write-Output ""
            Write-Output "[info] Syncing project agent instructions..."
            $AgentsRef = ".agents/skills/bluorc/SKILL.md"
            if (($Agent -eq "codex") -or (Test-Path (Resolve-PSPathSafe ".codex\skills\bluorc\SKILL.md"))) {
                if (Test-Path (Resolve-PSPathSafe ".codex\skills\bluorc\SKILL.md")) { $AgentsRef = ".codex/skills/bluorc/SKILL.md" }
                elseif ($Agent -eq "codex") { $AgentsRef = ".codex/skills/bluorc/SKILL.md" }
            } elseif (($Agent -eq "antigravity") -or (Test-Path (Resolve-PSPathSafe ".agent\skills\bluorc\SKILL.md"))) {
                if (Test-Path (Resolve-PSPathSafe ".agent\skills\bluorc\SKILL.md")) { $AgentsRef = ".agent/skills/bluorc/SKILL.md" }
                elseif ($Agent -eq "antigravity") { $AgentsRef = ".agent/skills/bluorc/SKILL.md" }
            }

            $ClaudeRef = ".claude/skills/bluorc/SKILL.md"
            if (($Agent -eq "all") -and (-not (Test-Path (Resolve-PSPathSafe ".claude\skills\bluorc\SKILL.md")))) {
                $ClaudeRef = $AgentsRef
            }

            if ($Agent -in @("all", "codex", "antigravity")) {
                Sync-BluorcBlock -FilePath "AGENTS.md" -SkillRef $AgentsRef
            }
            if ($Agent -in @("all", "claude")) {
                Sync-BluorcBlock -FilePath "CLAUDE.md" -SkillRef $ClaudeRef
            }
        }

        # 5. Guided ecosystem recommendations & optional interactive install
        Show-InstalledSummary
        Show-EcosystemSuggestions

        $IsInteractive = (-not $DryRun) -and (-not $NoPrompt) -and [Environment]::UserInteractive -and (-not [Console]::IsInputRedirected) -and (-not [Console]::IsOutputRedirected)
        if ((-not $SkillsExplicit) -and $IsInteractive) {
            Write-Output ""
            Write-Output "Install additional blu ecosystem skills now?"
            Write-Output "  [1] Recommended ($($RecommendedIds -join ', '))"
            Write-Output "  [2] All active (includes optional: $($OptionalIds -join ', '))"
            Write-Output "  [3] Custom selection (comma-separated, e.g. bluarc,bluger)"
            Write-Output "  [4] Skip for now (keep BluOrc only) [default: 4]"
            $Choice = Read-Host "Choice [1-4]"
            $ExtraSpec = switch ($Choice.Trim()) {
                "1" { "recommended" }
                "2" { "all" }
                "3" { Read-Host "Enter skill IDs (comma-separated)" }
                default { "" }
            }

            if (-not [string]::IsNullOrWhiteSpace($ExtraSpec)) {
                $PrevCount = $script:SelectedIds.Count
                Add-SelectedSkills -Spec $ExtraSpec
                Write-Output ""
                for ($idx = $PrevCount; $idx -lt $script:SelectedIds.Count; $idx++) {
                    Install-OneSkill -SkillId $script:SelectedIds[$idx]
                }
                Show-InstalledSummary
                Show-EcosystemSuggestions
            } else {
                Show-FollowupCommands
            }
        } else {
            $HasUnselected = $false
            foreach ($id in $ActiveIds) {
                if ($script:SelectedIds -notcontains $id) {
                    $HasUnselected = $true
                    break
                }
            }
            if ($HasUnselected) {
                Show-FollowupCommands
            }
        }

        Write-Output ""
        Write-Output "[ok]   Done ($RepoUrl)."
    } finally {
        if (Test-Path $TempRoot) {
            Remove-Item -Path $TempRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

# Translate both GNU-style (--skills, --dry-run, ...) and PowerShell-style (-Skills, -DryRun, ...) arguments
$MappedParams = @{}
$RawArgs = @($args)
$i = 0
while ($i -lt $RawArgs.Count) {
    $tok = [string]$RawArgs[$i]
    switch -Regex ($tok) {
        '^(--skills|-Skills)$' {
            if ($i + 1 -ge $RawArgs.Count) { throw "Missing value for $tok" }
            $val = $RawArgs[$i + 1]
            $MappedParams['Skills'] = if ($val -is [System.Array]) { $val -join ',' } else { [string]$val }
            $i += 2
        }
        '^(--skills|-Skills)[:=](.+)$' {
            $MappedParams['Skills'] = $Matches[2]
            $i += 1
        }
        '^(--scope|-Scope)$' {
            if ($i + 1 -ge $RawArgs.Count) { throw "Missing value for $tok" }
            $MappedParams['Scope'] = [string]$RawArgs[$i + 1]
            $i += 2
        }
        '^(--scope|-Scope)[:=](.+)$' {
            $MappedParams['Scope'] = $Matches[2]
            $i += 1
        }
        '^(--agent|-Agent)$' {
            if ($i + 1 -ge $RawArgs.Count) { throw "Missing value for $tok" }
            $MappedParams['Agent'] = [string]$RawArgs[$i + 1]
            $i += 2
        }
        '^(--agent|-Agent)[:=](.+)$' {
            $MappedParams['Agent'] = $Matches[2]
            $i += 1
        }
        '^(--dry-run|-DryRun)$' {
            $MappedParams['DryRun'] = $true
            $i += 1
        }
        '^(--upgrade|-Upgrade)$' {
            $MappedParams['Upgrade'] = $true
            $i += 1
        }
        '^(--no-prompt|-NoPrompt)$' {
            $MappedParams['NoPrompt'] = $true
            $i += 1
        }
        '^(--help|-Help|-h)$' {
            $MappedParams['Help'] = $true
            $i += 1
        }
        default {
            throw "Unknown option: $tok. Run with --help for usage."
        }
    }
}

Install-Bluorc @MappedParams
