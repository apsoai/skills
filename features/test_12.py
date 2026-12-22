"""Acceptance tests for features/12.feature.

Each test runs one scenario of features/12.test.sh, named by its scenario ID.
Run from the repo root: python3 -m unittest features/test_12.py
"""

import pathlib
import subprocess
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "features" / "12.test.sh"


def run(scenario):
    proc = subprocess.run(["sh", str(SCRIPT), scenario], cwd=ROOT, capture_output=True,
                          text=True, start_new_session=True)
    return proc.returncode, proc.stdout + proc.stderr


class Test12(unittest.TestCase):
    def check(self, scenario):
        code, out = run(scenario)
        if code == 0 and f"SKIP {scenario}:" in out:
            self.skipTest(out.strip())
        self.assertEqual(code, 0, out)
        self.assertIn(f"ok   {scenario} ", out)

    def test_12_1_layer_table(self):
        """[12.1]"""
        self.check("12.1")

    def test_12_2_service_reserved_for_nest_provider(self):
        """[12.2]"""
        self.check("12.2")

    def test_12_3_no_framework_imports_in_domain(self):
        """[12.3]"""
        self.check("12.3")

    def test_12_4_cross_entity_domain_service_exception(self):
        """[12.4]"""
        self.check("12.4")

    def test_12_5_architecture_reference_linked(self):
        """[12.5]"""
        self.check("12.5")

    def test_12_6_no_service_file_or_nest_import_in_domain_example(self):
        """[12.6]"""
        self.check("12.6")

    def test_12_7_description_triggers(self):
        """[12.7]"""
        self.check("12.7")

    def test_12_8_plugin_version_bumped_and_consistent(self):
        """[12.8]"""
        self.check("12.8")

    def test_12_9_custom_endpoints_eval_passes(self):
        """[12.9]"""
        self.check("12.9")

    def test_12_10_introduction_agrees_with_three_layers(self):
        """[12.10]"""
        self.check("12.10")


if __name__ == "__main__":
    unittest.main()
