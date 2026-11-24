# Windows broken-pipe probe

This probe writes enough lines to fill a redirected stdout pipe. A PowerShell
parent process starts it with stdout redirected and immediately closes the read
end.

Verified environment: Cangjie 1.0.5, Windows x64.

Observed result across five runs: the process exited with code 0 and wrote no
diagnostic to stderr. Therefore this environment did not expose the closed pipe
as an error through `println`. This is an observation about this exact runtime
and output API, not a claim about POSIX, later SDK versions, or other writers.

Build with:

```powershell
cjpm build -o broken-pipe-probe
```
