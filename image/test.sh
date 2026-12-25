#!/bin/bash
# Startet das Image in einem emulierten Raspberry Pi 1 und prüft den Betrieb samt Stromausfall
set -euo pipefail
cd "$(dirname "$0")"
docker build -q -t heizung-test - >/dev/null <<'D'
FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979
RUN apt-get update && apt-get install -y --no-install-recommends qemu-system-arm qemu-utils mtools openssh-client sshpass curl
D
run() { docker run --rm -e NODE -v "$PWD/build/$NODE.img:/heizung.img:ro" -v "$PWD/../.env.local:/env:ro" -v "$PWD/test-boot.sh:/t.sh:ro" heizung-test bash /t.sh "$1"; }
run ohne-daten & pid=$!
fail=0; run normal || fail=1; wait $pid || fail=1
exit $fail
