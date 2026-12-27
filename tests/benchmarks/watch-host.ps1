# Records the state of the host PC while the benchmark runs, to help explain disturbed runs.
# Usage: powershell -File tests/benchmarks/watch-host.ps1 -Seconds 340 -OutFile host.csv
param(
    [int]$Seconds = 340,
    [int]$IntervalSeconds = 5,
    [Parameter(Mandatory = $true)][string]$OutFile
)

Add-Type -Namespace BenchHost -Name Window -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll")]
public static extern System.IntPtr GetForegroundWindow();
[System.Runtime.InteropServices.DllImport("user32.dll")]
public static extern uint GetWindowThreadProcessId(System.IntPtr window, out uint processId);
'@

# CPU seconds per process id. Protected processes that cannot be read are not counted.
function Get-CpuSnapshot {
    $snapshot = @{}
    foreach ($process in Get-Process) {
        if ($null -ne $process.CPU) {
            $snapshot[$process.Id] = @{ Cpu = $process.CPU; IsStudio = $process.ProcessName -eq 'RobloxStudioBeta' }
        }
    }
    return $snapshot
}

"timeUtc,cpuPerformancePercent,cpuUtilityPercent,studioForeground,robloxPlayerRunning,studioCpuPercent,otherCpuPercent" |
    Set-Content -Encoding utf8 $OutFile
$previous = Get-CpuSnapshot
$previousTime = Get-Date
$deadline = (Get-Date).AddSeconds($Seconds)

while ((Get-Date) -lt $deadline) {
    $cpu = Get-CimInstance Win32_PerfFormattedData_Counters_ProcessorInformation -Filter "Name='_Total'"
    $processId = [uint32]0
    [void][BenchHost.Window]::GetWindowThreadProcessId([BenchHost.Window]::GetForegroundWindow(), [ref]$processId)
    $foreground = (Get-Process -Id $processId -ErrorAction SilentlyContinue).ProcessName
    $playerRunning = [bool](Get-Process -Name RobloxPlayerBeta -ErrorAction SilentlyContinue)

    # Share of all logical processors since the previous sample
    $current = Get-CpuSnapshot
    $now = Get-Date
    $capacity = ($now - $previousTime).TotalSeconds * [Environment]::ProcessorCount
    $studio = 0.0
    $other = 0.0
    foreach ($id in $current.Keys) {
        if ($previous.ContainsKey($id)) {
            $used = $current[$id].Cpu - $previous[$id].Cpu
            if ($current[$id].IsStudio) { $studio += $used } else { $other += $used }
        }
    }
    $previous = $current
    $previousTime = $now
    $studioPercent = [math]::Round(100 * $studio / $capacity)
    $otherPercent = [math]::Round(100 * $other / $capacity)
    $time = $now.ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")

    "$time,$($cpu.PercentProcessorPerformance),$($cpu.PercentProcessorUtility),$($foreground -eq 'RobloxStudioBeta'),$playerRunning,$studioPercent,$otherPercent" |
        Add-Content -Encoding utf8 $OutFile

    Start-Sleep -Seconds $IntervalSeconds
}
