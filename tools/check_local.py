#!/usr/bin/env python3
"""Run offline checks. No plan/apply, cluster calls, SSH, or secret output."""
from pathlib import Path
import json
import os
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
CACHE = Path(os.environ.get('PLATFORM_CACHE_DIR', str(Path.home() / '.cache/platform-foundation')))
CACHE.mkdir(parents=True, exist_ok=True)
REPORT = CACHE / 'local-checks.json'
checks = []

def run(name, command, cwd=ROOT, env=None):
    env = (os.environ | {'PYTHONDONTWRITEBYTECODE': '1'}) if env is None else (env | {'PYTHONDONTWRITEBYTECODE': '1'})
    result = subprocess.run(command, cwd=cwd, env=env, text=True, capture_output=True, timeout=120)
    checks.append({'name': name, 'passed': result.returncode == 0,
                   'exit_code': result.returncode,
                   'output': (result.stdout + result.stderr)[-12000:]})
    print(('PASS ' if result.returncode == 0 else 'FAIL ') + name, flush=True)
    if result.returncode != 0 and os.environ.get('GITHUB_ACTIONS') == 'true':
        print('::group::' + name + ' diagnostics', flush=True)
        print(checks[-1]['output'], flush=True)
        print('::endgroup::', flush=True)

run('customer contracts', [sys.executable, 'tools/platformctl.py', 'validate'])
run('unit and render acceptance', [sys.executable, '-m', 'unittest', 'discover', '-s', 'tests', '-v'])
run('terraform format', ['terraform', 'fmt', '-check', '-recursive', 'infra'])
for stack, data_name in [('infra', 'terraform-validation'), ('infra/stacks/cluster', 'validate-cluster'), ('infra/stacks/customer', 'validate-customer'), ('infra/stacks/management', 'validate-management')]:
    tfenv = os.environ | {'TF_DATA_DIR': str(CACHE / data_name), 'TF_IN_AUTOMATION': '1', 'TF_INPUT': '0'}
    command = ['terraform', 'init', '-backend=false', '-input=false', '-lockfile=readonly']
    mirror = Path(os.environ.get('PLATFORM_PROVIDER_MIRROR', str(CACHE / 'provider-mirror')))
    if mirror.exists(): command += ['-plugin-dir=' + str(mirror)]
    run('terraform init ' + stack, command, cwd=ROOT / stack, env=tfenv)
    run('terraform validate ' + stack, ['terraform', 'validate', '-no-color'], cwd=ROOT / stack, env=tfenv)
    if stack.endswith('/customer'):
        run('terraform mocked reliability acceptance', ['terraform', 'test', '-no-color'], cwd=ROOT / stack, env=tfenv)

for chart in sorted((ROOT / 'infra/helm').iterdir()):
    if chart.is_dir():
        run('helm lint ' + chart.name, ['helm', 'lint', str(chart)])

shells = sorted(ROOT.rglob('*.sh'))
for script in shells:
    run('shell syntax ' + str(script.relative_to(ROOT)), ['bash', '-n', str(script)])

temp = CACHE / 'ansible-tmp'
temp.mkdir(parents=True, exist_ok=True)
env = os.environ | {'ANSIBLE_LOCAL_TEMP': str(temp)}
for playbook in ['site.yml', 'migrate-to-ha.yml', 'verify.yml', 'edge-proxy.yml', 'velero.yml', 'preflight.yml', 'maintenance.yml', 'backup.yml', 'upgrade.yml']:
    run('ansible syntax ' + playbook,
        ['ansible-playbook', '--syntax-check', '-i', 'localhost,', '-e', 'init_node=localhost', playbook],
        cwd=ROOT / 'ansible', env=env)

run('publication hygiene', [sys.executable, 'tools/publication_check.py'])
run('secret scan', ['gitleaks', 'dir', str(ROOT), '--redact', '--no-banner', '--report-format', 'json', '--report-path', str(CACHE / 'secret-scan.json')])
REPORT.write_text(json.dumps({'passed': all(c['passed'] for c in checks), 'checks': checks}, ensure_ascii=False, indent=2) + '\n')
print(f'{sum(c["passed"] for c in checks)}/{len(checks)} checks passed')
sys.exit(0 if all(c['passed'] for c in checks) else 1)
