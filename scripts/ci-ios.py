"""Run Release and UI checks. Core CI and explicit full UI have separate scopes."""
from pathlib import Path
import argparse
import json
import os
import re
import subprocess
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
# Whole classes keep their real process-restart/Keychain scenarios together.
UI_SHARDS = (
    ("EchoesUITests", "GatewayStartupUITests", "GatewayCommunityUITests", "GatewayProfileUITests",
     "GatewayDeletionUITests", "GatewaySettingsUITests"),
    ("GatewayAvatarEditorUITests",),
    ("GatewayAvatarUITests", "PrivateSDKProbeUITests"),
    ("GatewayAvatarReviewUITests",),
    ("GatewayReportReviewUITests",),
    ("GatewayAvatarReportReviewUITests",),
    ("GatewayAvatarReportUITests",
     "GatewayReportJournalStorageUITests", "GatewayAvatarReportJournalStorageUITests",
     "GatewayAvatarReportReviewJournalStorageUITests"),
)
# Two hosts avoid the observed two-hour single-host cutoff without seven repeated builds.
# Keep whole classes, including their process restart and Keychain cases, on the same host.
UI_BATCHES = (
    tuple(name for group in UI_SHARDS[:3] for name in group),
    tuple(name for group in UI_SHARDS[3:] for name in group),
)
UI_CORE = UI_SHARDS[0] + ("PrivateSDKProbeUITests",)


def annotation_text(text):
    return text.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def normalized_test_results(data, xcodebuild_succeeded):
    """Publish only test counts/failures, never device identifiers or arbitrary bundle fields."""
    keys = ("totalTestCount", "passedTests", "failedTests", "skippedTests", "expectedFailures")
    if not isinstance(data, dict) or any(type(data.get(key)) is not int or data[key] < 0 for key in keys):
        raise ValueError("Invalid xcresult counts.")
    if data.get("result") not in ("Passed", "Failed", "Skipped", "Unknown"):
        raise ValueError("Invalid xcresult result.")
    failures = data.get("testFailures")
    if not isinstance(failures, list) or any(not isinstance(item, dict) for item in failures):
        raise ValueError("Invalid xcresult failures.")
    result = {key: data[key] for key in keys}
    result.update(available=True, result=data["result"], xcodebuildSucceeded=xcodebuild_succeeded)
    result["allReportedTestsPassed"] = (xcodebuild_succeeded and data["result"] == "Passed" and
        data["totalTestCount"] > 0 and data["passedTests"] == data["totalTestCount"] and
        not any(data[key] for key in ("failedTests", "skippedTests", "expectedFailures")) and not failures)
    result["failures"] = []
    for item in failures[:20]:
        identifier, message = item.get("testIdentifierString"), item.get("failureText")
        if not isinstance(identifier, str) or not isinstance(message, str):
            raise ValueError("Invalid xcresult failure text.")
        result["failures"].append({"test": identifier[:512], "message": message[:1500]})
    result["omittedFailureEntries"] = max(0, len(failures) - 20)
    return result


def read_test_results(bundle_path, xcodebuild_succeeded):
    """Read only this invocation's explicit bundle, with no glob/latest-result fallback."""
    if not bundle_path.is_dir() or bundle_path.is_symlink():
        return {"available": False, "reason": "result-bundle-missing",
                "xcodebuildSucceeded": xcodebuild_succeeded}
    try:
        output = subprocess.check_output([
            "xcrun", "xcresulttool", "get", "test-results", "summary", "--path", str(bundle_path),
            "--compact"], timeout=30, stderr=subprocess.PIPE)
        if len(output) > 2 * 1024 * 1024:
            raise ValueError("Oversized xcresult summary.")
        return normalized_test_results(json.loads(output), xcodebuild_succeeded)
    except (OSError, ValueError, subprocess.SubprocessError):
        # A build/runner failure may have no readable test summary. Do not invent a pass/count.
        return {"available": False, "reason": "result-summary-unreadable",
                "xcodebuildSucceeded": xcodebuild_succeeded}


def report_test_results(bundle_path, xcodebuild_succeeded, summary_path=None):
    """Reporting is best effort; its failure must never replace the actual build/test outcome."""
    try:
        result = read_test_results(bundle_path, xcodebuild_succeeded)
        payload = json.dumps(result, ensure_ascii=True)
        print("UI test results: " + payload, flush=True)
        if __name__ == "__main__" and os.environ.get("GITHUB_ACTIONS") == "true":
            notice = {key: value for key, value in result.items() if key != "failures"}
            # Keep the first failures in a notice too: earlier Xcode matcher errors may
            # exhaust GitHub's per-step error-annotation allowance before this report runs.
            notice["firstFailures"] = [{"test": item["test"], "message": item["message"][:500]}
                                       for item in result.get("failures", [])[:3]]
            print("::notice title=iOS UI results::" + annotation_text(json.dumps(notice)), flush=True)
            for failure in result.get("failures", []):
                print("::error title=iOS UI test failure::" + annotation_text(
                    failure["test"] + ": " + failure["message"]), flush=True)
        if summary_path:
            # JSON escaping keeps untrusted test output from injecting Markdown/HTML blocks.
            with Path(summary_path).open("a") as summary:
                summary.write("\n### iOS UI test results\n\n<pre>" +
                              payload.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;") +
                              "</pre>\n")
        return result
    except Exception:
        try:
            print("UI result reporting unavailable; original xcodebuild outcome is preserved.", flush=True)
        except OSError:
            pass
        return {"available": False, "reason": "result-report-failed",
                "xcodebuildSucceeded": xcodebuild_succeeded}


def validate_shards(root=ROOT, shards=UI_SHARDS):
    """A new, removed or duplicate class must never silently reduce CI coverage."""
    classes = []
    for path in sorted((root / "EchoesUITests").glob("*.swift")):
        source = path.read_text()
        classes.extend(re.findall(r"\bclass\s+(\w+)\s*:\s*XCTestCase\b", source))
    assigned = [name for group in shards for name in group]
    if (not classes or len(classes) != len(set(classes)) or
            len(assigned) != len(set(assigned)) or set(classes) != set(assigned) or
            any(not group for group in shards)):
        raise ValueError("UI shards must include every XCTestCase class exactly once.")


def select_simulator(devices):
    candidates = []
    for runtime, entries in devices["devices"].items():
        version = re.search(r"iOS-(\d+)-(\d+)", runtime)
        if not version or tuple(map(int, version.groups())) < (26, 1):
            continue
        candidates.extend(device for device in entries
                          if device["isAvailable"] and "iPhone" in device["name"])
    if not candidates:
        raise ValueError("An iOS 26.1+ iPhone Simulator runtime is required.")
    return next((item for item in candidates if item["state"] == "Booted"), candidates[0])


def run(mode="all", shard=None, root=ROOT, summary_path=None, batch=None, core=False):
    if type(core) is not bool or core and (mode != "ui" or shard is not None or batch is not None):
        raise ValueError("Core UI scope requires UI mode without a shard or batch.")
    if mode not in ("all", "release", "ui") or (shard is not None and
            (mode != "ui" or isinstance(shard, bool) or not isinstance(shard, int) or
             not 0 <= shard < len(UI_SHARDS))):
        raise ValueError(f"A shard is valid only for UI mode and must be between 0 and {len(UI_SHARDS) - 1}.")
    if batch is not None and (mode != "ui" or shard is not None or isinstance(batch, bool) or
                              not isinstance(batch, int) or not 0 <= batch < len(UI_BATCHES)):
        raise ValueError(f"A batch requires UI mode, no shard, and an index from 0 to {len(UI_BATCHES) - 1}.")
    if mode != "release":
        validate_shards(root, UI_BATCHES if batch is not None else UI_SHARDS)
    base = ["xcodebuild", "-project", str(root / "Echoes.xcodeproj"), "-scheme", "Echoes",
            "-derivedDataPath", str(root / ".ci-deriveddata"),
            "COMPILATION_CACHE_ENABLE_CACHING=NO"]
    if mode in ("all", "release"):
        # Release never boots, discovers or depends on a Simulator.
        subprocess.run(base + ["CODE_SIGNING_ALLOWED=NO", "-configuration", "Release", "-destination",
                              "generic/platform=iOS", "build"], check=True)
    if mode in ("all", "ui"):
        devices = json.loads(subprocess.check_output(
            ["xcrun", "simctl", "list", "devices", "available", "-j"]))
        device = select_simulator(devices)
        runtime = next(name for name, entries in devices["devices"].items()
                       if any(item["udid"] == device["udid"] for item in entries))
        environment = json.dumps({"simulator": device["name"], "runtime": runtime, "shard": shard, "batch": batch,
                                  "scope": "core" if core else "full"})
        print("UI environment: " + environment, flush=True)
        if __name__ == "__main__" and os.environ.get("GITHUB_ACTIONS") == "true":
            # Public annotations remain readable when full logs/job summaries require sign-in.
            message = annotation_text(environment)
            print("::notice title=iOS UI environment::" + message, flush=True)
        if summary_path:
            try:
                with Path(summary_path).open("a") as summary:
                    summary.write("\n### iOS UI environment\n\n```json\n" + environment + "\n```\n")
            except OSError:
                print("UI environment summary could not be written; continuing checks.", flush=True)
        if device["state"] != "Booted":
            subprocess.run(["xcrun", "simctl", "boot", device["udid"]], check=True, timeout=60)
        # A hosted ARM runner in CI151 remained in "Waiting on System App" past five minutes.
        # Give initial system startup its own bounded window; do not retry boot or relax test limits.
        subprocess.run(["xcrun", "simctl", "bootstatus", device["udid"], "-b"], check=True, timeout=600)
        classes = UI_CORE if core else UI_BATCHES[batch] if batch is not None else UI_SHARDS[shard] if shard is not None else None
        selected = [] if classes is None else ["-only-testing:EchoesUITests/" + name for name in classes]
        print("UI selection: " + (", ".join(classes) if classes is not None else "all"), flush=True)
        # Simulator Keychain requires app entitlements. Ad-hoc signing needs no Apple certificate/profile.
        # A unique, explicit path prevents a failed build from publishing an older green bundle.
        result_parent = root / ".ci-deriveddata" / "Logs" / "Test"
        result_parent.mkdir(parents=True, exist_ok=True)
        result_bundle = result_parent / ("ui-" + uuid.uuid4().hex + ".xcresult")
        succeeded = False
        try:
            subprocess.run(base + ["CODE_SIGNING_ALLOWED=YES", "CODE_SIGN_IDENTITY=-",
                              # UI fixtures never inherit the real Development recipient. The
                              # ordinary Debug app keeps its own explicit bundled configuration.
                              "INFOPLIST_FILE=" + str(root / "Configuration" / "Echoes-UI-Tests-Info.plist"),
                              "-configuration", "Debug", "-destination",
                              "platform=iOS Simulator,id=" + device["udid"],
                              "-destination-timeout", "60", "-parallel-testing-enabled", "NO",
                              "-test-timeouts-enabled", "YES",
                              # Keep XCTest failures, activities and screenshots in xcresult;
                              # omit the separate system-wide sysdiagnose collection, which can
                              # block for minutes after every selected test has already finished.
                              "-collect-test-diagnostics", "never",
                              # Ordinary cases keep 180s. Explicit long accessibility
                              # journeys request 240s in their XCTest setUp.
                              "-default-test-execution-time-allowance", "180",
                              "-maximum-test-execution-time-allowance", "240",
                              "-resultBundlePath", str(result_bundle)] + selected + ["test"], check=True)
            succeeded = True
        finally:
            report_test_results(result_bundle, succeeded, summary_path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=("all", "release", "ui"), default="all")
    selection = parser.add_mutually_exclusive_group()
    selection.add_argument("--shard", type=int, choices=range(len(UI_SHARDS)))
    selection.add_argument("--batch", type=int, choices=range(len(UI_BATCHES)))
    selection.add_argument("--core", action="store_true", help="Authentication, nickname, map, chat, settings and deletion UI only.")
    args = parser.parse_args()
    if args.shard is not None and args.mode != "ui":
        parser.error("--shard requires --mode ui")
    if args.batch is not None and args.mode != "ui":
        parser.error("--batch requires --mode ui")
    if args.core and args.mode != "ui":
        parser.error("--core requires --mode ui")
    started = time.monotonic()
    try:
        run(args.mode, args.shard, summary_path=os.environ.get("GITHUB_STEP_SUMMARY"), batch=args.batch, core=args.core)
    finally:
        print(f"CI iOS mode={args.mode} shard={args.shard} batch={args.batch} core={args.core}: {time.monotonic() - started:.1f}s", flush=True)


if __name__ == "__main__":
    main()
