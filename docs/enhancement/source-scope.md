# Firmware source change scope at current enhancement checkpoint

At device commit `1916563` and library commit `98d4ce2`, production C/C++/header/assembly files under device `rp2040/` and library `src/` plus `include/` were counted with [`gcu-source-scope.py`](../../scripts/gcu-source-scope.py). External FLOSS, tests, Swift apps, installer/recovery utilities, generated builds and documentation are excluded. Baseline lines are physical source lines at the comparison revision. Churn is added plus deleted lines divided by those baseline lines; it measures review size, **not** a percentage of original behavior rewritten. Changed-file percentages use baseline file counts. Run the script again after future commits.

| Comparison | Baseline files / lines | Changed files | Added / deleted lines | Churn / baseline lines |
| --- | ---: | ---: | ---: | ---: |
| Device vs manufacturer `baa99ab` | 40 / 5,181 | 5 (12.50%) | 764 / 41 | 15.54% |
| Library vs manufacturer `faf3cad` | 281 / 46,004 | 63 (22.42%) | 4,780 / 535 | 11.55% |
| Combined vs manufacturer | 321 / 51,185 | 68 (21.18%) | 5,544 / 576 | 11.96% |
| Device vs installed `9085ea1` | 42 / 5,513 | 3 (7.14%) | 393 / 2 | 7.16% |
| Library vs installed `1993ebf` | 286 / 46,731 | 36 (12.59%) | 3,608 / 90 | 7.91% |
| Combined vs installed | 328 / 52,244 | 39 (11.89%) | 4,001 / 92 | 7.83% |

The enhancement additions span optional host metadata/routing, RGB rules, turbo, face sequences and profile snapshots. Existing wake is guarded so an explicit manual selection cannot send the legacy host's Switch 2 beacon. The wake refactor and optional features remain source-only; the installed `1798120004 / 0xB005` pair is unchanged. Manufacturer settings and calibration formats are retained. No production source file was deleted in either comparison. That fact alone does not establish complete feature parity; the [backlog](backlog.md) tracks manufacturer-app, mode, timing and physical regression gates.

For an upstream proposal, split the already demonstrated Switch 2 wake and battery work from optional multi-host/RGB/native-app experiments. The latter are still off by default or client-side and need physical acceptance before proposing them as general controller behavior. Private calibration, pairing and recovery data must stay out of the public proposal.
