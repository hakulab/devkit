#!/bin/sh
set -eu

printf '%s\n' "$PWD"
for arg in "$@"; do
  printf '%s\n' "$arg"
done
