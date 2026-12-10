#!/bin/sh
# libs/python through its public API (earthmetrictime), host python3.
exec python3 "$(dirname "$0")/python-batch.py"
