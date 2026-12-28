import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location('checker', Path(__file__).with_name('check-stateful.py'))
assert spec is not None and spec.loader is not None
checker = importlib.util.module_from_spec(spec)
spec.loader.exec_module(checker)
H = '-A INPUT -i swlan0 -p tcp -m tcp --dport {port} -j A9LAB_IN'
DROP = '-A A9LAB_IN -j DROP'
BASE = '''-P INPUT ACCEPT
{hooks}
-A INPUT -j bw_INPUT
-N A9LAB_IN
-A A9LAB_IN -m conntrack --ctstate INVALID -j DROP
{allow}-A A9LAB_IN -m limit --limit 5/min --limit-burst 10 -j LOG --log-prefix "A9LAB_DROP: "
-A A9LAB_IN -j DROP'''
HOOKS = '\n'.join(H.format(port=p) for p in [8080, 2222])
ALLOW = '''-A A9LAB_IN -s 192.168.43.50/32 -p tcp -m tcp --dport 2222 -m conntrack --ctstate ESTABLISHED -j RETURN
-A A9LAB_IN -s 192.168.43.50/32 -p tcp -m tcp --dport 2222 --tcp-flags FIN,SYN,RST,ACK SYN -m conntrack --ctstate NEW -j RETURN
-A A9LAB_IN -s 192.168.43.50/32 -p tcp -m tcp --dport 8080 -m conntrack --ctstate ESTABLISHED -j RETURN
-A A9LAB_IN -s 192.168.43.50/32 -p tcp -m tcp --dport 8080 --tcp-flags FIN,SYN,RST,ACK SYN -m conntrack --ctstate NEW -j RETURN
'''
V4 = BASE.format(hooks=HOOKS, allow=ALLOW)
V6 = BASE.format(hooks=HOOKS, allow='')


def snapshot(v4=V4, v6=V6, state='on\nNB 192.168.43.50'):
    return f'STATE {state}\nTABLE iptables\n{v4}\nTABLE ip6tables\n{v6}\n'


class FirewallCheckTest(unittest.TestCase):
    def test_expected(self):
        self.assertEqual(checker.check(snapshot()), ('on', []))

    def test_missing_drop(self):
        self.assertTrue(checker.check(snapshot(v6=V6.replace(DROP, '')))[1])

    def test_duplicate_hook(self):
        self.assertTrue(checker.check(snapshot(v4=V4.replace(HOOKS, HOOKS + '\n' + HOOKS)))[1])

    def test_displaced_hook(self):
        self.assertTrue(checker.check(snapshot(v4=V4.replace(HOOKS, '-A INPUT -j early\n' + HOOKS)))[1])

    def test_expired_lease(self):
        self.assertTrue(checker.check(snapshot(state='on'))[1])

    def test_off(self):
        self.assertTrue(checker.check(snapshot(state='off'))[1])
        self.assertEqual(checker.check(snapshot('-P INPUT ACCEPT', '-P INPUT ACCEPT', 'off')), ('off', []))

    def test_incomplete(self):
        with self.assertRaises(ValueError):
            checker.check(snapshot(v6=''))
