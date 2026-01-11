# TABARC-Code
# One-command system dump to a zip.
# Notes:
# - Avoids external dependencies.
# - Tries best-effort: if something errors, it logs it and keeps going.

[CmdletBinding()]
param(
  [string]$OutRoot = "$PSScriptRoot\out",
  [int]$EventLogTail = 300,
  [switch]$IncludeLargeFolderScan
)

Set-StrictMode -Version Latest
$ErrorActionPreference="Stop"

function Safe([string]$name, [scriptblock]$sb){
  try {
    & $sb
  } catch {
    $msg = "FAIL {0}: {1}" -f $name, $_.Exception.Message
    $msg | Add-Content -LiteralPath $global:runLog -Encoding UTF8
  }
}

if (-not (Test-Path -LiteralPath $OutRoot)) { New-Item -ItemType Directory -Path $OutRoot -Force | Out-Null }
$ts = Get-Date -Format "yyyyMMdd_HHmmss"
$dumpDir = Join-Path $OutRoot "dump_$ts"
New-Item -ItemType Directory -Path $dumpDir -Force | Out-Null

$global:runLog = Join-Path $dumpDir "RUN.log"
"Dump started: $((Get-Date).ToString('o'))" | Set-Content -LiteralPath $runLog -Encoding UTF8

# Network
Safe "ipconfig" { ipconfig /all | Set-Content -LiteralPath (Join-Path $dumpDir "network_ipconfig.txt") -Encoding UTF8 }
Safe "routes" { route print | Set-Content -LiteralPath (Join-Path $dumpDir "network_routes.txt") -Encoding UTF8 }
Safe "dns" { Get-DnsClientServerAddress -AddressFamily IPv4 | Out-String | Set-Content -LiteralPath (Join-Path $dumpDir "network_dns.txt") -Encoding UTF8 }
Safe "tcp" { Get-NetTCPConnection -ErrorAction SilentlyContinue | Select-Object -First 5000 | Out-String | Set-Content -LiteralPath (Join-Path $dumpDir "network_tcp.txt") -Encoding UTF8 }
Safe "netstat" { netstat -ano | Set-Content -LiteralPath (Join-Path $dumpDir "network_netstat.txt") -Encoding UTF8 }

# Disk
Safe "disk" {
  Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" |
    Select-Object DeviceID, @{n="FreeGB";e={[math]::Round($_.FreeSpace/1GB,2)}}, @{n="SizeGB";e={[math]::Round($_.Size/1GB,2)}} |
    Out-String | Set-Content -LiteralPath (Join-Path $dumpDir "disk_space.txt") -Encoding UTF8
}

if ($IncludeLargeFolderScan) {
  Safe "large folders" {
    $top = Get-ChildItem -LiteralPath $env:SystemDrive\ -Directory -ErrorAction SilentlyContinue | ForEach-Object {
      $size = (Get-ChildItem -LiteralPath $_.FullName -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
      [pscustomobject]@{ path=$_.FullName; sizeGB=[math]::Round(($size/1GB),2) }
    } | Sort-Object sizeGB -Descending | Select-Object -First 25
    $top | Format-Table -AutoSize | Out-String | Set-Content -LiteralPath (Join-Path $dumpDir "disk_top_folders.txt") -Encoding UTF8
  }
}

# Processes
Safe "process top" {
  Get-Process |
    Sort-Object CPU -Descending |
    Select-Object -First 50 ProcessName, Id, CPU, WorkingSet, Responding |
    Format-Table -AutoSize | Out-String | Set-Content -LiteralPath (Join-Path $dumpDir "proc_top_cpu.txt") -Encoding UTF8
}
Safe "process mem" {
  Get-Process |
    Sort-Object WorkingSet -Descending |
    Select-Object -First 50 ProcessName, Id, WorkingSet, Responding |
    Format-Table -AutoSize | Out-String | Set-Content -LiteralPath (Join-Path $dumpDir "proc_top_mem.txt") -Encoding UTF8
}

# Startup sanity
Safe "run keys" {
  $keys=@(
    "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run",
    "HKLM:\Software\Microsoft\Windows\CurrentVersion\Run",
    "HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run"
  )
  $rows=@()
  foreach($k in $keys){
    if(Test-Path $k){
      $p=Get-ItemProperty $k
      foreach($prop in $p.PSObject.Properties){
        if($prop.Name -in "PSPath","PSParentPath","PSChildName","PSDrive","PSProvider"){continue}
        $rows += [pscustomobject]@{ location=$k; name=$prop.Name; command=$prop.Value }
      }
    }
  }
  $rows | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $dumpDir "startup_runkeys.json") -Encoding UTF8
}
Safe "startup folders" {
  $folders=@([Environment]::GetFolderPath("Startup"),"$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup")
  $rows=@()
  foreach($f in $folders){
    if(Test-Path $f){
      Get-ChildItem $f -File -ErrorAction SilentlyContinue | ForEach-Object { $rows += [pscustomobject]@{ folder=$f; item=$_.FullName } }
    }
  }
  $rows | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $dumpDir "startup_folders.json") -Encoding UTF8
}
Safe "scheduled tasks" {
  Get-ScheduledTask -ErrorAction SilentlyContinue |
    Select-Object TaskName, TaskPath, State |
    ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $dumpDir "tasks.json") -Encoding UTF8
}

# Event logs (tail)
Safe "event system" {
  Get-WinEvent -LogName System -MaxEvents $EventLogTail -ErrorAction SilentlyContinue |
    Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message |
    ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $dumpDir "event_system.json") -Encoding UTF8
}
Safe "event application" {
  Get-WinEvent -LogName Application -MaxEvents $EventLogTail -ErrorAction SilentlyContinue |
    Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message |
    ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $dumpDir "event_application.json") -Encoding UTF8
}

"Dump finished: $((Get-Date).ToString('o'))" | Add-Content -LiteralPath $runLog -Encoding UTF8

# Zip it
$zipPath = Join-Path $OutRoot ("dump_{0}.zip" -f $ts)
if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
Compress-Archive -LiteralPath $dumpDir -DestinationPath $zipPath -Force

Write-Host "Wrote:"
Write-Host "  $dumpDir"
Write-Host "  $zipPath"
