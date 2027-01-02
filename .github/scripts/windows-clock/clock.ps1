# The computer's clock and time zone for the tests of the new day (MidnightTests in windows.yml, and the last part
# of each test in windows-widgets.yml), and how they get right again. It changes the whole computer, so it does
# nothing but on a machine that GitHub lends for one job.
#
#   clock.ps1 set TIME ZONE   e.g. 2026-12-17T23:59:30Z UTC; the first time it also stops what corrects the clock
#   clock.ps1 zone ZONE       the time zone alone, as for a traveller (the names of `tzutil /l`)
#   clock.ps1 restore         everything as it was; nothing to do when nothing was set
param([string]$Do, [string]$First, [string]$Second)
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') {
  [Console]::Error.WriteLine("clock.ps1 sets the computer's clock: it runs only on GitHub's own runners")
  exit 2
}
$state = Join-Path $env:RUNNER_TEMP 'gahshomar-clock.json'

function Set-Zone([string]$name) {
  tzutil /s $name
  if ($LASTEXITCODE) { throw "tzutil /s ""$name"" ended with $LASTEXITCODE" }
  [TimeZoneInfo]::ClearCachedData()
}
function Set-Clock([DateTime]$utc) { Set-Date $utc.ToLocalTime() | Out-Null }

switch ($Do) {
  'set' {
    $utc = [DateTimeOffset]::Parse($First, [Globalization.CultureInfo]::InvariantCulture).UtcDateTime
    if (!(Test-Path $state)) {
      # The host's time service puts a clock right that is more than 5 seconds behind, and Windows Time follows it
      # (learn.microsoft.com/azure/virtual-machines/windows/time-sync).
      $services = @(Get-Service 'vmictimesync', 'w32time' -ErrorAction SilentlyContinue | ForEach-Object {
        @{ name = $_.Name; start = "$($_.StartType)"; running = "$($_.Status)" -eq 'Running' } })
      @{ utc = [DateTime]::UtcNow.Ticks; ticks = [Environment]::TickCount64; zone = "$(tzutil /g)".Trim(); services = $services } |
        ConvertTo-Json -Depth 4 | Set-Content $state
      foreach ($s in $services) {
        try { Set-Service $s.name -StartupType Disabled; Stop-Service $s.name -Force }
        catch { "::warning title=NEW DAY: $($s.name)::It could not be stopped and may correct the clock during the test: $_" }
      }
    }
    Set-Zone $Second
    Set-Clock $utc
  }
  'zone' { Set-Zone $First }
  'restore' {
    if (!(Test-Path $state)) { "Nothing to do: the clock was not changed: $(Get-Date)"; exit 0 }
    $was = Get-Content $state -Raw | ConvertFrom-Json
    # Each for itself: one that fails must not keep the next from running.
    $script:failed = $false
    function Try-To([scriptblock]$what) { try { & $what } catch { "$_"; $script:failed = $true } }
    Try-To { Set-Zone $was.zone }
    # From the saved time and the time since start-up, which a changed clock does not move.
    function Get-Right { [DateTime]::new([long]$was.utc, 'Utc').AddMilliseconds([Environment]::TickCount64 - [long]$was.ticks) }
    Try-To { Set-Clock (Get-Right) }
    Try-To { if ([Math]::Abs(([DateTime]::UtcNow - (Get-Right)).TotalSeconds) -gt 5) { throw 'the clock did not take the right time' } }
    foreach ($s in $was.services) {
      Try-To { Set-Service $s.name -StartupType $s.start; if ($s.running) { Start-Service $s.name } }
    }
    "The clock again: $(Get-Date)"
    if ($script:failed) { "::error title=NEW DAY: the clock is not right::See this step's log"; exit 1 }
    Remove-Item $state
  }
  default {
    [Console]::Error.WriteLine('usage: clock.ps1 set TIME ZONE | zone ZONE | restore')
    exit 2
  }
}
