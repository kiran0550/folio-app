#!/bin/bash
set -eu
cd "$(dirname "$0")"
binary=Folio.app/Contents/MacOS/Folio
if [[ ! -x "$binary" ]]; then
    echo 'Folio is missing. Run bash setup.sh first.' >&2
    exit 1
fi
exec "$binary" "$@"
