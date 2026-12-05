"""Check UI coverage and CI command boundaries without booting a device."""
import importlib.util
import io
from pathlib import Path
import json
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("ci_ios", Path(__file__).with_name("ci-ios.py"))
ci = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ci)

DEVICES = {"devices": {"com.apple.CoreSimulator.SimRuntime.iOS-26-1": [
    {"name": "iPhone 17 Pro", "udid": "test-iphone", "state": "Booted", "isAvailable": True}
]}}


class CIIOSTests(unittest.TestCase):
    def test_every_current_ui_class_is_in_exactly_one_shard(self):
        ci.validate_shards()

    def test_added_removed_or_duplicate_classes_fail_closed(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            tests = root / "EchoesUITests"
            tests.mkdir()
            source = tests / "Example.swift"
            source.write_text("final class First: XCTestCase {}\n")
            ci.validate_shards(root, (("First",),))
            for text in ["", "class Second: XCTestCase {}",
                         "class First: XCTestCase {}\nclass Second: XCTestCase {}",
                         "class First: XCTestCase {}\nclass First: XCTestCase {}"]:
                source.write_text(text)
                with self.assertRaises(ValueError):
                    ci.validate_shards(root, (("First",),))
            source.write_text("class First: XCTestCase {}")
            for shards in [(("First",), ("First",)), (("First",), ())]:
                with self.assertRaises(ValueError):
                    ci.validate_shards(root, shards)

    def test_release_has_no_simulator_dependency_and_never_runs_tests(self):
        with patch.object(ci.subprocess, "run") as run, patch.object(ci.subprocess, "check_output") as read:
            ci.run("release")
            read.assert_not_called()
            self.assertEqual(run.call_count, 1)
            command = run.call_args.args[0]
            self.assertIn("Release", command)
            self.assertIn("generic/platform=iOS", command)
            self.assertIn("CODE_SIGNING_ALLOWED=NO", command)
            self.assertNotIn("CODE_SIGN_IDENTITY=-", command)
            self.assertEqual(command[-1], "build")
            self.assertTrue(run.call_args.kwargs["check"])

    def test_ui_shards_cover_all_classes_without_release_or_retry(self):
        selected = []
        for shard in range(len(ci.UI_SHARDS)):
            with patch.object(ci.subprocess, "run") as run, patch.object(
                    ci.subprocess, "check_output", return_value=json.dumps(DEVICES)):
                ci.run("ui", shard)
                self.assertEqual(run.call_count, 2)  # bootstatus + one Debug test invocation
                command = run.call_args.args[0]
                self.assertEqual(command[-1], "test")
                self.assertIn("Debug", command)
                self.assertNotIn("Release", command)
                self.assertIn("CODE_SIGNING_ALLOWED=YES", command)
                self.assertIn("CODE_SIGN_IDENTITY=-", command)
                self.assertNotIn("-allowProvisioningUpdates", command)
                self.assertNotIn("-retry-tests-on-failure", command)
                self.assertEqual(command[command.index("-collect-test-diagnostics") + 1], "never")
                self.assertEqual(command[command.index("-default-test-execution-time-allowance") + 1], "180")
                self.assertEqual(command[command.index("-maximum-test-execution-time-allowance") + 1], "240")
                self.assertEqual(command[command.index("-test-timeouts-enabled") + 1], "YES")
                classes = [item.split("/", 1)[1] for item in command if item.startswith("-only-testing:")]
                self.assertEqual(classes, list(ci.UI_SHARDS[shard]))
                selected.extend(classes)
        self.assertEqual(len(selected), len(set(selected)))

    def test_default_and_ui_only_modes_preserve_unfiltered_full_ui(self):
        for mode in ("all", "ui"):
            with self.subTest(mode=mode), patch.object(ci.subprocess, "run") as run, patch.object(
                    ci.subprocess, "check_output", return_value=json.dumps(DEVICES)):
                ci.run(mode)
                commands = [call.args[0] for call in run.call_args_list]
                builds = [command for command in commands if command[0] == "xcodebuild" and command[-1] == "build"]
                self.assertEqual(len(builds), 1 if mode == "all" else 0)
                self.assertEqual(sum(command[-1] == "test" for command in commands), 1)
                self.assertEqual(commands[-1][-1], "test")
                self.assertFalse(any(item.startswith("-only-testing:") for item in commands[-1]))

    def test_two_batches_cover_every_class_once_and_keep_original_classes_intact(self):
        ci.validate_shards(shards=ci.UI_BATCHES)
        expected = [name for group in ci.UI_SHARDS for name in group]
        selected = []
        for batch in range(len(ci.UI_BATCHES)):
            with patch.object(ci.subprocess, "run") as run, patch.object(
                    ci.subprocess, "check_output", return_value=json.dumps(DEVICES)):
                ci.run("ui", batch=batch)
                self.assertEqual(run.call_count, 2)
                command = run.call_args.args[0]
                self.assertEqual(command[-1], "test")
                self.assertNotIn("-retry-tests-on-failure", command)
                self.assertNotIn("-skip-testing", command)
                self.assertEqual(command[command.index("-default-test-execution-time-allowance") + 1], "180")
                self.assertEqual(command[command.index("-maximum-test-execution-time-allowance") + 1], "240")
                classes = [item.split("/", 1)[1] for item in command if item.startswith("-only-testing:")]
                self.assertEqual(classes, list(ci.UI_BATCHES[batch]))
                selected.extend(classes)
        self.assertEqual(selected, expected)
        self.assertEqual(len(selected), len(set(selected)))

    def test_invalid_or_combined_batch_stops_before_any_io(self):
        for mode, shard, batch in [("release", None, 0), ("all", None, 0), ("ui", 0, 0),
                                   ("ui", None, -1), ("ui", None, len(ci.UI_BATCHES)),
                                   ("ui", None, True), ("ui", None, "0")]:
            with self.subTest(mode=mode, shard=shard, batch=batch), patch.object(
                    ci.subprocess, "run") as run, patch.object(ci.subprocess, "check_output") as read:
                with self.assertRaises(ValueError):
                    ci.run(mode, shard, batch=batch)
                run.assert_not_called()
                read.assert_not_called()

    def test_missing_class_in_batch_stops_before_simulator_or_build(self):
        broken = (ci.UI_BATCHES[0][1:], ci.UI_BATCHES[1])
        with patch.object(ci, "UI_BATCHES", broken), patch.object(ci.subprocess, "run") as run, patch.object(
                ci.subprocess, "check_output") as read:
            with self.assertRaises(ValueError):
                ci.run("ui", batch=0)
            run.assert_not_called()
            read.assert_not_called()

    def test_simulator_boot_timeout_stops_before_build_or_tests(self):
        failure = ci.subprocess.TimeoutExpired("simctl bootstatus", 600)
        with patch.object(ci.subprocess, "run", side_effect=failure) as run, patch.object(
                ci.subprocess, "check_output", return_value=json.dumps(DEVICES)):
            with self.assertRaises(ci.subprocess.TimeoutExpired):
                ci.run("ui")
            self.assertEqual(run.call_count, 1)
            self.assertEqual(run.call_args.args[0][:3], ["xcrun", "simctl", "bootstatus"])
            self.assertEqual(run.call_args.kwargs["timeout"], 600)

    def test_invalid_shard_cannot_run_a_build_or_device_command(self):
        for mode, shard in [("release", 0), ("all", 0), ("ui", -1),
                            ("ui", len(ci.UI_SHARDS)), ("ui", True), ("bad", None)]:
            with patch.object(ci.subprocess, "run") as run, patch.object(ci.subprocess, "check_output") as read:
                with self.assertRaises(ValueError):
                    ci.run(mode, shard)
                run.assert_not_called()
                read.assert_not_called()

    def test_no_eligible_simulator_stops_before_build(self):
        with patch.object(ci.subprocess, "run") as run, patch.object(
                ci.subprocess, "check_output", return_value='{"devices":{}}'):
            with self.assertRaises(ValueError):
                ci.run("ui", 0)
            run.assert_not_called()

    def test_failed_build_is_propagated_and_does_not_start_ui(self):
        failure = ci.subprocess.CalledProcessError(65, "xcodebuild")
        with patch.object(ci.subprocess, "run", side_effect=failure), patch.object(
                ci.subprocess, "check_output") as read:
            with self.assertRaises(ci.subprocess.CalledProcessError):
                ci.run()
            read.assert_not_called()

    def test_summary_records_actual_selected_environment_without_device_identifier(self):
        with tempfile.TemporaryDirectory() as directory:
            summary = Path(directory) / "summary.md"
            with patch.object(ci.subprocess, "run"), patch.object(
                    ci.subprocess, "check_output", return_value=json.dumps(DEVICES)):
                ci.run("ui", 4, summary_path=summary)
            content = summary.read_text()
            self.assertIn("iPhone 17 Pro", content)
            self.assertIn("iOS-26-1", content)
            self.assertIn('"shard": 4', content)
            self.assertNotIn("test-iphone", content)

    def test_cli_environment_notice_is_escaped_and_imported_test_calls_do_not_publish_it(self):
        devices = json.loads(json.dumps(DEVICES))
        devices["devices"][next(iter(devices["devices"]))][0]["name"] = "iPhone %\n::notice::synthetic"
        for module, expected in [("ci_ios", 0), ("__main__", 1)]:
            output = io.StringIO()
            with patch.object(ci, "__name__", module), patch.dict(ci.os.environ, {"GITHUB_ACTIONS": "true"}), patch(
                    "sys.stdout", output), patch.object(ci.subprocess, "run"), patch.object(
                    ci.subprocess, "check_output", return_value=json.dumps(devices)):
                ci.run("ui", 6)
            notices = [line for line in output.getvalue().splitlines() if line.startswith("::notice")]
            self.assertEqual(len(notices), expected)
            if expected:
                self.assertIn("%25", notices[0])
                self.assertNotIn("test-iphone", notices[0])


if __name__ == "__main__":
    unittest.main()
