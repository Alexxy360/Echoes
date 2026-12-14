"""Check UI coverage and CI command boundaries without booting a device."""
import importlib.util
import io
from pathlib import Path
import json
import tempfile
import plistlib
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("ci_ios", Path(__file__).with_name("ci-ios.py"))
ci = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ci)

DEVICES = {"devices": {"com.apple.CoreSimulator.SimRuntime.iOS-26-1": [
    {"name": "iPhone 17 Pro", "udid": "test-iphone", "state": "Booted", "isAvailable": True}
]}}


class CIIOSTests(unittest.TestCase):
    def test_ui_fixture_stays_inactive_when_ordinary_debug_is_configured(self):
        fixture_path = ci.ROOT / "Configuration" / "Echoes-UI-Tests-Info.plist"
        fixture = plistlib.loads(fixture_path.read_bytes())
        self.assertFalse(any(key.startswith("EchoesGateway") for key in fixture))
        debug = plistlib.loads((ci.ROOT / "Echo" / "Echoes-Debug-Info.plist").read_bytes())
        self.assertTrue(debug["EchoesGatewayApplication"]["enabled"])
        self.assertEqual(debug["EchoesGatewayApplication"]["environment"], "Development")
        with patch.object(ci.subprocess, "run") as run, patch.object(
                ci.subprocess, "check_output", return_value=json.dumps(DEVICES)):
            ci.run("all")
            commands = [call.args[0] for call in run.call_args_list if call.args[0][0] == "xcodebuild"]
            self.assertEqual(len(commands), 2)
            self.assertFalse(any(item.startswith("INFOPLIST_FILE=") for item in commands[0]))
            self.assertIn("INFOPLIST_FILE=" + str(fixture_path), commands[1])

    def test_core_scope_keeps_every_core_class_and_no_avatar_class(self):
        self.assertEqual(ci.UI_CORE, ("EchoesUITests", "GatewayStartupUITests", "GatewayCommunityUITests",
                                     "GatewayProfileUITests", "GatewayDeletionUITests", "GatewaySettingsUITests",
                                     "PrivateSDKProbeUITests"))
        with patch.object(ci.subprocess, "run") as run, patch.object(
                ci.subprocess, "check_output", return_value=json.dumps(DEVICES)):
            ci.run("ui", core=True)
            selected = [x.split("/", 1)[1] for x in run.call_args.args[0] if x.startswith("-only-testing:")]
            self.assertEqual(selected, list(ci.UI_CORE))
            self.assertFalse(any("Avatar" in name for name in selected))

    def test_core_scope_rejects_mixed_or_non_ui_selection_before_io(self):
        for kwargs in [{"mode": "all"}, {"mode": "release"}, {"shard": 0}, {"batch": 0}]:
            with self.subTest(kwargs=kwargs), patch.object(ci.subprocess, "run") as run, patch.object(ci.subprocess, "check_output") as read:
                options = {"mode": "ui", "core": True, **kwargs}
                with self.assertRaises(ValueError):
                    ci.run(**options)
                run.assert_not_called()
                read.assert_not_called()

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
            notices = [line for line in output.getvalue().splitlines()
                       if line.startswith("::notice title=iOS UI environment::")]
            self.assertEqual(len(notices), expected)
            if expected:
                self.assertIn("%25", notices[0])
                self.assertNotIn("test-iphone", notices[0])


def result_fixture(**changes):
    result = {"result": "Passed", "totalTestCount": 5, "passedTests": 5, "failedTests": 0,
              "skippedTests": 0, "expectedFailures": 0, "testFailures": [],
              "devicesAndConfigurations": [{"device": {"deviceId": "do-not-publish-this-device"}}]}
    result.update(changes)
    return result


class CIResultTests(unittest.TestCase):
    def test_results_require_actual_execution_without_failures_or_skips_to_claim_all_passed(self):
        for changes, succeeded, expected in [({}, True, True), ({}, False, False),
                ({"totalTestCount": 0, "passedTests": 0}, True, False),
                ({"passedTests": 4, "skippedTests": 1}, True, False),
                ({"passedTests": 4, "expectedFailures": 1}, True, False),
                ({"result": "Failed", "passedTests": 4, "failedTests": 1}, False, False)]:
            with self.subTest(changes=changes, succeeded=succeeded):
                result = ci.normalized_test_results(result_fixture(**changes), succeeded)
                self.assertEqual(result["allReportedTestsPassed"], expected)
                self.assertEqual(result["xcodebuildSucceeded"], succeeded)
                self.assertNotIn("do-not-publish-this-device", json.dumps(result))

    def test_missing_invalid_or_negative_counts_and_unknown_schema_do_not_claim_results(self):
        for changes in [{"totalTestCount": None}, {"passedTests": True}, {"failedTests": -1},
                        {"result": "new-unsupported-state"}, {"testFailures": None},
                        {"testFailures": ["not-an-object"]},
                        {"testFailures": [{"testIdentifierString": "test", "failureText": 42}]}]:
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                ci.normalized_test_results(result_fixture(**changes), True)

    def test_failure_report_has_bounded_entries_and_text_without_extra_fields(self):
        failure = {"testIdentifierString": "T" * 1000, "failureText": "M" * 3000,
                   "privateExtraField": "never-publish"}
        result = ci.normalized_test_results(result_fixture(result="Failed", passedTests=0,
            failedTests=5, testFailures=[failure] * 30), False)
        self.assertEqual(len(result["failures"]), 20)
        self.assertEqual(result["omittedFailureEntries"], 10)
        self.assertEqual(len(result["failures"][0]["test"]), 512)
        self.assertEqual(len(result["failures"][0]["message"]), 1500)
        self.assertNotIn("never-publish", json.dumps(result))

    def test_reader_only_uses_exact_existing_bundle_and_has_bounded_collection(self):
        with tempfile.TemporaryDirectory() as directory:
            bundle = Path(directory) / "current.xcresult"
            (Path(directory) / "old-green.xcresult").mkdir()
            with patch.object(ci.subprocess, "check_output") as read:
                missing = ci.read_test_results(bundle, False)
                self.assertFalse(missing["available"])
                self.assertNotIn("passedTests", missing)
                read.assert_not_called()
            bundle.mkdir()
            with patch.object(ci.subprocess, "check_output", return_value=json.dumps(result_fixture()).encode()) as read:
                result = ci.read_test_results(bundle, True)
                self.assertTrue(result["allReportedTestsPassed"])
                self.assertEqual(read.call_args.args[0], ["xcrun", "xcresulttool", "get", "test-results",
                    "summary", "--path", str(bundle), "--compact"])
                self.assertEqual(read.call_args.kwargs["timeout"], 30)
            link = Path(directory) / "linked.xcresult"
            link.symlink_to(bundle, target_is_directory=True)
            with patch.object(ci.subprocess, "check_output") as read:
                self.assertFalse(ci.read_test_results(link, True)["available"])
                read.assert_not_called()

    def test_failed_or_malformed_summary_is_unavailable_without_a_fake_pass_count(self):
        with tempfile.TemporaryDirectory() as directory:
            bundle = Path(directory)
            for value in [b"not json", b"{}", b"x" * (2 * 1024 * 1024 + 1),
                          ci.subprocess.TimeoutExpired("xcresulttool", 30),
                          ci.subprocess.CalledProcessError(1, "xcresulttool"), OSError("missing tool")]:
                kwargs = {"side_effect": value} if isinstance(value, Exception) else {"return_value": value}
                with self.subTest(value=type(value).__name__), patch.object(ci.subprocess, "check_output", **kwargs):
                    result = ci.read_test_results(bundle, True)
                    self.assertFalse(result["available"])
                    self.assertEqual(result["reason"], "result-summary-unreadable")
                    self.assertNotIn("passedTests", result)
                    self.assertNotIn("allReportedTestsPassed", result)

    def test_annotations_and_markdown_cannot_execute_commands_from_failure_text(self):
        malicious = "bad%\n::notice::injected\r</pre><script>unexpected</script>```"
        data = result_fixture(result="Failed", passedTests=4, failedTests=1, testFailures=[
            {"testIdentifierString": "Tests/testFailure()", "failureText": malicious}])
        for module, expected in [("ci_ios", 0), ("__main__", 2)]:
            with tempfile.TemporaryDirectory() as directory:
                output = io.StringIO(); summary = Path(directory) / "summary.md"
                with patch.object(ci, "__name__", module), patch.dict(ci.os.environ, {"GITHUB_ACTIONS": "true"}), patch(
                        "sys.stdout", output), patch.object(ci, "read_test_results",
                        return_value=ci.normalized_test_results(data, False)):
                    result = ci.report_test_results(Path(directory), False, summary)
                commands = [line for line in output.getvalue().splitlines() if line.startswith("::")]
                self.assertEqual(len(commands), expected)
                self.assertNotIn("::notice::injected", commands)
                if expected:
                    notice = json.loads(commands[0].split("::", 2)[2].replace("%0A", "\n").replace(
                        "%0D", "\r").replace("%25", "%"))
                    self.assertEqual(notice["firstFailures"][0]["test"], "Tests/testFailure()")
                    self.assertEqual(notice["firstFailures"][0]["message"], malicious)
                    self.assertIn("%25%0A::notice::injected%0D", commands[1])
                    self.assertTrue(commands[1].startswith("::error title=iOS UI test failure::"))
                content = summary.read_text()
                self.assertNotIn("<script>", content)
                self.assertEqual(content.count("</pre>"), 1)
                self.assertFalse(result["allReportedTestsPassed"])

    def test_each_invocation_gets_a_new_bundle_without_reading_previous_results(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            ui = root / "EchoesUITests"; ui.mkdir()
            (ui / "All.swift").write_text("\n".join("class " + name + ": XCTestCase {}"
                for group in ci.UI_SHARDS for name in group))
            paths = []
            for _ in range(2):
                with patch.object(ci.subprocess, "run") as run, patch.object(
                        ci.subprocess, "check_output", return_value=json.dumps(DEVICES)) as read:
                    ci.run("ui", root=root, batch=0)
                    command = run.call_args.args[0]
                    paths.append(Path(command[command.index("-resultBundlePath") + 1]))
                    read.assert_called_once()  # simulator inventory; no absent/old xcresult is read
                paths[-1].mkdir()  # simulate an old completed bundle before the second invocation
            self.assertNotEqual(paths[0], paths[1])
            self.assertEqual(paths[0].parent, root / ".ci-deriveddata" / "Logs" / "Test")

    def test_reporting_cannot_mask_the_original_xcodebuild_failure_or_retry_tests(self):
        failure = ci.subprocess.CalledProcessError(65, ["xcodebuild", "test"])
        for report_failure in [False, True]:
            def execute(command, **kwargs):
                if command[0] == "xcodebuild":
                    bundle = Path(command[command.index("-resultBundlePath") + 1]); bundle.mkdir()
                    raise failure
            values = [json.dumps(DEVICES), b"malformed" if report_failure else json.dumps(
                result_fixture(result="Failed", passedTests=3, failedTests=2)).encode()]
            with self.subTest(report_failure=report_failure), tempfile.TemporaryDirectory() as directory, patch.object(
                    ci.subprocess, "run", side_effect=execute) as run, patch.object(
                    ci.subprocess, "check_output", side_effect=values), patch("sys.stdout", io.StringIO()):
                # An unwritable report destination is independent of the test failure.
                with self.assertRaises(ci.subprocess.CalledProcessError) as caught:
                    ci.run("ui", summary_path=Path(directory))
                self.assertIs(caught.exception, failure)
                self.assertEqual(run.call_count, 2)

    def test_report_write_error_does_not_change_successful_xcodebuild_outcome(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(
                ci.subprocess, "run") as run, patch.object(ci.subprocess, "check_output",
                return_value=json.dumps(DEVICES)), patch("sys.stdout", io.StringIO()):
            ci.run("ui", summary_path=Path(directory))
            self.assertEqual(run.call_count, 2)


if __name__ == "__main__":
    unittest.main()
