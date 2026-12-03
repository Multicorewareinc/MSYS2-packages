# Git test suite, Git for Windows CI style

`run-git-tests-gfw.ps1` (which runs `git-tests-gfw.sh`) runs git's test suite
against an installed Git for Windows tree, with the settings of Git for
Windows' own CI. Jobs 10-13 of `.github/workflows/arm64-selfhosted.yml`
run it on the self-hosted ARM64 runner for two trees: the official ARM64
release, and the same release with our native MSYS side.

Git for Windows' CI builds ARM64 but runs the test suite only on x64. This
is the ARM64 equivalent of that test run.

## What matches GfW CI

Reference: `git-for-windows/git` `.github/workflows/main.yml` job "win test",
`ci/run-test-slice.sh`, `ci/lib.sh`, and the `prove` target in `t/Makefile`.

| Setting | GfW CI | here |
|---|---|---|
| Driver | `prove --exec ./run-test.sh $GIT_PROVE_OPTS <tests> <unit tests>` | same |
| `GIT_TEST_OPTS` | `--verbose-log -x --no-chain-lint --no-bin-wrappers` | same, plus `--root=<out>/trash` |
| `GIT_PROVE_OPTS` | `--timer --jobs $NUMBER_OF_PROCESSORS` | `--timer --jobs 10` (`-Jobs`) |
| Environment | `DEVELOPER=1`, `GIT_TEST_CLONE_2GB=true`, `SKIP_DASHED_BUILT_INS=YesPlease`, `GIT_TEST_EXT_CHAIN_LINT=0` | same |
| Unit tests | `t/unit-tests/bin/*` through prove | same |
| On failure | print the failed tests' logs; upload their trash directories | same (`failed/` in the output folder) |

## What differs, and why

| | GfW CI | here | why |
|---|---|---|---|
| git under test | freshly built, from the build tree | the tree's released `git.exe` (`GIT_TEST_INSTALLED`) | we test the shipped product; git.exe is the same in both trees |
| Shell and tools | the full x64 Git for Windows SDK | the tree's own `usr/bin` only | the MSYS side is what we are testing |
| `prove` | the SDK's perl | the tree's perl, plus `TAP::Harness` from a full perl 5.42 (`-PerlHarness`) | the release ships a trimmed perl without it |
| Parallelism | 10 VMs, one slice each | one machine, one prove run with `--jobs 10` | one self-hosted runner |
| Hangs | the job's 6-hour limit | each script is killed after 30 min (`-Timeout`) and reported as TIMEOUT | t1517 hangs at `git citool` on both trees |
| `MSYSTEM` | `MINGW64` | `CLANGARM64`, as the release's `cmd\git.exe` sets it | both give `uname -s` = `MINGW64_NT-*` |
| Lints | `test-lint` and `check-chainlint` via make | not run | they only check `t/*.sh`; the release has no `make` |
| `GIT_TEST_LONG` | on for PRs and pushes to main/maint/next | off | kept off for run time; this is the one GfW setting not reproduced yet |

## Pass criteria in the workflow

1. Each tree's failures are checked against `crossarm64/ci/expected/git-gfw.txt`.
   This lists the scripts that also fail on the unmodified official release.
2. `crossarm64/ci/compare-trees.sh` lists every script whose result differs
   between the trees. The job fails only if a script FAILs or TIMEOUTs on ours
   and PASSes or SKIPs on the official tree, after those scripts are rerun
   alone (3 jobs) on both trees. Some scripts fail only under full load
   (t0051, t0610 and t7610 on 30 Nov 2026, on either tree).

## Run it by hand

```powershell
# trees in C:\gfw-native (crossarm64/test/gfw-native/setup.sh), test helpers from
# a Git for Windows build of the same version (crossarm64/test/build-git-testtree.sh)
foreach ($t in 'official','native') {
  .\crossarm64\test\run-git-tests-gfw.ps1 -Tree C:\gfw-native\$t -GitBuild C:\gitbuild -Out C:\results\gt-$t
}
bash crossarm64/ci/compare-trees.sh /c/results/gt-native/summary.txt /c/results/gt-official/summary.txt
```

Each output folder holds `summary.txt` (one line per script), `prove.txt`,
`test-results/` (each script's verbose log and exit code), and `failed/`.
