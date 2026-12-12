"""Exercise the GUI/worker protocol without starting a disk installation."""
from pathlib import Path
import runpy
import subprocess
import unittest
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
GUI = runpy.run_path(str(HERE / "atikos-install-gui"))
WORKER = (HERE / "atikos-install").read_text().rsplit('main "$@"', 1)[0]


class FirmwareTest(unittest.TestCase):
    def test_after_account(self):
        script = WORKER + r"""
GUI_WORKER=1
LOG=/dev/null
exec 7>&1 8<&0
atikos_net_online() { return 0; }
lsmod() { printf 'iwlwifi 1 0\ni915 1 0\n'; }
step_account
step_network
step_firmware
printf '%s\n' "$FIRMWARE_FAMILIES" >&2
step_target
"""
        for choice, expected in [(b"intel-wifi i915", b"intel-wifi i915"),
                                 (b"i915", b"i915"), (b"", b""),
                                 (b"unknown", b""), (None, b"")]:
            with self.subTest(choice=choice), subprocess.Popen(
                ["sh", "-c", script], stdin=subprocess.PIPE,
                stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            ) as worker:
                for answer in (b"host", b"user", b"password", b"password"):
                    GUI["read_dialog"](worker.stdout)
                    worker.stdin.write(b"ok\n" + answer + b"\n")
                    worker.stdin.flush()
                request = GUI["read_dialog"](worker.stdout)
                self.assertEqual(request[2], "--checklist")
                with patch("subprocess.run") as run:
                    run.return_value.returncode = int(choice is None)
                    run.return_value.stdout = (choice or b"") + b"\n"
                    response = GUI["show_dialog"](request)
                    command = run.call_args.args[0]
                    self.assertIn("--print-column=2", command)
                    self.assertEqual(command.count("TRUE"), 2)
                worker.stdin.write(response)
                worker.stdin.flush()
                menu = GUI["read_dialog"](worker.stdout)
                self.assertEqual(menu[1], "Режим на инсталация")
                _, result = worker.communicate(b"cancel\n", timeout=3)
                self.assertEqual(result.strip(), expected)


if __name__ == "__main__":
    unittest.main()
