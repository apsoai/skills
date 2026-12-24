"""Acceptance tests for features/3.feature, one per scenario.

Each test runs the matching check in features/3.test.sh. Run from the repo root:
python3 -m unittest features/test_3.py
"""

import os
import subprocess
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPT = os.path.join(ROOT, "features", "3.test.sh")


def run_check(case, scenario):
    """Run one scenario check and fail or skip the test from its result."""
    result = subprocess.run(["sh", SCRIPT, scenario], cwd=ROOT, capture_output=True, text=True)
    output = result.stdout + result.stderr
    if output.startswith("skip " + scenario):
        case.skipTest(output.strip())
    case.assertEqual(result.returncode, 0, output)
    case.assertIn("ok   " + scenario, output)


class TestFeature3(unittest.TestCase):
    def test_3_1(self):
        run_check(self, "3.1")

    def test_3_2(self):
        run_check(self, "3.2")

    def test_3_3(self):
        run_check(self, "3.3")

    def test_3_4(self):
        run_check(self, "3.4")

    def test_3_5(self):
        run_check(self, "3.5")

    def test_3_6(self):
        run_check(self, "3.6")

    def test_3_7(self):
        run_check(self, "3.7")

    def test_3_8(self):
        run_check(self, "3.8")

    def test_3_9(self):
        run_check(self, "3.9")

    def test_3_10(self):
        run_check(self, "3.10")

    def test_3_11(self):
        run_check(self, "3.11")

    def test_3_12(self):
        run_check(self, "3.12")

    def test_3_13(self):
        run_check(self, "3.13")


if __name__ == "__main__":
    unittest.main()
