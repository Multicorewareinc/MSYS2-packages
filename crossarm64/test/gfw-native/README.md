# Native Git for Windows install test (aarch64)

These scripts check that a Git for Windows ARM64 release works when its
MSYS side (usr/) is replaced with our aarch64-pc-cygwin builds. They are
the scripts behind the 2.55.0.windows.5 results from 21 November 2026.

## Install test

The working folder is fixed at `C:\gfw-native`. Unpack
`Git-<ver>-arm64.tar.bz2` twice: once into `official/` (left as it is) and
once into `native/` (gets our files). Then run these in order from the
MSYS2 shell:

| Script | What it does |
|---|---|
| `pescan.sh <dir>` | Lists every PE file with its machine type (arm64/x64/x86/arm64ec). Run it on `official/` to get `scan-official.txt`. |
| `swap.sh` | Replaces each x64 file under `native/usr` with the ARM64 file at the same path in the sysroot. |
| `swap2.sh` | Copies in the runtime utilities from the sysroot's `bin/` (checking the machine type, because that folder also holds the x86 cross binutils), `getprocaddrarm64.exe`, and the new runtime DLLs. Removes `lesskey.exe` (dropped in less 710). |
| `overlay.sh` | For each package in `etc/package-versions.txt`, copies our whole aarch64 package over the files the official tree has, so each Perl `.pm` file matches its XS `.dll`. |
| `deps.sh` | Rescans and lists `msys-*`/`cyg*` imports that don't resolve inside `usr/bin`. |
| `smoke.sh` | 29 end-to-end checks. Run it from the tree's own `git-bash.exe` login shell. |

`setup.sh` runs all of the above except `smoke.sh` (set `TARBALL` and
`PKGDEST`), including the hand swaps below. For the Git test suite with Git
for Windows' CI settings, see `../README-git-tests-gfw.md`.

After that, run the Git test suite with `../run-git-tests-mingit.ps1`, using
`GIT_TEST_INSTALLED` pointed at each tree and a git build of the same version.
Run it on `official/` too, so that only differences between the two trees count.

The DLLs that `swap2.sh` doesn't cover were swapped by hand for 2.55:

- added `msys-pcre2-posix-3.dll`;
- removed `msys-cbor-0.11.dll` and `msys-gcc_s-seh-1.dll`, because our builds
  import `msys-cbor-0.14.dll` and `cyggcc_s-seh-1.dll` (issue 54).

## Component tests (run natively on ARM64)

| Script | Covers |
|---|---|
| `test-t4.sh` | Tier 1: zstd, lz4, gzip, tar (against x86_64-made archives) |
| `test-t5.sh` | Tier 1: pcre2, less, file/libmagic (output identical to x86_64), nano |
| `test-dash-rebase.sh`, `test-util-linux.sh` | Tier 2: dash, rebase, getopt, libuuid, libsmartcols |
| `test-libs.sh`, `test-gnutls.sh`, `test-gnupg.sh` | Tier 3: libgpg-error, nettle, libtasn1, libidn2, libgcrypt, p11-kit; gnutls loopback TLS; GnuPG keys, sign/verify, encrypt, gpgtar, pinentry |
| `test-perl.sh`, `test-perl-modules.sh`, `test-send-email.sh` | Tier 4: perl, the XS and pure-Perl modules, git send-email over TLS |
| `test-svn.sh` | Tier 5: svn/svnadmin/svnserve, SVN:: Perl bindings, git svn clone/dcommit/rebase |
| `run-perl-core-tests.sh` | The perl core test suite from the build tree (not in CI) |

`fixtures.sh` makes their inputs (reference files from the x86_64 tools, and
a native git with git-svn for the send-email and svn tests);
`run-tier-tests.sh` runs them all in the ARM64 root and writes one
PASS/FAIL line per check (`to-summary.sh`).

## CI

Jobs 9-13 of `.github/workflows/arm64-selfhosted.yml` run all of this after
the MinGit stage, on the self-hosted ARM64 runner:

| Job | What |
|---|---|
| 9 Tiers 1-5 | `crossarm64/ci/build-userland.sh tiers`: the remaining Tier 1 packages, Tier 2 extras, GnuPG chain, perl + XS modules, the arch=any Perl modules, apr/serf/cyrus-sasl/subversion, libpsl |
| 10 GfW trees | `setup.sh` on the release (input `gfw_tarball`), then `smoke.sh` on both trees (`run-smoke.ps1`); fails where ours does worse than the official tree |
| 11 Tier tests | `fixtures.sh` + `run-tier-tests.sh`; fails on a check not in `crossarm64/ci/expected/tiers.txt` |
| 12 git tests | `../run-git-tests-gfw.ps1` on the official and our tree, known failures in `ci/expected/git-gfw.txt` |
| 13 compare | `ci/compare-trees.sh`; scripts that are worse on ours are rerun alone on both trees |

The release must match the Git build in `C:\ci-state\gitbuild` (2.55.0.windows.5).

Paths such as `/c/msys64/home/<user>/gfw-tests` (override: `GFW_TESTS`, `REPO`, `PKGDEST`) and `C:\gfw-native` are the ones used
on the build machine. Change them to match yours.
