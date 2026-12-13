#!/usr/bin/env python3
"""Build the unsigned MB Bank template from 6pm's Apache-2.0 reference workflow."""

import argparse
import plistlib
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
UPSTREAM = ROOT / "references/6pm/tools/scripts/bank-alert-shortcut/template.plist"
PROJECT = ROOT / "apps/ios/Tallylane.xcodeproj/project.pbxproj"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    output = parser.parse_args().output
    project = PROJECT.read_text()
    bundle = re.search(r"PRODUCT_BUNDLE_IDENTIFIER = (dev\.xirothedev\.tallylane);", project)[1]
    team = re.search(r"DEVELOPMENT_TEAM = ([A-Z0-9]+);", project)[1]
    shortcut = plistlib.loads(UPSTREAM.read_bytes())
    action, = shortcut["WFWorkflowActions"]
    trigger, = shortcut["WFWorkflowTriggers"]
    if (
        action["WFWorkflowActionIdentifier"] != "ai.sixpm.app.CatchBankAlertIntent"
        or trigger["WFTriggerIdentifier"] != "WFNotificationTrigger"
        or shortcut["WFWorkflowImportQuestions"]
    ):
        parser.error("The reference workflow changed. Review its action and trigger before adapting it.")

    fields = action["WFWorkflowActionParameters"]
    action["WFWorkflowActionIdentifier"] = bundle + ".IngestNotificationIntent"
    fields["AppIntentDescriptor"].update(
        AppIntentIdentifier="IngestNotificationIntent",
        BundleIdentifier=bundle,
        Name="Tallylane",
        TeamIdentifier=team,
    )
    for original, parameter in {"app": "appName", "alertTitle": "title", "date": "receivedAt"}.items():
        fields[parameter] = fields.pop(original)
    trigger["WFTriggerSerializedParameters"]["SelectedApps"] = [
        {"BundleIdentifier": "com.mbmobile", "Name": "MB Bank", "TeamIdentifier": "HR8KMXWN6N"}
    ]
    output.write_bytes(plistlib.dumps(shortcut, fmt=plistlib.FMT_BINARY))


if __name__ == "__main__":
    main()
