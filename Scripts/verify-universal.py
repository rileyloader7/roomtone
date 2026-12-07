#!/usr/bin/env python3
"""Verify both required architectures using Apple and LLVM lipo's shared interface."""
import subprocess
import sys

if len(sys.argv) != 2:
    raise SystemExit('Usage: python3 verify-universal.py path/to/executable')
architectures = set(subprocess.check_output(['xcrun', 'lipo', '-archs', sys.argv[1]], text=True).split())
if not {'arm64', 'x86_64'} <= architectures:
    raise SystemExit('Universal app required; found: ' + ', '.join(sorted(architectures)))
print('Verified Apple silicon and Intel architectures.')
