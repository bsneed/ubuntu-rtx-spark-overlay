# Review: rc5 wake timer and hid-asus retirement

Date: 2026-12-20. Snapshot of one commit:
base fb685372473859925faffd948801c6ed0afe7f4f, head 22cb91eaca2bd18c296b2e008d4aecb3a7f729c9
(range fb68537..22cb91e). No uncommitted inputs.

## Verdict

Ready for the overnight sleep test on one kernel. Fix R1 before relying on the piece across both
rc5 kernels. Vendored sources match upstream e423b2db byte for byte. Gating, retirement,
uninstall and the tests hold up: 85 tests pass, both modules build with -Werror against
7.0.0-2027-nvidia-bos and 7.0.0-2027.28-n1x1, and all 8 targeted mutants were caught.

## Findings

- R1 (Major) lib/dkms.sh:49 (via pieces/n1x-wake-timer.sh:98, pieces/asus-atkd.sh:76):
  `dkms_build` runs `dkms remove PKG/VER --all` first, so running install.sh under the second rc5
  kernel deletes the module built for the first. Booting back loses the wake timer silently.
  Pre-existing lib behaviour that W1 now depends on. Fix: rebuild for the new kernel without
  removing the same version when the sources are identical; add a two-kernel test; say in the
  README to run it once per kernel.
- R2 (Minor) lib/dkms.sh:16: `dkms_versions` ignores the `PKG/VER: added` and `: broken` lines that
  dkms 3.2 prints. An added-only rtx-spark-hid-asus is not retired (AUTOINSTALL brings it back at
  the next kernel install), and an added-only n1x-83n7 is not detected as a rival. Fix: match
  `[^,:]*` followed by `[,:]`.
- R3 (Nit) tests/wake_timer_source_checks.sh:3: the comment names the wrong test file that sources
  it (it is t-n1x-wake-timer-remove.sh).

## Checks run

- `OVERLAY_TEST_KDIRS=<bos headers>:<n1x1 headers> bash tests/run.sh`: exit 0, 85 tests.
- Vendored .c, .sleep and Makefile compared with upstream e423b2db: identical; .c sha256 matches.
- Probes on a scratch copy reproduced R1 and R2. Mutants covered: retirement left out of uninstall,
  substring DMI match, hook mode, initramfs update, hook left behind on uninstall, period check,
  options period, rival check. All were caught.

Not verified here: wake and re-suspend at runtime on 7.0 (that is the owner's overnight test).
