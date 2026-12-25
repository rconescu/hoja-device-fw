# Firmware source change scope at enhancement checkpoint

At device commit `2c11bb4` and library commit `979c364`, production C/C++/header/assembly files under device `rp2040/` and library `src/` plus `include/` were counted. External FLOSS, tests, Swift apps, installer/recovery utilities, generated builds and documentation are excluded. Baseline lines are physical source lines at the comparison revision. Churn is added plus deleted lines divided by those baseline lines; it measures review size, **not** a percentage of original behavior rewritten. Changed-file percentages use baseline file counts. These figures will change with later commits.

| Comparison | Baseline files / lines | Changed files | Added / deleted lines | Churn / baseline lines |
| --- | ---: | ---: | ---: | ---: |
| Device vs manufacturer `baa99ab` | 40 / 5,181 | 5 (12.5%) | 759 / 41 | 15.44% |
| Library vs manufacturer `faf3cad` | 281 / 46,004 | 41 (14.59%) | 2,284 / 458 | 5.96% |
| Combined vs manufacturer snapshots | 321 / 51,185 | 46 (14.33%) | 3,043 / 499 | 6.92% |
| Device vs installed tag `9085ea1` | 42 / 5,513 | 2 (4.76%) | 387 / 1 | 7.04% |
| Library vs installed dependency `1993ebf` | 286 / 46,731 | 14 (4.90%) | 1,109 / 10 | 2.39% |
| Combined enhancement vs installed | 328 / 52,244 | 16 (4.88%) | 1,496 / 11 | 2.88% |

The enhancement additions are concentrated in optional host metadata, controls, manual routing and RGB rules. Existing wake is guarded so an explicit manual selection cannot send the legacy host's Switch 2 beacon. The wake refactor and manual route remain source-only; the installed `1798120004 / 0xB005` pair is unchanged. Manufacturer settings and calibration formats are retained. No production source file was deleted in either comparison. That fact alone does not establish complete feature parity; the [backlog](backlog.md) tracks manufacturer-app, mode, timing and physical regression gates.

For an upstream proposal, split the already demonstrated Switch 2 wake and battery work from optional multi-host/RGB/native-app experiments. The latter are still off by default or client-side and need physical acceptance before proposing them as general controller behavior. Private calibration, pairing and recovery data must stay out of the public proposal.
