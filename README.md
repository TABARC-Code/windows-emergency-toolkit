# windows-emergency-toolkit

When a Windows machine is half-broken and you need answers now.
One command dump, writes a zip, and gets out of the way.

Author: TABARC-Code  
Plugin URI: https://github.com/TABARC-Code/

## What it collects

- network sanity: ipconfig, routes, DNS, TCP connections
- disk sanity: free space, top largest folders (optional,)
- process sanity: top CPU/memory, hung window-ish hints. not absolute but shows what was at time.
- startup sanity: Run keys, startup folders, scheduled tasks summary
- event logs: small tail of System/Application (last N entries)

## Scripts

- `Invoke-Emergency-Dump.ps1`

## Quick start

```powershell
.\Invoke-Emergency-Dump.ps1
```

Outputs:
- `out\dump_<timestamp>\...`
- `out\dump_<timestamp>.zip`

## Notes

This isn’t pretty. It’s meant to be fast and reliable.
If you want pretty, do it after the fire is out.
