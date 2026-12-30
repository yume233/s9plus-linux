"""Exercise actual recovery stream/check routines on disposable regular files."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile

BASE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BASE / "tools"))
from bundle import M, profile

runner = (BASE / "recovery/runner.sh").read_text()
functions = runner[runner.index("say()"):runner.index('say "S9+')] + runner[runner.index("part()"):runner.index("payload()")]


class TestRecovery(unittest.TestCase):
    def test_reject_profile(self):
        with tempfile.TemporaryDirectory() as d:
            f = Path(d) / "bad.json"
            f.write_text(json.dumps(dict(loader="G9650;echo unsafe", twrp="3.7", sectors=30000000, previous="0"*64)))
            with self.assertRaises(ValueError):
                profile(f)
        self.assertEqual(profile(None)["loader"], "LAB")

    def test_missing_profile_stops_before_device_probe(self):
        script = runner.replace("# @VALUES@", "loader=LAB\nmode=UPDATE").replace("# @PAYLOAD@", "    :")
        result = subprocess.run(["sh","-c",script,"run","3","1","dummy"],capture_output=True)
        self.assertNotEqual(result.returncode,0)
        self.assertIn(b"Lab archive", result.stdout)

    def simulate(self, fault):
        with tempfile.TemporaryDirectory() as d:
            base = Path(d)
            boot, data = base/"boot", base/"data"
            old = b"A"*M
            boot.write_bytes(old)
            data.write_bytes(old*2)
            chunks = {"a": b"B"*M, "b": b"C"*M, "kernel": b"D"*M}
            with zipfile.ZipFile(base/"input.zip", "w", zipfile.ZIP_DEFLATED) as z:
                for name, part in chunks.items():
                    z.writestr(name, b"bad" if name == fault else part)
            actions = []
            for name, part in chunks.items():
                path = "boot" if name == "kernel" else "data"
                actions.append(f"block {name} {M} {hashlib.sha256(part).hexdigest()} {int(name=='b')} {path}")
            script = "set -eu\nfd=1\ntmp=.\nzip=input.zip\n" + functions
            if fault == "readback":
                script += 'dd() { command dd "$@"; case "$2" in of=./readback) echo bad > ./readback;; esac; }\n'
            script += "phase=check\n" + "\n".join(actions)
            script += "\ncp boot backup\nphase=write\n" + "\n".join(actions)
            result = subprocess.run(["sh","-c",script],cwd=d,capture_output=True)
            if fault:
                self.assertNotEqual(result.returncode,0)
                self.assertEqual(boot.read_bytes(),old)
                if fault != "readback":
                    self.assertEqual(data.read_bytes(),old*2)
                    self.assertFalse((base/"backup").exists())
                else:
                    self.assertIn(b"readback a",result.stdout)
            else:
                self.assertEqual(result.returncode,0,result.stderr)
                self.assertEqual(boot.read_bytes(),chunks["kernel"])
                self.assertEqual(data.read_bytes(),chunks["a"]+chunks["b"])
                boot.write_bytes((base/"backup").read_bytes())
                self.assertEqual(boot.read_bytes(),old)

    def test_write_and_boot_restore(self):
        self.simulate(None)

    def test_last_chunk_bad(self):
        self.simulate("b")

    def test_boot_bad(self):
        self.simulate("kernel")

    def test_failed_readback(self):
        self.simulate("readback")


if __name__ == "__main__":
    unittest.main()
