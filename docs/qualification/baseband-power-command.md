# Original baseband power-command dispatch

The original ESP32 baseband's `I2C_STATUS_POWER_CODE` adapter already maps
`POWER_CODE_RESET` to `TP_POWERCOMMAND_REBOOT` and `POWER_CODE_CRITICAL` to
`TP_POWERCOMMAND_LOWPOWER`. The shared RP2040 transport handler previously
ignored both commands. It now uses the existing orderly `hoja_deinit`/restart
path for reset and the existing critical-battery warning/shutdown state
machine for low power. The latter keeps its 6.5-second warning and fresh-PMIC
external-power cancellation; no voltage, percentage or charger threshold was
changed. The manual shutdown and Switch sleep commands are unchanged.

Offline qualification, 2026-12-30: the production transport source was linked
with host callbacks under ASan/UBSan. Reset selected the restart callback,
critical power entered the existing critical-warning path, and shutdown still
selected the ship callback. Two full optional GCU-R4K target builds matched
with the installed HCI architecture: BIN SHA-256
`31fc426879658bcb084495f868daa15857940468e959bc2c2243c64737cd0e68`,
UF2 SHA-256
`66d3f81584aff211b799dbc3b3af484b65c64c1da4cf38fb01faf016b4f81ebb`.
The linker reported 496,372 / 978,944 B application FLASH and
139,748 / 262,144 B primary RAM; the closed-case entry-symbol gate passed.
This is a shared-source correction for
the original baseband adapter; the installed `1798534805 / 0xB005` pair is
unchanged. A real original-baseband power-code event and resulting PMIC/RGB
behavior still require physical qualification if that compatibility mode is
deployed. Do not simulate a low battery by altering protection thresholds.
