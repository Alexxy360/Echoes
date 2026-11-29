"""Check UI coverage and CI command boundaries without booting a device."""
import importlib.util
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
                self.assertNotIn("-retry-tests-on-failure", command)
                classes = [item.split("/", 1)[1] for item in command if item.startswith("-only-testing:")]
                self.assertEqual(classes, list(ci.UI_SHARDS[shard]))
                selected.extend(classes)
        self.assertEqual(len(selected), len(set(selected)))

    def test_default_preserves_release_and_unfiltered_full_ui(self):
        with patch.object(ci.subprocess, "run") as run, patch.object(
                ci.subprocess, "check_output", return_value=json.dumps(DEVICES)):
            ci.run()
            commands = [call.args[0] for call in run.call_args_list]
            self.assertEqual(commands[0][-1], "build")
            self.assertEqual(commands[-1][-1], "test")
            self.assertFalse(any(item.startswith("-only-testing:") for item in commands[-1]))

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


if __name__ == "__main__":
    unittest.main()
