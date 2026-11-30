param(
    [Parameter(Mandatory)]
    [DateTimeOffset] $DeadlineUtc,
    [Parameter(Mandatory)]
    [string] $ReportPath
)

$bridge = 'C:/Users/Admin/AppData/Local/Android/Sdk/platform-tools/adb.exe'
$device = 'emulator-5554'
$packageName = 'com.example.final_year_project'

function Report([string] $message) {
    $line = "$( [DateTimeOffset]::UtcNow.ToString('O') ) $message"
    Add-Content -LiteralPath $ReportPath -Value $line
    Write-Output $line
}

function Check-Emulator {
    $state = (& $bridge -s $device get-state 2>$null) -join ' '
    if ($state.Trim() -ne 'device') {
        Report "DEVICE_UNAVAILABLE state=$state"
        return
    }
    $trackerPid = (& $bridge -s $device shell pidof $packageName) -join ' '
    $activities = (& $bridge -s $device shell dumpsys activity activities |
        Select-String -Pattern 'mResumedActivity|topResumedActivity') -join ' '
    $foreground = $activities.Contains($packageName)
    $crashRecords = (& $bridge -s $device logcat -d -b crash -t 120 2>$null |
        Select-String -SimpleMatch $packageName).Count
    $memory = (& $bridge -s $device shell dumpsys meminfo $packageName |
        Select-String -Pattern 'TOTAL PSS:\s*(\d+)' |
        Select-Object -First 1).Matches
    $pss = if ($memory.Count -gt 0) { $memory[0].Groups[1].Value } else { 'unknown' }
    Report "DEVICE_PASS pid=$trackerPid foreground=$foreground pssKB=$pss appCrashRecords=$crashRecords"

    if ($foreground) {
        & $bridge -s $device shell uiautomator dump /data/local/tmp/five-hour-audit-ui.xml 2>$null |
            Out-Null
        if ($LASTEXITCODE -eq 0) {
            $xml = (& $bridge -s $device shell cat /data/local/tmp/five-hour-audit-ui.xml 2>$null) -join ''
            $knownContent = $xml -match 'Dashboard|Budget|Profile|Welcome|Get started|Risk Alerts|Expense'
            $flutterError = $xml -match 'Failed assertion|Flutter errors|Unable to initialize'
            Report "UI_SAMPLE recognizable=$knownContent flutterError=$flutterError"
        } else {
            Report 'UI_SAMPLE unavailable while the current screen was changing'
        }
    }
}

Report "SOAK_START deadline=$($DeadlineUtc.ToString('O')) intervalMinutes=10"
$nextCheck = [DateTimeOffset]::UtcNow
while ([DateTimeOffset]::UtcNow -lt $DeadlineUtc) {
    if ([DateTimeOffset]::UtcNow -ge $nextCheck) {
        Check-Emulator
        $nextCheck = [DateTimeOffset]::UtcNow.AddMinutes(10)
    }
    $len = ($DeadlineUtc - [DateTimeOffset]::UtcNow).TotalSeconds
    if ($len -gt 0) { Start-Sleep -Seconds ([Math]::Min(55, [Math]::Ceiling($len))) }
}
Report 'SOAK_DEADLINE_REACHED'
