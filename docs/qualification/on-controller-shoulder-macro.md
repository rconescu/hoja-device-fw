# Digital shoulder macro selection in programming mode

The opt-in editor now recognizes Plus + digital ZL or ZR held for one second
**after** entering Plus/Minus programming mode. Releasing both arms the
existing bounded recorder; Capture saves and Minus cancels. The selected
physical input is resolved through the active Switch mapping at the settings
core before storage. The board defaults map these shoulders to Switch L/R.
An unmapped, analog or manufacturer advanced route fails without a write.
The ordinary L/R + Plus boot recovery routes remain in the boot path and are
not changed by this running-application gesture. The source does not arm
macros on analog trigger travel.

Offline qualification, 2026-12-30:

- Seven production gesture/recorder sanitizer checks passed, including both
  shoulder choices, cancellation, profile-zero rejection and storage failure.
- The virtual production profile handler accepted fitted digital L/R output
  mappings, rejected an absent or trigger-stage mapping, and retained the
  existing remap/flash regression cases (2/2).
- Two full optional target builds matched: BIN SHA-256
  `5abb14d1808f75602f1d3f66b934ea7af6c3fd8b612e8f1bef5293cef557fc2a`,
  UF2 SHA-256
  `e194e621d97fce3374bdfb82f8cea7a5605eb0ac7c8ba2bd8997127378c9fd2e`.
  Application FLASH was 496,468 / 978,944 B; primary RAM was
  139,748 / 262,144 B. Closed-case recovery entry symbols remained linked.

This is source qualification, not an install package. Input-gesture feel,
visible RGB cues, HHL coexistence and real report output remain physical
acceptance gates. The installed `1798534805 / 0xB005` pair and settings were
not modified.
