#!/bin/sh
set -eu

if [ "$#" -ne 2 ] || { [ "$1" != "--install" ] && [ "$1" != "--check" ]; }; then
  echo "Usage: sh Tools/vendor-quickjs.sh --install|--check /path/to/quickjs-2026-06-04.tar.xz" >&2
  exit 2
fi
mode=$1
archive=$2
expected=b376e839b322978313d929fd20663b11ba58b75df5a46c126dd19ea2fa70ad2a
if [ ! -f "$archive" ] || [ -L "$archive" ]; then
  echo "The source archive must be an existing regular file." >&2
  exit 2
fi
actual=$(shasum -a 256 "$archive" | awk '{print $1}')
if [ "$actual" != "$expected" ]; then
  echo "The source archive does not match the recorded SHA-256." >&2
  exit 2
fi
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
target="$root/apps/ios/Vendor/QuickJS"
scratch=$(mktemp -d "${TMPDIR:-/tmp}/tallylane-quickjs-vendor.XXXXXXXX")
files='quickjs.c quickjs-atom.h quickjs-opcode.h dtoa.c dtoa.h cutils.c cutils.h list.h libunicode.c libunicode.h libunicode-table.h libregexp.c libregexp.h libregexp-opcode.h LICENSE'
for file in $files quickjs.h; do
  tar -xOf "$archive" "quickjs-2026-06-04/$file" > "$scratch/$file"
done
if [ "$mode" = "--install" ]; then
  if [ -e "$target" ] || [ -L "$target" ]; then
    echo "The destination already exists; no files were overwritten." >&2
    exit 1
  fi
  mkdir -p "$target/include"
  for file in $files; do cp "$scratch/$file" "$target/$file"; done
  cp "$scratch/quickjs.h" "$target/include/quickjs.h"
else
  if [ ! -d "$target" ] || [ -L "$target" ] || [ -n "$(find "$target" -type l -print -quit)" ]; then
    echo "The vendor directory is missing or contains a symbolic link." >&2
    exit 1
  fi
  for file in $files; do cmp -s "$scratch/$file" "$target/$file" || { echo "Mismatch: $file" >&2; exit 1; }; done
  cmp -s "$scratch/quickjs.h" "$target/include/quickjs.h" || { echo "Mismatch: quickjs.h" >&2; exit 1; }
fi
echo "QuickJS source $mode verified against the pinned archive."
