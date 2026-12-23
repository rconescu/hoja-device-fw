#!/bin/sh
set -eu
root=$(CDPATH='' cd -- "$(dirname "$0")" && pwd)
if [ "$(/usr/bin/uname -m)" != arm64 ]; then
  printf '%s\n' 'Open this recovery kit on an Apple Silicon Mac using native Terminal.' >&2
  exit 1
fi
export PYTHONDONTWRITEBYTECODE=1 PYTHONNOUSERSITE=1
python="$root/runtime/bin/python3.13"
exec "$python" -E -s -B "$root/tools/launch.py" "$@"
