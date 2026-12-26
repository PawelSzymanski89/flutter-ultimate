<#
.SYNOPSIS
    Test runner for Flutter Ultimate Skill and Static Code Analyzer.
.DESCRIPTION
    Validates SKILL.md specification limits, Claude Code plugin packaging,
    CLI contracts, single-finding JSON array schema, fixtures (positive, negative, suppression),
    and cross-platform Bash <-> PowerShell JSON output parity.
#>

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = Split-Path -Parent $ScriptDir

$Passed = 0
$Failed = 0

function Report-Assert($Name, [bool]$Condition, $Details = "") {
    if ($Condition) {
        Write-Host "  [PASS] $Name" -ForegroundColor Green
        $script:Passed++
    } else {
        Write-Host "  [FAIL] $Name" -ForegroundColor Red
        if ($Details) {
            Write-Host "         $Details" -ForegroundColor Yellow
        }
        $script:Failed++
    }
}

Write-Host "=================================================="
Write-Host " Flutter Ultimate Test Suite (PowerShell)"
Write-Host " Project: $ProjectRoot"
Write-Host "=================================================="

# 1. Validate SKILL.md & Plugin Architecture
Write-Host "`n[1/6] Validating SKILL.md & Plugin Architecture..." -ForegroundColor Cyan
$SkillPath = Join-Path $ProjectRoot "SKILL.md"
if (-not (Test-Path $SkillPath)) {
    Report-Assert "SKILL.md exists" $false "File not found at $SkillPath"
} else {
    $SkillLines = Get-Content $SkillPath -Encoding UTF8
    Report-Assert "SKILL.md exists" $true
    Report-Assert "SKILL.md line count < 500 lines" ($SkillLines.Length -lt 500) "Current line count: $($SkillLines.Length)"

    $LongLines = @()
    for ($i = 0; $i -lt $SkillLines.Length; $i++) {
        if ($SkillLines[$i].Length -gt 300) {
            $LongLines += ($i + 1)
        }
    }
    Report-Assert "SKILL.md max line length <= 300 chars" ($LongLines.Count -eq 0) "Lines exceeding 300 chars: $($LongLines -join ', ')"

    $SkillContent = $SkillLines -join "`n"
    $HasFrontmatter = $SkillContent -match "^---\r?\n([\s\S]*?)\r?\n---"
    Report-Assert "SKILL.md contains YAML frontmatter" $HasFrontmatter
    if ($HasFrontmatter) {
        Report-Assert "SKILL.md has name: flutter-ultimate" ($SkillContent -match "name:\s*flutter-ultimate")
        Report-Assert "SKILL.md has description" ($SkillContent -match "description:\s*.+")
        Report-Assert "allowed-tools does not contain PowerShell" (-not ($SkillContent -match "allowed-tools:.*PowerShell"))
    }
}

# Every references/<name>.md cited by the skill, the session mode and the commands exists at the repository root
$RefSources = @($SkillPath, (Join-Path $ProjectRoot "hooks\mode.md")) + @(Get-ChildItem (Join-Path $ProjectRoot "commands") -Filter "*.md" | ForEach-Object { $_.FullName })
$CitedRefs = @($RefSources | ForEach-Object { [regex]::Matches((Get-Content $_ -Raw -Encoding UTF8), "references/[A-Za-z0-9_.-]+\.md") | ForEach-Object { $_.Value } } | Sort-Object -Unique)
$MissingRefs = @($CitedRefs | Where-Object { -not (Test-Path (Join-Path $ProjectRoot $_)) })
Report-Assert "Every references/*.md cited in SKILL.md, hooks/mode.md and commands/*.md exists" ($CitedRefs.Count -gt 0 -and $MissingRefs.Count -eq 0) "Missing: $($MissingRefs -join ', ')"

# Validate Plugin Packaging files
$PluginManifest = Join-Path $ProjectRoot ".claude-plugin\plugin.json"
$MarketplaceManifest = Join-Path $ProjectRoot ".claude-plugin\marketplace.json"
$PluginSkill = Join-Path $ProjectRoot "skills\flutter-ultimate\SKILL.md"
$CmdAudit = Join-Path $ProjectRoot "commands\audit.md"
$CmdReview = Join-Path $ProjectRoot "commands\review.md"

Report-Assert "plugin.json exists" (Test-Path $PluginManifest)
Report-Assert "marketplace.json exists" (Test-Path $MarketplaceManifest)

$PluginJsonVersion = (Get-Content $PluginManifest -Raw | ConvertFrom-Json).version
$Market = Get-Content $MarketplaceManifest -Raw | ConvertFrom-Json
$ShVersion = [regex]::Match((Get-Content (Join-Path $ProjectRoot "scripts\audit-flutter.sh") -Raw), '(?m)^SCRIPT_VERSION="([^"]+)"').Groups[1].Value
$PsVersion = [regex]::Match((Get-Content (Join-Path $ProjectRoot "scripts\audit-flutter.ps1") -Raw), '(?m)^\$ScriptVersion = "([^"]+)"').Groups[1].Value
$AllVersions = @($PluginJsonVersion, $Market.metadata.version) + @($Market.plugins | ForEach-Object { $_.version }) + @($ShVersion, $PsVersion)
Report-Assert "Version in plugin.json equals marketplace.json and both scanners" (@($AllVersions | Where-Object { $_ -ne $PluginJsonVersion }).Count -eq 0) "plugin.json, marketplace.json, audit-flutter.sh, audit-flutter.ps1: $($AllVersions -join ' ')"
Report-Assert "skills/flutter-ultimate/SKILL.md exists" (Test-Path $PluginSkill)

if (Test-Path $PluginSkill) {
    $SkillHash = (Get-FileHash $SkillPath -Algorithm SHA256).Hash
    $PluginSkillHash = (Get-FileHash $PluginSkill -Algorithm SHA256).Hash
    Report-Assert "SKILL.md and skills/flutter-ultimate/SKILL.md are synchronized" ($SkillHash -eq $PluginSkillHash)
}

Report-Assert "commands/audit.md exists" (Test-Path $CmdAudit)
if (Test-Path $CmdAudit) {
    $CmdAuditContent = Get-Content $CmdAudit -Raw -Encoding UTF8
    Report-Assert "commands/audit.md has description" ($CmdAuditContent -match "description:\s*.+")
}

Report-Assert "commands/review.md exists" (Test-Path $CmdReview)
if (Test-Path $CmdReview) {
    $CmdReviewContent = Get-Content $CmdReview -Raw -Encoding UTF8
    Report-Assert "commands/review.md has description" ($CmdReviewContent -match "description:\s*.+")
}

# Validate and test activate.js hook
$HookActivate = Join-Path $ProjectRoot "hooks\activate.js"
$PositiveDir = Join-Path $ProjectRoot "test\fixtures\positive"
Report-Assert "hooks/activate.js exists" (Test-Path $HookActivate)
if (Test-Path $HookActivate) {
    Push-Location $ProjectRoot
    try {
        $ActNonFlutter = (& node $HookActivate 2>&1) -join "`n"
        Report-Assert "activate.js in non-Flutter directory prints nothing" ($ActNonFlutter -eq "") "Output: $ActNonFlutter"
    } finally {
        Pop-Location
    }

    Push-Location $PositiveDir
    try {
        $ActFlutter = (& node $HookActivate 2>&1) -join "`n"
        Report-Assert "activate.js in Flutter workspace activates full mode" ($ActFlutter -match "FLUTTER ULTIMATE MODE ACTIVE")
    } finally {
        Pop-Location
    }
}

# Signature rule: one block, identical in four files, listing exactly the IDs the scanner prints
$SignatureBlock = {
    param($File)
    $Text = (Get-Content (Join-Path $ProjectRoot $File) -Raw -Encoding UTF8) -replace "`r", ""
    [regex]::Match($Text, "(?s)<!-- signature-rule:start -->.*?<!-- signature-rule:end -->").Value
}
$RuleBlock = & $SignatureBlock "SKILL.md"
$BlockDiff = @("hooks/mode.md", "commands/audit.md", "commands/review.md" | Where-Object { (& $SignatureBlock $_) -cne $RuleBlock })
Report-Assert "Signature rule block is identical in SKILL.md, hooks/mode.md and both commands" ($RuleBlock -ne "" -and $BlockDiff.Count -eq 0) "Missing or different: $($BlockDiff -join ' ')"
$RuleIds = @([regex]::Matches($RuleBlock, '`([A-Z]+-?[0-9]+)`') | ForEach-Object { $_.Groups[1].Value } | Sort-Object) -join " "
$ScannerIds = @([regex]::Matches((Get-Content (Join-Path $ProjectRoot "scripts/audit-flutter.ps1") -Raw), '-TrapId "([A-Z0-9-]+)"') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique) -join " "
Report-Assert "Signature rule lists exactly the scanner's rule IDs" ($RuleIds -ne "" -and $RuleIds -ceq $ScannerIds) "Rule: $RuleIds Scanner: $ScannerIds"

$BadYaml = @(Get-ChildItem (Join-Path $ProjectRoot "commands") -Filter "*.md" | ForEach-Object {
    $Front = [regex]::Match(((Get-Content $_.FullName -Raw -Encoding UTF8) -replace "`r", ""), "(?s)^---\n(.*?)\n---").Groups[1].Value
    foreach ($FrontLine in $Front -split "\n") { if ($FrontLine -match "^[A-Za-z-]+: [^`"'].*: ") { "$($_.Name): $FrontLine" } }
})
Report-Assert "Command frontmatter values containing ': ' are quoted" ($BadYaml.Count -eq 0) ($BadYaml -join "; ")

# Hook events: SubagentStart, UserPromptSubmit (off / on), per-session state, stdin edge cases
$TempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("fu-tests-" + [guid]::NewGuid().ToString("N"))
$null = New-Item -ItemType Directory -Path $TempRoot
$SavedConfigDir = $env:CLAUDE_CONFIG_DIR
$env:CLAUDE_CONFIG_DIR = Join-Path $TempRoot "claude"
$RunHook = {
    param($Dir, [string[]]$HookArgs, $Stdin)
    Push-Location $Dir
    try { ($Stdin | & node $HookActivate @HookArgs 2>&1) -join "`n" } finally { Pop-Location }
}
# The last line of mode.md names the audit command, so a cut output fails here
$IsMode = { param($Text) $Text -match "^# FLUTTER ULTIMATE MODE ACTIVE" -and $Text -match "/flutter-ultimate:audit" }
$S1 = '{"session_id":"s-1","source":"compact"}'
$S2 = '{"session_id":"s-2","source":"startup"}'
try {
    $SubText = ""
    try {
        $SubOut = (& $RunHook $PositiveDir @("SubagentStart") $S1 | ConvertFrom-Json).hookSpecificOutput
        if ($SubOut.hookEventName -ceq "SubagentStart") { $SubText = $SubOut.additionalContext }
    } catch { $SubText = $_.Exception.Message }
    Report-Assert "SubagentStart in a Flutter project returns the mode as additionalContext" (& $IsMode $SubText) $SubText
    Report-Assert "SubagentStart outside a Flutter project prints nothing" ((& $RunHook $ProjectRoot @("SubagentStart") $S1) -eq "")
    $StartOut = & $RunHook $PositiveDir @() $S1
    Report-Assert 'Hook output has the real plugin path, not ${CLAUDE_PLUGIN_ROOT}' ("$StartOut$SubText".Contains("$ProjectRoot/references/") -and -not "$StartOut$SubText".Contains('${CLAUDE_PLUGIN_ROOT}'))
    Report-Assert "UserPromptSubmit ignores an ordinary prompt" ((& $RunHook $PositiveDir @("UserPromptSubmit") '{"session_id":"s-1","prompt":"turn flutter-ultimate off"}') -eq "")

    $OffOut = & $RunHook $PositiveDir @("UserPromptSubmit") '{"session_id":"s-1","prompt":"  Flutter-Ultimate OFF\n"}'
    Report-Assert "'flutter-ultimate off' answers with one line" ($OffOut -match "is off in this session" -and -not $OffOut.Contains("`n")) $OffOut
    Report-Assert "After off, SessionStart (compact) prints nothing" ((& $RunHook $PositiveDir @() $S1) -eq "")
    Report-Assert "After off, SubagentStart prints nothing" ((& $RunHook $PositiveDir @("SubagentStart") $S1) -eq "")
    Report-Assert "After off, another session still gets the mode" (& $IsMode (& $RunHook $PositiveDir @() $S2))
    Report-Assert "'flutter-ultimate on' prints the mode" (& $IsMode (& $RunHook $PositiveDir @("UserPromptSubmit") '{"session_id":"s-1","prompt":"flutter-ultimate on"}'))
    Report-Assert "After on, SessionStart prints the mode again" (& $IsMode (& $RunHook $PositiveDir @() $S1))

    $null = & $RunHook $PositiveDir @("UserPromptSubmit") '{"session_id":"../evil","prompt":"flutter-ultimate off"}'
    Report-Assert "A session_id outside [A-Za-z0-9_-]+ writes no state" (-not (Test-Path (Join-Path $env:CLAUDE_CONFIG_DIR "evil")))
    Report-Assert "Empty stdin behaves as mode on" (& $IsMode (& $RunHook $PositiveDir @() ""))
    Report-Assert "Invalid JSON on stdin behaves as mode on" (& $IsMode (& $RunHook $PositiveDir @() "{oops"))
    Report-Assert "JSON null on stdin behaves as mode on" (& $IsMode (& $RunHook $PositiveDir @() "null"))

    $HangInfo = New-Object System.Diagnostics.ProcessStartInfo
    $HangInfo.FileName = "node"
    $HangInfo.Arguments = "`"$HookActivate`""
    $HangInfo.WorkingDirectory = $PositiveDir
    $HangInfo.UseShellExecute = $false
    $HangInfo.RedirectStandardInput = $true
    $HangInfo.RedirectStandardOutput = $true
    $HangProc = [System.Diagnostics.Process]::Start($HangInfo)
    $HangRead = $HangProc.StandardOutput.ReadToEndAsync()
    $HangExited = $HangProc.WaitForExit(5000)
    if (-not $HangExited) { $HangProc.Kill() }
    Report-Assert "Hanging stdin behaves as mode on" (& $IsMode $HangRead.Result)
    Report-Assert "Hanging stdin is cut off after about 1 s" $HangExited
} finally {
    $env:CLAUDE_CONFIG_DIR = $SavedConfigDir
}

# 2. Test CLI Contract & Error Handling
Write-Host "`n[2/6] Testing CLI Contract & Error Handling..." -ForegroundColor Cyan
$AuditPs1 = Join-Path $ProjectRoot "scripts\audit-flutter.ps1"

$NonExistentDir = Join-Path $ProjectRoot "non_existent_directory"
$InvOutput = & $AuditPs1 -Target $NonExistentDir -Json 2>&1
$InvExit = $LASTEXITCODE
Report-Assert "Non-existent target directory exits with code 2" ($InvExit -eq 2) "Actual exit code: $InvExit"

$null = & $AuditPs1 -Target (Join-Path $ProjectRoot "test\fixtures\single") -Json -FailOn BOGUS 2>&1
$BadFailOnExit = $LASTEXITCODE
Report-Assert "-FailOn with an invalid value exits with code 2" ($BadFailOnExit -eq 2) "Actual exit code: $BadFailOnExit"

# 3. Test audit-flutter.ps1 on Positive Fixture
Write-Host "`n[3/6] Testing audit-flutter.ps1 Positive Fixture..." -ForegroundColor Cyan
$PositiveDir = Join-Path $ProjectRoot "test\fixtures\positive"

$PosOutput = & $AuditPs1 -Target $PositiveDir -Json 2>&1
$PosExit = $LASTEXITCODE
Report-Assert "Positive fixture returns exit code 1 (violations detected)" ($PosExit -eq 1) "Actual exit code: $PosExit"

try {
    $PosJson = $PosOutput | ConvertFrom-Json
    $DetectedTraps = @($PosJson | ForEach-Object { $_.trapId })

    $ExpectedTraps = @(
        "P03", "P32", "P07", "P12", "P19", "P21", "P26", "P27",
        "K01", "W01", "W03", "W05", "W06", "W14", "W21",
        "LINT-02", "GDPR-01", "GDPR-02", "GDPR-03", "GDPR-04"
    )

    foreach ($trap in $ExpectedTraps) {
        $found = $DetectedTraps -contains $trap
        Report-Assert "Positive fixture detects $trap" $found
    }

    # Full records (severity, trapId, file, line, message) must equal test/fixtures/positive/expected.json
    $RecordKeys = {
        param($Records)
        @($Records | ForEach-Object { "$($_.severity)|$($_.trapId)|$($_.file -replace '\\', '/')|$([int]$_.line)|$($_.message)" } | Sort-Object)
    }
    $ExpectedRecords = Get-Content (Join-Path $PositiveDir "expected.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    $ExpectedKeys = & $RecordKeys $ExpectedRecords
    $ExpectedCount = $ExpectedKeys.Count
    $ActualKeys = & $RecordKeys $PosJson
    $KeyDiff = Compare-Object $ExpectedKeys $ActualKeys -CaseSensitive
    Report-Assert "Positive fixture: $ExpectedCount findings equal to expected.json (severity, trapId, file, line, message)" ($ExpectedCount -gt 0 -and $ActualKeys.Count -eq $ExpectedCount -and $null -eq $KeyDiff) "Expected $ExpectedCount, got $($ActualKeys.Count); diff: $($KeyDiff | Out-String)"

    # Dart files are scanned in ordinal order of the path relative to -Target, whatever order the file system lists them in.
    # lib/Zeta.dart sorts before lib/alpha.dart only by code point; a case-insensitive or culture order reverses them.
    $DartSeq = [System.Collections.Generic.List[string]]::new()
    foreach ($r in @($PosJson)) {
        $f = $r.file -replace '\\', '/'
        if ($f.EndsWith(".dart") -and ($DartSeq.Count -eq 0 -or -not $DartSeq[$DartSeq.Count - 1].Equals($f))) { $DartSeq.Add($f) }
    }
    $OrdinalSeq = [string[]]@([System.Collections.Generic.HashSet[string]]::new([string[]]$DartSeq.ToArray(), [StringComparer]::Ordinal))
    [Array]::Sort($OrdinalSeq, [StringComparer]::Ordinal)
    $OrderOk = $DartSeq.Contains("lib/Zeta.dart") -and $DartSeq.Contains("lib/alpha.dart") -and $DartSeq.Count -eq $OrdinalSeq.Count
    for ($i = 0; $OrderOk -and $i -lt $OrdinalSeq.Count; $i++) { $OrderOk = $DartSeq[$i].Equals($OrdinalSeq[$i]) }
    Report-Assert "Positive fixture: Dart files appear in ordinal path order (lib/Zeta.dart before lib/alpha.dart)" $OrderOk "File order: $($DartSeq -join ' ')"

    # -Disable: listed rules leave every output and the exit code; unknown IDs are a CLI error
    $DisOutput = & $AuditPs1 -Target $PositiveDir -Json -Disable GDPR-01,GDPR-02,GDPR-03,GDPR-04 2>&1
    $DisJson = $DisOutput | ConvertFrom-Json
    $DisJson = @($DisJson)
    $DisGdpr = @($DisJson | Where-Object { $_.trapId -like "GDPR-*" }).Count
    Report-Assert "-Disable GDPR-01,GDPR-02,GDPR-03,GDPR-04 removes every GDPR-* finding and nothing else" ($DisGdpr -eq 0 -and $DisJson.Count -eq ($ExpectedCount - 4)) "GDPR: $DisGdpr, total: $($DisJson.Count)"
    $null = & $AuditPs1 -Target $PositiveDir -Json -Disable P03,NOPE 2>&1
    $DisUnknownExit = $LASTEXITCODE
    Report-Assert "-Disable with an unknown rule ID exits with code 2" ($DisUnknownExit -eq 2) "Actual exit code: $DisUnknownExit"

    # -RespectIgnore drops exactly the K01 records under "// ignore[_for_file]: use_build_context_synchronously";
    # -Exclude drops exactly the records of the matched file. Both compared with expected.json record by record.
    $RiJson = (& $AuditPs1 -Target $PositiveDir -Json -RespectIgnore 2>&1) | ConvertFrom-Json
    $RiJson = @($RiJson)
    $RiGone = @("K01|lib/lint_ignore_file.dart|15|", "K01|lib/sample.dart|339|", "K01|lib/sample.dart|345|", "K01|lib/sample.dart|350|", "K01|lib/sample.dart|356|")
    $RiWant = @($ExpectedKeys | Where-Object { $k = $_; @($RiGone | Where-Object { $k.Contains($_) }).Count -eq 0 })
    $RiDiff = Compare-Object $RiWant (& $RecordKeys $RiJson) -CaseSensitive
    Report-Assert "-RespectIgnore removes the 5 K01 records under use_build_context_synchronously ignores (line above, list, line end, statement, file) and nothing else" ($RiWant.Count -eq ($ExpectedCount - 5) -and $null -eq $RiDiff) "Want $($RiWant.Count), got $($RiJson.Count); diff: $($RiDiff | Out-String)"

    $ExJson = (& $AuditPs1 -Target $PositiveDir -Json -Exclude '*sam?le.dart' 2>&1) | ConvertFrom-Json
    $ExJson = @($ExJson)
    $ExWant = @($ExpectedKeys | Where-Object { -not $_.Contains("|lib/sample.dart|") })
    $ExDiff = Compare-Object $ExWant (& $RecordKeys $ExJson) -CaseSensitive
    Report-Assert "-Exclude '*sam?le.dart' removes every lib/sample.dart record and nothing else" ($ExWant.Count -lt $ExpectedCount -and $null -eq $ExDiff) "Want $($ExWant.Count), got $($ExJson.Count); diff: $($ExDiff | Out-String)"
    $null = & $AuditPs1 -Target $PositiveDir -Json -Exclude '' 2>&1
    $ExEmptyExit = $LASTEXITCODE
    $null = & $AuditPs1 -Target $PositiveDir -Json -Exclude 'lib/x.dart,' 2>&1
    $ExTrailingExit = $LASTEXITCODE
    Report-Assert "-Exclude with an empty pattern exits with code 2" ($ExEmptyExit -eq 2 -and $ExTrailingExit -eq 2) "Actual exit codes: $ExEmptyExit / $ExTrailingExit"
} catch {
    Report-Assert "Positive fixture returns valid JSON" $false $_.Exception.Message
}

# 4. Test Single-Finding JSON Array Contract & Strict Mode
Write-Host "`n[4/6] Testing Single-Finding JSON Array Contract & Strict Mode..." -ForegroundColor Cyan
$SingleDir = Join-Path $ProjectRoot "test\fixtures\single"
$SingleOutput = & $AuditPs1 -Target $SingleDir -Json 2>&1
$SingleExit = $LASTEXITCODE
Report-Assert "Single finding (MEDIUM) without -Strict returns exit code 0" ($SingleExit -eq 0) "Actual exit code: $SingleExit"

$SingleStrictOutput = & $AuditPs1 -Target $SingleDir -Json -Strict 2>&1
$SingleStrictExit = $LASTEXITCODE
Report-Assert "Single finding with -Strict returns exit code 1" ($SingleStrictExit -eq 1) "Actual exit code: $SingleStrictExit"

$null = & $AuditPs1 -Target $SingleDir -Json -FailOn HIGH 2>&1
$FailOnHighExit = $LASTEXITCODE
Report-Assert "Single finding (MEDIUM) with -FailOn HIGH returns exit code 0" ($FailOnHighExit -eq 0) "Actual exit code: $FailOnHighExit"
$null = & $AuditPs1 -Target $SingleDir -Json -FailOn LOW 2>&1
$FailOnLowExit = $LASTEXITCODE
Report-Assert "Single finding (MEDIUM) with -FailOn LOW returns exit code 1" ($FailOnLowExit -eq 1) "Actual exit code: $FailOnLowExit"

$SingleStr = ($SingleOutput -join "`n").Trim()
$IsArrayFormat = ($SingleStr.StartsWith("[") -and $SingleStr.EndsWith("]"))
Report-Assert "Single finding outputs valid JSON array [{...}]" $IsArrayFormat "Output: $SingleStr"

try {
    $SingleJson = $SingleOutput | ConvertFrom-Json
    Report-Assert "Single finding JSON has exactly 1 element" ($SingleJson.Count -eq 1) "Count: $($SingleJson.Count)"
} catch {
    Report-Assert "Single finding JSON parse" $false $_.Exception.Message
}

# 4b. SARIF output contract
Write-Host "`n[4b/6] Testing SARIF output..." -ForegroundColor Cyan
$PluginVersion = (Get-Content (Join-Path $ProjectRoot ".claude-plugin\plugin.json") -Raw | ConvertFrom-Json).version
$SarifPos = (& $AuditPs1 -Target $PositiveDir -Sarif 2>&1) -join "`n"
try {
    $SarifDoc = $SarifPos | ConvertFrom-Json
    $Run = $SarifDoc.runs[0]
    $RuleIds = @($Run.tool.driver.rules | ForEach-Object { $_.id })
    $AllRuled = $true
    foreach ($r in $Run.results) { if ($RuleIds -notcontains $r.ruleId) { $AllRuled = $false } }
    Report-Assert "Positive fixture -Sarif is SARIF 2.1.0 with one result per JSON finding and rules for every ruleId" ($SarifDoc.version -eq "2.1.0" -and @($Run.results).Count -eq @($PosJson).Count -and $AllRuled) "version=$($SarifDoc.version) results=$(@($Run.results).Count) json=$(@($PosJson).Count)"
    Report-Assert "SARIF driver.version equals plugin.json version" ($Run.tool.driver.version -eq $PluginVersion) "driver=$($Run.tool.driver.version) plugin=$PluginVersion"
} catch {
    Report-Assert "Positive fixture -Sarif parses" $false $_.Exception.Message
}
$SarifNeg = ((& $AuditPs1 -Target (Join-Path $ProjectRoot "test\fixtures\negative") -Sarif 2>&1) -join "`n" | ConvertFrom-Json)
Report-Assert "Negative fixture -Sarif is a valid document with empty results" (@($SarifNeg.runs[0].results).Count -eq 0)
$null = & $AuditPs1 -Target $SingleDir -Json -Sarif 2>&1
$BothModesExit = $LASTEXITCODE
Report-Assert "-Json -Sarif together exit with code 2" ($BothModesExit -eq 2) "Actual exit code: $BothModesExit"

$SarifPrefixed = (& $AuditPs1 -Target $PositiveDir -Sarif -UriPrefix './app//' 2>&1) -join "`n"
$PlainUris = @(($SarifPos | ConvertFrom-Json).runs[0].results | ForEach-Object { $_.locations[0].physicalLocation.artifactLocation.uri })
$PrefixedUris = @(($SarifPrefixed | ConvertFrom-Json).runs[0].results | ForEach-Object { $_.locations[0].physicalLocation.artifactLocation.uri })
$PrefixOk = $PlainUris.Count -gt 0 -and $PlainUris.Count -eq $PrefixedUris.Count
for ($u = 0; $PrefixOk -and $u -lt $PlainUris.Count; $u++) { if ($PrefixedUris[$u] -cne ("app/" + $PlainUris[$u])) { $PrefixOk = $false } }
Report-Assert "-Sarif -UriPrefix ./app// prefixes every artifactLocation.uri with app/" $PrefixOk "First URIs: $($PrefixedUris[0..2] -join ' ')"

# 5. Test Negative & Suppression Fixtures
Write-Host "`n[5/6] Testing Negative & Suppression Fixtures..." -ForegroundColor Cyan
$NegativeDir = Join-Path $ProjectRoot "test\fixtures\negative"
$NegOutput = & $AuditPs1 -Target $NegativeDir -Json 2>&1
$NegExit = $LASTEXITCODE
Report-Assert "Negative fixture returns exit code 0 (clean code)" ($NegExit -eq 0) "Actual exit code: $NegExit"

$NegStr = ($NegOutput -join "`n").Trim()
Report-Assert "Negative fixture returns strict '[]'" ($NegStr -eq "[]") "Output: $NegStr"

$SuppressionDir = Join-Path $ProjectRoot "test\fixtures\suppression"
$SupOutput = & $AuditPs1 -Target $SuppressionDir -Json 2>&1
$SupExit = $LASTEXITCODE
Report-Assert "Suppression fixture returns exit code 0 (suppressed code)" ($SupExit -eq 0) "Actual exit code: $SupExit"

$SupStr = ($SupOutput -join "`n").Trim()
Report-Assert "Suppression fixture returns strict '[]'" ($SupStr -eq "[]") "Output: $SupStr"

# 6. Test Bash <-> PowerShell Cross-Platform JSON Parity
# Regression fixture: every file is one case; "// expect: <ID>" marks each line the scanner must report, and nothing else may be reported
$RegressionDir = Join-Path $ProjectRoot "test\fixtures\regressions"
$RegJson = (& $AuditPs1 -Target $RegressionDir -Json 2>&1) | ConvertFrom-Json
$RegJson = @($RegJson)
foreach ($RegFile in Get-ChildItem (Join-Path $RegressionDir "lib") -Filter "*.dart") {
    $RegLines = @(Get-Content $RegFile.FullName -Encoding UTF8)
    $Want = @(for ($i = 0; $i -lt $RegLines.Count; $i++) { if ($RegLines[$i] -cmatch "// expect: ([A-Z0-9]+)") { "$($i + 1):$($Matches[1])" } }) -join " "
    $Got = @($RegJson | Where-Object { ($_.file -replace "\\", "/") -ceq "lib/$($RegFile.Name)" } | Sort-Object { [int]$_.line } | ForEach-Object { "$($_.line):$($_.trapId)" }) -join " "
    Report-Assert "Regression fixture $($RegFile.Name): exactly the marked lines are reported" ($Want -ceq $Got) "Expected: $Want Got: $Got"
}

$LockedDir = Join-Path $TempRoot "locked"
$SecretDir = Join-Path $LockedDir "secret"
$null = New-Item -ItemType Directory -Path $SecretDir
$OnWindows = $env:OS -eq "Windows_NT"
if ($OnWindows) { $null = & icacls $SecretDir /deny "$($env:USERNAME):(RD)" } else { & chmod 000 $SecretDir }
$IsLocked = $false
try { $null = [System.IO.Directory]::GetFileSystemEntries($SecretDir) } catch { $IsLocked = $true }
if ($IsLocked) {
    $LockedInfo = New-Object System.Diagnostics.ProcessStartInfo
    $LockedInfo.FileName = (Get-Process -Id $PID).Path
    $LockedInfo.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$AuditPs1`" -Target `"$LockedDir`" -Json"
    $LockedInfo.UseShellExecute = $false
    $LockedInfo.RedirectStandardError = $true
    $LockedProc = [System.Diagnostics.Process]::Start($LockedInfo)
    $LockedErr = $LockedProc.StandardError.ReadToEnd()
    $LockedProc.WaitForExit()
    Report-Assert "Unreadable directory: message on stderr and exit code 1" ($LockedProc.ExitCode -eq 1 -and $LockedErr -ne "") "exit=$($LockedProc.ExitCode) stderr=$LockedErr"
} else {
    Write-Host "  [SKIP] Permissions are not enforced here; skipping the unreadable directory case" -ForegroundColor Yellow
}
if ($OnWindows) { $null = & icacls $SecretDir /remove:d $env:USERNAME } else { & chmod 755 $SecretDir }
Remove-Item $TempRoot -Recurse -Force

Write-Host "`n[6/6] Testing Bash <-> PowerShell Cross-Platform Parity..." -ForegroundColor Cyan
$BashExe = if (Get-Command bash -ErrorAction SilentlyContinue) {
    (Get-Command bash).Source
} elseif (Test-Path "C:\Program Files\Git\bin\bash.exe") {
    "C:\Program Files\Git\bin\bash.exe"
} else {
    $null
}

if ($BashExe) {
    $AuditSh = Join-Path $ProjectRoot "scripts\audit-flutter.sh"
    $BashAuditShPath = ($AuditSh -replace '\\', '/')
    $BashPosPath = ($PositiveDir -replace '\\', '/')

    $BashOutput = & $BashExe $BashAuditShPath --target $BashPosPath --json 2>&1

    try {
        $BashJson = $BashOutput | ConvertFrom-Json
        $PsNorm = $PosJson | ForEach-Object {
            [PSCustomObject]@{
                severity = $_.severity
                trapId = $_.trapId
                file = ($_.file -replace '\\', '/')
                line = [int]$_.line
                message = $_.message
            }
        } | Sort-Object trapId, file, line

        $BashNorm = $BashJson | ForEach-Object {
            [PSCustomObject]@{
                severity = $_.severity
                trapId = $_.trapId
                file = ($_.file -replace '\\', '/')
                line = [int]$_.line
                message = $_.message
            }
        } | Sort-Object trapId, file, line

        Report-Assert "Both scanners report identical findings count ($ExpectedCount)" ($PsNorm.Count -eq $BashNorm.Count -and $PsNorm.Count -eq $ExpectedCount) "PS: $($PsNorm.Count), Bash: $($BashNorm.Count)"

        $Diff = Compare-Object $PsNorm $BashNorm -Property severity, trapId, file, line, message
        Report-Assert "Zero discrepancies in severity, trapId, file, line, message" ($null -eq $Diff)

        $BashNeg = & $BashExe $BashAuditShPath --target ($NegativeDir -replace '\\', '/') --json 2>&1
        Report-Assert "Negative fixture parity: both return strict '[]'" (($NegStr -eq "[]") -and (($BashNeg -join "`n").Trim() -eq "[]"))

        $BashSup = & $BashExe $BashAuditShPath --target ($SuppressionDir -replace '\\', '/') --json 2>&1
        Report-Assert "Suppression fixture parity: both return strict '[]'" (($SupStr -eq "[]") -and (($BashSup -join "`n").Trim() -eq "[]"))

        $BashSingle = & $BashExe $BashAuditShPath --target ((Join-Path $ProjectRoot "test\fixtures\single") -replace '\\', '/') --json 2>&1
        $BashSingleJson = $BashSingle | ConvertFrom-Json
        Report-Assert "Single finding fixture parity: exactly 1 matching record" ($SingleJson.Count -eq 1 -and $BashSingleJson.Count -eq 1 -and $SingleJson[0].trapId -eq $BashSingleJson[0].trapId)

        $BashSarif = ((& $BashExe $BashAuditShPath --target $BashPosPath --sarif 2>&1) -join "`n" | ConvertFrom-Json)
        $PsSarifDoc = $SarifPos | ConvertFrom-Json
        $SarifNormalize = {
            param($Doc)
            @($Doc.runs[0].results | ForEach-Object {
                [PSCustomObject]@{
                    ruleId = $_.ruleId; level = $_.level; message = $_.message.text
                    uri = ($_.locations[0].physicalLocation.artifactLocation.uri -replace '\\', '/')
                    line = [int]$_.locations[0].physicalLocation.region.startLine
                }
            })
        }
        $PsSarifNorm = & $SarifNormalize $PsSarifDoc
        $BashSarifNorm = & $SarifNormalize $BashSarif
        $SarifDiff = Compare-Object $PsSarifNorm $BashSarifNorm -Property ruleId, level, message, uri, line
        $RulesSame = (($PsSarifDoc.runs[0].tool.driver.rules | ForEach-Object { $_.id }) -join ",") -eq (($BashSarif.runs[0].tool.driver.rules | ForEach-Object { $_.id }) -join ",")
        Report-Assert "Positive fixture SARIF parity: identical results and rules" ($null -eq $SarifDiff -and $RulesSame -and $PsSarifNorm.Count -eq $BashSarifNorm.Count)

        $BashPrefixed = ((& $BashExe $BashAuditShPath --target $BashPosPath --sarif --uri-prefix './app//' 2>&1) -join "`n" | ConvertFrom-Json)
        $PrefixDiff = Compare-Object (& $SarifNormalize ($SarifPrefixed | ConvertFrom-Json)) (& $SarifNormalize $BashPrefixed) -Property ruleId, level, message, uri, line
        $BashDis = (& $BashExe $BashAuditShPath --target $BashPosPath --json --disable GDPR-01,GDPR-02,GDPR-03,GDPR-04 2>&1) | ConvertFrom-Json
        $DisDiff = Compare-Object (& $RecordKeys $DisJson) (& $RecordKeys $BashDis) -CaseSensitive
        Report-Assert "--disable and --uri-prefix parity: identical JSON and SARIF" ($null -eq $PrefixDiff -and $null -eq $DisDiff)

        $BashRi = (& $BashExe $BashAuditShPath --target $BashPosPath --json --respect-ignore 2>&1) | ConvertFrom-Json
        $BashRi = @($BashRi)
        $BashEx = (& $BashExe $BashAuditShPath --target $BashPosPath --json --exclude '*sam?le.dart' 2>&1) | ConvertFrom-Json
        $BashEx = @($BashEx)
        $RiParity = Compare-Object (& $RecordKeys $RiJson) (& $RecordKeys $BashRi) -CaseSensitive
        $ExParity = Compare-Object (& $RecordKeys $ExJson) (& $RecordKeys $BashEx) -CaseSensitive
        Report-Assert "--respect-ignore and --exclude parity: identical JSON" ($RiJson.Count -gt 0 -and $ExJson.Count -gt 0 -and $null -eq $RiParity -and $null -eq $ExParity) "respect-ignore: $($RiParity | Out-String) exclude: $($ExParity | Out-String)"

        $BashReg = (& $BashExe $BashAuditShPath --target ($RegressionDir -replace '\\', '/') --json 2>&1) | ConvertFrom-Json
        $RegParity = Compare-Object (& $RecordKeys $RegJson) (& $RecordKeys @($BashReg)) -CaseSensitive
        Report-Assert "Regression fixture parity: identical JSON" ($RegJson.Count -gt 0 -and $null -eq $RegParity) ($RegParity | Out-String)
    } catch {
        Report-Assert "Bash JSON output parsing" $false $_.Exception.Message
    }
} else {
    Write-Host "  [SKIP] Bash executable not found; skipping cross-platform parity assertion" -ForegroundColor Yellow
}

# Summary
Write-Host "`n=================================================="
Write-Host " Test Summary: $Passed Passed, $Failed Failed" -ForegroundColor $(if ($Failed -eq 0) { "Green" } else { "Red" })
Write-Host "=================================================="

if ($Failed -gt 0) {
    exit 1
}
exit 0
