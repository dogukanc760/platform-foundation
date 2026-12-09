"""Exercise kubelet policy reconciliation locally without systemd or a cluster."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import yaml

ROOT = Path(__file__).resolve().parents[1]

class KubeletUpgradeTests(unittest.TestCase):
    def run_play(self, directory, tasks, extra=None):
        play = Path(directory) / 'play.yml'
        play.write_text(yaml.safe_dump([{'hosts': 'localhost', 'gather_facts': False,
            'vars': dict(kubelet_config_path=str(Path(directory)/'config.yaml'),
                         kubelet_limits_restart=False, kubelet_config_owner=str(os.getuid()),
                         kubelet_config_group=str(os.getgid()), **(extra or {})), 'tasks': tasks}]))
        env = os.environ | {'ANSIBLE_ROLES_PATH': str(ROOT/'ansible/roles'),
                            'ANSIBLE_LOCAL_TEMP': str(Path(directory)/'ansible-tmp'),
                            'ANSIBLE_REMOTE_TEMP': str(Path(directory)/'remote-tmp'),
                            'ANSIBLE_NOCOLOR': '1'}
        return subprocess.run(['ansible-playbook', '-i', 'localhost,', '-c', 'local', str(play)],
                              env=env, text=True, capture_output=True, timeout=60)

    def test_kubeadm_overwrite_is_repaired_and_second_run_is_idempotent(self):
        with tempfile.TemporaryDirectory() as tmp:
            config = Path(tmp)/'config.yaml'
            base = {'apiVersion': 'kubelet.config.k8s.io/v1beta1', 'kind': 'KubeletConfiguration',
                    'clusterDNS': ['10.96.0.10'], 'authentication': {'anonymous': {'enabled': False}},
                    'podPidsLimit': -1, 'serializeImagePulls': True}
            for attempt in range(2):
                # Simulate kubeadm replacing the customized file from its ConfigMap.
                config.write_text(yaml.safe_dump(base))
                result = self.run_play(tmp, [
                    {'ansible.builtin.include_role': {'name': 'node-limits'}},
                    {'ansible.builtin.assert': {'that': 'kubelet_limits_write is changed'}},
                    {'ansible.builtin.include_role': {'name': 'node-limits'}},
                    {'ansible.builtin.assert': {'that': 'not kubelet_limits_write.changed'}}])
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                actual = yaml.safe_load(config.read_text())
                self.assertEqual(actual['clusterDNS'], base['clusterDNS'])
                self.assertEqual(actual['authentication'], base['authentication'])
                self.assertEqual(actual['podPidsLimit'], 512)
                self.assertFalse(actual['serializeImagePulls'])
                self.assertEqual(actual['maxParallelImagePulls'], 3)
                self.assertEqual(actual['containerLogMaxFiles'], 3)
                self.assertEqual(actual['systemReserved']['memory'], '256Mi')
                self.assertEqual(actual['kubeReserved']['memory'], '256Mi')
                self.assertEqual(actual['evictionHard']['memory.available'], '200Mi')
                self.assertEqual(actual['imageGCLowThresholdPercent'], 70)

    def test_running_policy_mismatch_blocks_verification(self):
        with tempfile.TemporaryDirectory() as tmp:
            config = Path(tmp)/'config.yaml'; config.write_text('clusterDNS: [10.96.0.10]\n')
            result = self.run_play(tmp, [{'ansible.builtin.include_role': {'name': 'node-limits'}}])
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            actual = yaml.safe_load(config.read_text())
            tasks = [{'ansible.builtin.include_role': {'name': 'node-limits', 'tasks_from': 'verify'}}]
            for broken in (False, True):
                runtime = dict(actual)
                if broken: runtime['podPidsLimit'] = -1
                result = self.run_play(tmp, tasks, {'kubelet_effective': {'stdout': json.dumps({'kubeletconfig': runtime})}})
                if broken: self.assertNotEqual(result.returncode, 0)
                else: self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_upgrade_keeps_node_cordoned_until_runtime_policy_is_verified(self):
        play = yaml.safe_load((ROOT/'ansible/upgrade.yml').read_text())[0]
        tasks = play['tasks']
        index = lambda name: next(i for i,t in enumerate(tasks) if t.get('name') == name)
        apply = index('Upgrade first control plane')
        node = index('Upgrade other node configuration')
        restore = index('Restore node policy after kubeadm configuration replacement')
        restart = index('Restart kubelet')
        verify = index('Verify node policy before allowing workload scheduling')
        uncordon = index('Uncordon only after successful readiness and policy checks')
        self.assertLess(max(apply, node), restore)
        self.assertLess(restore, restart)
        self.assertLess(restart, verify)
        self.assertLess(verify, uncordon)
        self.assertFalse(tasks[restore]['vars']['kubelet_limits_restart'])
        self.assertEqual(tasks[index('Install reviewed kubelet and kubectl versions')]['ansible.builtin.apt']['policy_rc_d'], 101)
        self.assertEqual(play['serial'], 1)
        self.assertTrue(play['any_errors_fatal'])
