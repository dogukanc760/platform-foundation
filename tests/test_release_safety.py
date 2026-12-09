"""Exercise the actual generated updater shell and Helm artifacts, without a cluster."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import textwrap
import unittest

ROOT = Path(__file__).resolve().parents[1]

class UpdaterTests(unittest.TestCase):
    def run_updater(self, blocked=False):
        text = (ROOT / 'infra/modules/customer/flux.tf').read_text()
        script = re.search(r'args = \[<<-SCRIPT\n(.*?)\n\s*SCRIPT', text, re.S).group(1)
        script = textwrap.dedent(script).replace('${kubernetes_namespace.this.metadata[0].name}', 'fixture')
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            mock = tmp / 'kubectl'
            mock.write_text('''#!/bin/sh
echo "$*" >> "$CALL_LOG"
case "$*" in
  'get deployments '*) printf '%s' "$BLOCKED" ;;
  'get imagepolicy sample-api '*) echo 'fixture/api:v2' ;;
  'get deploy sample-api '*) echo 'fixture/api:v1' ;;
  'set image '*) exit 0 ;;
  'rollout status '*) exit 1 ;;
  'annotate '*) exit 0 ;;
  *) exit 17 ;;
esac
''')
            mock.chmod(0o700)
            log = tmp / 'calls'
            env = os.environ | {'PATH': str(tmp) + os.pathsep + os.environ['PATH'],
                                'CALL_LOG': str(log), 'BLOCKED': 'true' if blocked else ''}
            result = subprocess.run(['sh', '-c', script], env=env, capture_output=True, text=True, timeout=10)
            return result, log.read_text()

    def test_failed_rollout_latches_and_never_scales_to_zero(self):
        result, log = self.run_updater()
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn('release-blocked=true', log)
        self.assertNotIn('scale ', log)
        self.assertEqual(log.count('set image '), 1)
        self.assertEqual(log.count('rollout status '), 1)

    def test_next_cron_run_cannot_continue_a_blocked_release(self):
        result, log = self.run_updater(blocked=True)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertNotIn('set image ', log)
        self.assertNotIn('annotate ', log)
        self.assertNotIn('scale ', log)

@unittest.skipUnless(shutil.which('helm'), 'Helm is required for render acceptance')
class HelmTests(unittest.TestCase):
    def render_chart(self, chart, values=None):
        with tempfile.TemporaryDirectory() as tmp:
            cmd = ['helm', 'template', chart, str(ROOT / 'infra/helm' / chart)]
            if values is not None:
                p = Path(tmp) / 'values.json'
                p.write_text(json.dumps(values))
                cmd += ['-f', str(p)]
            result = subprocess.run(cmd, capture_output=True, text=True, timeout=30)
            self.assertEqual(result.returncode, 0, result.stderr)
            return result.stdout

    def test_all_charts_render_with_existing_defaults(self):
        for chart in sorted((ROOT / 'infra/helm').iterdir()):
            if chart.is_dir():
                with self.subTest(chart=chart.name):
                    self.render_chart(chart.name)

    def test_api_digest_wins_over_tag(self):
        digest = 'sha256:' + 'a' * 64
        output = self.render_chart('sample-api', {'image': {'repository': 'registry.test/api', 'tag': 'old', 'digest': digest}})
        self.assertIn('registry.test/api@' + digest, output)
        self.assertNotIn('registry.test/api:old', output)

    def test_ui_module_digest_is_supported(self):
        digest = 'sha256:' + 'b' * 64
        output = self.render_chart('sample-ui', {'modules': {'auth': {'image': {'repository': 'registry.test/auth', 'tag': 'old', 'digest': digest}}}})
        self.assertIn('registry.test/auth@' + digest, output)

    def test_null_probes_preserve_customer_opt_out(self):
        output = self.render_chart('sample-api', {'livenessProbe': None, 'readinessProbe': None, 'startupProbe': None})
        self.assertNotIn('livenessProbe:', output)
        self.assertNotIn('readinessProbe:', output)
        self.assertNotIn('startupProbe:', output)

    def test_database_is_not_a_liveness_restart_trigger(self):
        output = self.render_chart('sample-api')
        self.assertNotIn('databaseStatus', output)
        self.assertIn('tcpSocket:', output)

if __name__ == '__main__':
    unittest.main()
