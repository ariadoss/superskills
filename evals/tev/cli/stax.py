#!/usr/bin/env python3
"""stax: a small lending-library CLI whose help text is empty."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from core import run  # noqa: E402

if __name__ == "__main__":
    sys.exit(run(sys.argv[1:], {}))
