"""Exercise the GUI/worker protocol without starting a disk installation."""
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
GUI = runpy.run_path(str(HERE / "atikos-install-gui"))
WORKER = (HERE / "atikos-install").read_text().rsplit('main "$@"', 1)[0]


class FirmwareTest(unittest.TestCase):
    def test_network_firmware_without_detected_wifi_module(self):
        script = WORKER + r"""
TARGET=$1
SKIP=$2
LOG=/dev/null
lsmod() { return 1; }
info() { :; }
dialog() {
    shift 7
    while [ "$#" -ge 3 ]; do
        if [ "$3" = ON ] && [ "$1" != "$SKIP" ]; then
            printf '"%s" ' "$1" >&2
        fi
        shift 3
    done
}
step_firmware
apply_firmware_selection
"""
        for skip in ("none", "realtek-wifi"):
            with self.subTest(skip=skip), tempfile.TemporaryDirectory() as target:
                firmware = Path(target) / "usr/lib/firmware"
                files = [firmware / name for name in (
                    "rtw89/chip.bin.zst", "ath11k/chip.bin.zst", "mediatek/chip.bin.zst",
                    "brcm/chip.bin.zst", "iwlwifi-chip.ucode.zst",
                )]
                for path in files:
                    path.parent.mkdir(parents=True, exist_ok=True)
                    path.touch()
                subprocess.run(["sh", "-c", script, "worker", target, skip], check=True)
                self.assertEqual(files[0].exists(), skip != "realtek-wifi")
                self.assertTrue(all(path.exists() for path in files[1:]))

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
                    self.assertEqual(command.count("TRUE"), 6)
                worker.stdin.write(response)
                worker.stdin.flush()
                menu = GUI["read_dialog"](worker.stdout)
                self.assertEqual(menu[1], "Режим на инсталация")
                _, result = worker.communicate(b"cancel\n", timeout=3)
                self.assertEqual(result.strip(), expected)


if __name__ == "__main__":
    unittest.main()
