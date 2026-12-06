"""The one place /copyedit reaches into the humanize toolkit.

Resolution order:
1. The sibling checkout, ``<skills>/humanize/toolkit``, found by resolving this
   file's real path (symlinked installs resolve back into the repo).
2. An installed ``humanize_toolkit`` package.

Every other copyedit module imports humanize helpers from here and nowhere else.
The sibling is loaded under a private package name, so ``sys.path`` is never
touched and an installed ``humanize_toolkit`` is never shadowed.
"""
import importlib
import importlib.util
import sys
from pathlib import Path

__all__ = [
    "mask_literals", "unmask_literals", "code_lines",
    "read_prose", "write_prose", "fix_text",
]

_PRIVATE_NAME = "_copyedit_humanize_toolkit"
_SIBLING = Path(__file__).resolve().parent.parent.parent / "humanize" / "toolkit"


def _load_sibling():
    """Return the sibling toolkit as a package, or None when it is not there."""
    init = _SIBLING / "__init__.py"
    if not init.is_file():
        return None
    spec = importlib.util.spec_from_file_location(
        _PRIVATE_NAME, init, submodule_search_locations=[str(_SIBLING)])
    package = importlib.util.module_from_spec(spec)
    sys.modules[_PRIVATE_NAME] = package
    spec.loader.exec_module(package)
    return package


def _resolve():
    package = _load_sibling()
    if package is not None:
        return "sibling", package.__name__
    try:
        importlib.import_module("humanize_toolkit")
    except ImportError as e:
        raise ImportError(
            "copyedit needs the humanize toolkit: expected it at "
            f"{_SIBLING} or as an installed 'humanize_toolkit' package"
        ) from e
    return "package", "humanize_toolkit"


SOURCE, _PKG = _resolve()


def _get(module, name):
    return getattr(importlib.import_module(f"{_PKG}.{module}"), name)


mask_literals = _get("mla_format", "mask_literals")
unmask_literals = _get("mla_format", "unmask_literals")
code_lines = _get("mla_format", "code_lines")
read_prose = _get("textio", "read_prose")
write_prose = _get("textio", "write_prose")
fix_text = _get("emdash_fix", "fix_text")
