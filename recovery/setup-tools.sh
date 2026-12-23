#!/bin/sh
set -eu
root=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
python=${GCU_PYTHON:-python3.13}
"$python" -c 'import platform,sys; sys.exit(0 if sys.version_info[:2] == (3,13) and platform.machine() == "arm64" and sys.platform == "darwin" else "Use macOS ARM64 Python 3.13")'
"$python" "$root/tools/recover.py" verify
"$python" -m venv "$root/.venv"
"$root/.venv/bin/python" -m pip --disable-pip-version-check install --no-index \
  --find-links "$root/wheels" esptool==4.14.0 pyusb==1.3.1
