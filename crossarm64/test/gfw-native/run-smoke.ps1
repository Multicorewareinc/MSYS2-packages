# Run smoke.sh in a Git for Windows tree's own login shell (the environment
# git-bash.exe gives it), with nothing from the caller's MSYS2 on PATH, and
# write <Out>.txt (raw) and <Out>.summary (one PASS/FAIL line per check).
#
#   powershell -File crossarm64\test\gfw-native\run-smoke.ps1 -Tree C:\gfw-native\native -Out C:\ci-state\run\smoke-native
param([Parameter(Mandatory)][string]$Tree, [Parameter(Mandatory)][string]$Out)

$bash = Join-Path $Tree 'usr\bin\bash.exe'
if (-not (Test-Path $bash)) { throw "no bash in $Tree\usr\bin" }
$mingw = if (Test-Path "$Tree\clangarm64\bin\git.exe") { 'CLANGARM64' } else { 'MINGW64' }
$env:PATH = "$Tree\usr\bin;$env:SystemRoot\system32;$env:SystemRoot"
foreach ($v in 'SHELL', 'HOME', 'MSYS', 'CHERE_INVOKING', 'MSYS2_PATH_TYPE', 'MSYS2_ARG_CONV_EXCL',
               'MSYS2_ENV_CONV_EXCL', 'TMPDIR', 'BASH_ENV', 'ENV', 'PERL5LIB', 'GNUPGHOME') {
  Remove-Item "Env:$v" -ErrorAction SilentlyContinue
}
$env:MSYSTEM = $mingw
$here = (& $bash -c "cygpath -u '$PSScriptRoot'")
$o = (& $bash -c "cygpath -u '$Out'")
& $bash --login -c "cd /tmp && bash '$here/smoke.sh' > '$o.txt' 2>&1; bash '$here/to-summary.sh' smoke < '$o.txt' > '$o.summary'"
Get-Content "$Out.txt" | Select-String -Pattern '^(PASS|FAIL)' | ForEach-Object { $_.Line }
& (Join-Path $PSScriptRoot '..\..\ci\stop-root-processes.ps1') -Root $Tree
exit 0
