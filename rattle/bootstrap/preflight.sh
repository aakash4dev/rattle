#!/bin/bash
# Copyright 2026 Anthropic PBC
# SPDX-License-Identifier: Apache-2.0

# preflight.sh [COMPILER]: checks what ../bootstrap.sh needs before it starts, so that a missing tool or too
# little memory shows up now rather than hours into a build. Run it from the rattle folder. The limits are
# the ones in README.md. Setting RATTLE_SKIP_PREFLIGHT=1 skips every check.

set -uo pipefail

[ "${RATTLE_SKIP_PREFLIGHT:-}" = 1 ] && exit 0

problems=()
warnings=()

# version_at_least HAVE WANT: whether the dotted version HAVE is at least WANT.
version_at_least() {
  [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n 1)" = "$2" ]
}

[ "$(uname -s)" = Linux ] && [ "$(uname -m)" = x86_64 ] ||
  problems+=("Rattle only builds on x86-64 Linux, and this is $(uname -s) on $(uname -m).")

grep -qw avx2 /proc/cpuinfo 2> /dev/null || problems+=("The processor doesn't report AVX2.")

version_at_least "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}" 4.4 ||
  problems+=("Bash is $BASH_VERSION, and the build needs 4.4 or later.")

coreutils=$(sort --version 2> /dev/null | sed -En '1s/.*coreutils\)? ([0-9.]+).*/\1/p')
if [ -z "$coreutils" ]; then
  problems+=("The GNU coreutils weren't found, and the build needs version 8.31 or later.")
elif ! version_at_least "$coreutils" 8.31; then
  problems+=("The GNU coreutils are version $coreutils, and the build needs 8.31 or later.")
fi

for command in rustup cargo gcc; do
  command -v "$command" > /dev/null || problems+=("$command isn't on the PATH.")
done

if command -v rustup > /dev/null &&
  ! grep -qx x86_64-unknown-linux-musl < <(cd ../antt 2> /dev/null && rustup target list --installed 2> /dev/null); then
  problems+=("The musl target isn't installed for antt's toolchain. Run: (cd ../antt && rustup target add x86_64-unknown-linux-musl)")
fi

[ -d ../antt ] || problems+=("AnTT isn't at ../antt.")
[ -d ../x86-model ] || problems+=("The x86 model isn't at ../x86-model.")

# A full bootstrap needs 32 GiB. Starting from a given compiler, we ask for the 16 GiB that using Rattle needs.
# The kernel reports a little less than the installed memory, so this allows 10% below.
if [ -n "${1:-}" ]; then want=16; else want=32; fi
total=$(awk '/^MemTotal/ { print int($2 / 1048576 + 0.5) }' /proc/meminfo 2> /dev/null)
short=$(awk -v want="$want" '/^MemTotal/ { print ($2 < want * 1048576 * 0.9 ? 1 : 0) }' /proc/meminfo 2> /dev/null)
if [ "$short" = 1 ]; then
  problems+=("This machine has about $total GiB of memory, and this build needs $want GiB. Set RATTLE_SKIP_PREFLIGHT=1 to try anyway, and JOBS=1 to use less.")
fi

free=$(df -Pk . 2> /dev/null | awk 'NR == 2 { print int($4 / 1048576) }')
if [ -n "$free" ] && [ "$free" -lt 10 ]; then
  warnings+=("Only $free GiB is free here, and the build needs at least about 10 GB.")
fi

for warning in "${warnings[@]}"; do echo "warning: $warning" >&2; done
if [ ${#problems[@]} -gt 0 ]; then
  for problem in "${problems[@]}"; do echo "error: $problem" >&2; done
  echo "The build didn't start. Set RATTLE_SKIP_PREFLIGHT=1 to skip these checks." >&2
  exit 1
fi
