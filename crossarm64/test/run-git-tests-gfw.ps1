# Run git's test suite against an installed Git for Windows tree the way Git
# for Windows' own CI runs it (see git-tests-gfw.sh for what matches and what
# differs).  Use it on the official ARM64 release and on our native tree, on
# the same machine, and compare the two summaries.
#
#   powershell -ExecutionPolicy Bypass -File crossarm64\test\run-git-tests-gfw.ps1 `
#       -Tree C:\gfw-native\native -GitBuild C:\gitbuild -Out C:\results\gt-gfw-native
#
# -GitBuild is a built Git for Windows source tree of the SAME version as the
# tree (t/, t/helper/test-tool.exe, t/unit-tests/bin); its GIT-BUILD-OPTIONS
# must hold /c/... paths.
param([Parameter(Mandatory)][string]$Tree, [Parameter(Mandatory)][string]$GitBuild,
      [Parameter(Mandatory)][string]$Out, [int]$Jobs = 10, [int]$Timeout = 1800,
      [string]$Tests = '',   # -Tests "t0000-basic.sh,t0001-init.sh"
      # prove needs TAP::Harness, which the release's trimmed perl lacks (GfW
      # CI gets it from the full SDK).  Pure perl: taken from a full perl 5.42.
      [string]$PerlHarness = 'C:\msys64\usr\aarch64-pc-cygwin\usr\share\perl5\core_perl')

function ConvertTo-MsysPath([string]$p) {
  $p = $p -replace '\\', '/'
  if ($p -match '^([A-Za-z]):/(.*)$') { return '/' + $matches[1].ToLower() + '/' + $matches[2] }
  $p
}
$Tree = (Resolve-Path $Tree).Path; $GitBuild = (Resolve-Path $GitBuild).Path
if (Test-Path $Out) { Remove-Item -Recurse -Force $Out }
New-Item -ItemType Directory -Force $Out | Out-Null
$Out = (Resolve-Path $Out).Path
$mingw = if (Test-Path "$Tree\clangarm64\bin\git.exe") { 'clangarm64' } else { 'mingw64' }

# The environment the release's git.exe gives its shell: the tree's own
# directories and Windows, nothing inherited from the launching shell.
$env:PATH = "$Tree\usr\bin;$Tree\$mingw\bin;$Tree\usr\bin\core_perl;$env:SystemRoot\system32;$env:SystemRoot"
foreach ($v in 'SHELL', 'MSYS2_ARG_CONV_EXCL', 'MSYS2_ENV_CONV_EXCL', 'GIT_DIR', 'GIT_WORK_TREE', 'GIT_EXEC_PATH',
               'GIT_TEMPLATE_DIR', 'GIT_CONFIG', 'GIT_CONFIG_PARAMETERS', 'HOME', 'TERM', 'LANG', 'LC_ALL',
               'PERL5LIB', 'PERLLIB', 'TMPDIR', 'MSYS', 'CHERE_INVOKING', 'BASH_ENV', 'ENV') {
  Remove-Item "Env:$v" -ErrorAction SilentlyContinue }
$env:MSYSTEM = if ($mingw -eq 'clangarm64') { 'CLANGARM64' } else { 'MINGW64' }   # what cmd\git.exe sets
$env:GIT_TEST_INSTALLED = ConvertTo-MsysPath "$Tree\$mingw\bin"

# Only the harness modules, in a private dir, so nothing else the tree lacks leaks in.
$h = Join-Path $Out 'harness-perl'
New-Item -ItemType Directory -Force "$h\App", "$h\Test" | Out-Null
Copy-Item -Recurse "$PerlHarness\TAP" $h
Copy-Item -Recurse "$PerlHarness\App\Prove*" "$h\App"
Copy-Item "$PerlHarness\Test\Harness.pm" "$h\Test"
$env:PERL5LIB = ConvertTo-MsysPath $h

$tl = ($Tests -split ',\s*' | Where-Object { $_ }) -join ' '
& "$Tree\usr\bin\sh.exe" (ConvertTo-MsysPath "$PSScriptRoot\git-tests-gfw.sh") `
    (ConvertTo-MsysPath $GitBuild) (ConvertTo-MsysPath $Out) $Jobs $Timeout $tl.Split(' ', [StringSplitOptions]::RemoveEmptyEntries)
exit $LASTEXITCODE
