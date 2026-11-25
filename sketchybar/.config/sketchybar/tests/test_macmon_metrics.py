import os
import pathlib
import subprocess
import tempfile
import unittest

SCRIPT = pathlib.Path(__file__).resolve().parents[1] / 'plugins' / 'macmon.sh'

class MacmonTest(unittest.TestCase):
    def run_collector(self, payload, exit_code=0):
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            macmon = root / 'macmon'
            macmon.write_text('#!/bin/sh\nprintf "%s\\n" "$PAYLOAD"\nexit "$EXIT_CODE"\n')
            bar = root / 'sketchybar'
            bar.write_text('#!/bin/sh\nprintf "%s\\n" "$*" >> "$OUTPUT"\n')
            macmon.chmod(0o755); bar.chmod(0o755)
            output = root / 'output'
            env = dict(os.environ, MACMON_BIN=str(macmon), SKETCHYBAR_BIN=str(bar), PAYLOAD=payload, EXIT_CODE=str(exit_code), OUTPUT=str(output))
            subprocess.run(['/bin/sh', str(SCRIPT)], env=env, check=True)
            return output.read_text() if output.exists() else ''

    def test_scaled_ratios_set_both_graphs(self):
        result = self.run_collector('{"cpu_scaled_ratio":0.125,"gpu_scaled_ratio":0.625}')
        self.assertIn('--set cpu', result)
        self.assertIn('label=13%', result)
        self.assertIn('--push cpu 0.125', result)
        self.assertIn('--set gpu', result)
        self.assertIn('label=63%', result)
        self.assertIn('--push gpu 0.625', result)

    def test_bad_sample_reports_unavailable_without_push(self):
        result = self.run_collector('{}')
        self.assertIn('label=--', result)
        self.assertNotIn('--push', result)

    def test_failed_macmon_reports_unavailable(self):
        result = self.run_collector('', 1)
        self.assertIn('label=--', result)
        self.assertNotIn('--push', result)

if __name__ == '__main__':
    unittest.main()
