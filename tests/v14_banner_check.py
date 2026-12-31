"""Legacy phone-login browser check replaced by the email-only regression.

Run `python tests/e2e_web_test.py` instead. This wrapper keeps old bookmarks
working without retaining demo credentials or phone-login instructions.
"""
from pathlib import Path
import runpy

runpy.run_path(str(Path(__file__).with_name("e2e_web_test.py")), run_name="__main__")
