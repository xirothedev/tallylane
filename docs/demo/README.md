# Tallylane product demo

[Watch the 4K demo](tallylane-product-demo.mp4) · [Open the 4K poster](tallylane-product-demo-poster.webp) · [Edit the timeline](timeline.json)

The Vietnamese demo runs for 74.50 seconds at 3840 × 2160 and 30 fps. It uses a white canvas from the opening to the end card. The iPhone frame overlaps the lower-left edge of the landscape iPad. Both devices switch from dark to light at 00:38.47 on the cut into draft revision.

## Package

- [Renderer](render.py) composites the native recordings and stills according to [timeline.json](timeline.json). The timeline contains the chapter copy, source trims, and duration of each paired take.
- [iPhone captures](assets/captures/iphone) and [iPad captures](assets/captures/ipad) contain the exact MP4 and PNG inputs used by the edit. The phone sources are 1206 × 2622. The landscape tablet sources are 2420 × 1668 after display rotation.
- The finished MP4 embeds *Product Launch* by Viacheslav Starostin. A locally downloaded source track can be placed at `assets/product-launch.mp3`. [Original track](https://pixabay.com/music/percussion-product-product-launch-630803/) · [Pixabay Content License](https://pixabay.com/service/license-summary/)
- [Tallylane icon](assets/tallylane-icon.png) is the opening and end-card mark. [Synthetic receipt](assets/receipt-qa.png) is the photo selected during the recording.
- The demo uses Tallylane recordings with the iPhone at the reference scale and a landscape iPad in the rear device position. [OpenDesign layout reference](https://open-design.ai/templates/apple-across-devices-motion-design/?od_from=one_tap&od_source=landing)

## Rebuild the demo

Use macOS with the system Avenir Next font and FFmpeg with `libx264` and AAC support. The packaged build was verified with Python 3.15.3, Pillow 13.0.0, and FFmpeg 9.1. From the repository root, create a local Python environment and install [requirements.txt](requirements.txt).

```sh
DEMO_VENV="${TMPDIR:-/tmp}/tallylane-demo-venv"
python3 -m venv "$DEMO_VENV"
"$DEMO_VENV/bin/python" -m pip install -r docs/demo/requirements.txt
"$DEMO_VENV/bin/python" docs/demo/render.py
```

The renderer writes `tallylane-product-demo.mp4` and `tallylane-product-demo-poster.webp` in this directory. To verify a rebuild in a separate location, pass `--output-dir /tmp/tallylane-demo-review`. Use `--poster-only` to regenerate only the cover. The renderer uses the native footage and copies the embedded audio stream from the checked-in MP4 when the optional local MP3 is absent. Keep the MP4 in place when rebuilding from a fresh checkout.

## Record new takes from QA

1. Boot a QA iPhone and an iPad with the iOS 27.2 runtime. Put the iPad in landscape left. Build once using `Tools/ios.sh build --device "<QA iPhone name>"` from the repository root and install the Debug simulator app on both devices.
2. Launch in Vietnamese with a fresh synthetic ledger on each device. Use sample data and import [the synthetic receipt](assets/receipt-qa.png) into the QA photo library. Keep the ledger session alive across both the save and reopen stages of a transaction draft.
3. Capture the opening through Agent draft creation with both devices in Dark Mode. Switch both to Light Mode before recording the revision stage. Keep the Agent session open through the appearance change to retain the generated draft.
4. Record one chapter at a time and check the destination after each tap. Tap a Search result from Search itself. For the rent Automation, confirm approval, run the sample, and check that its Inbox result shows the three source transactions. Hold each completed state long enough to read it.
5. Review the take before assigning it to the timeline. Trim launches, model waits, or recording retries between stable states. Keep the original Simulator screen dimensions and orientation metadata. When replacing a take, update its trim on each device and check that the paired actions land on the same beat.

These commands target a booted QA simulator selected by UUID. Start recording in one terminal and stop it with Control-C after the action. Replace the input and output paths with the desired take locations.

```sh
xcrun simctl list devices booted
DEMO_SIM="<QA simulator UUID>"
DEMO_APP="DerivedData/iPhone/Build/Products/Debug-iphonesimulator/Tallylane.app"
xcrun simctl install "$DEMO_SIM" "$DEMO_APP"
xcrun simctl ui "$DEMO_SIM" appearance dark
xcrun simctl status_bar "$DEMO_SIM" override --time '09:41' --batteryState unplugged --batteryLevel 100
xcrun simctl addmedia "$DEMO_SIM" docs/demo/assets/receipt-qa.png
xcrun simctl launch "$DEMO_SIM" dev.xirothedev.tallylane \
  -prototype-durable-ledger "$(uuidgen)" -AppleLanguages '(vi)' -AppleLocale vi_VN
xcrun simctl io "$DEMO_SIM" recordVideo --codec=h264 /tmp/tallylane-qa-take.mp4
xcrun simctl io "$DEMO_SIM" screenshot /tmp/tallylane-qa-still.png
```

For the second appearance, run `xcrun simctl ui "$DEMO_SIM" appearance light`. After recording, clear the clock with `xcrun simctl status_bar "$DEMO_SIM" clear`.

## Edit and check the timeline

`start` is a chapter's time on the finished timeline in seconds. In each device's take list, `in` and `out` mark the source interval and `duration` sets its length in the edit. Stills use `duration` alone. `appearance` records the appearance baked into the footage.

The soundtrack's transient spacing is about 0.40 seconds, or 150 BPM with a 75 BPM half-time pulse. The phrase cues used in the edit fall near 00:03.26, 00:32.06, and 01:10.46. The renderer rounds chapter markers to the nearest frame at 30 fps and uses the full track at its original speed.

| Time | Paired action |
| --- | --- |
| 00:00 | Show Transactions |
| 00:03 | Pick the synthetic receipt and inspect its recognized amount |
| 00:09 | Save a 48,200 VND draft, reopen it from Work, classify it, and confirm |
| 00:16 | Search for rent and open the October transaction from the results |
| 00:22 | Open an Inbox item and expand its sources |
| 00:25 | Create a Task and mark it done |
| 00:32 | Ask Agent to draft a weekly grocery review |
| 00:38 | Edit the draft title and request an Agent revision |
| 00:44 | Set the weekly cadence and review the allowed scope of the rent Automation |
| 00:51 | Approve the rent Automation and run it on sample data |
| 00:57 | Open its result in Inbox and expand the three source transactions |
| 01:02 | Open Shortcuts setup and run the MB Bank sample |
| 01:07 | Compare Search on iPhone and iPad |
| 01:10 | Show the Tallylane end card |

Check the final stream and decode the entire file.

```sh
ffprobe -v error -show_streams -show_format docs/demo/tallylane-product-demo.mp4
ffmpeg -v error -xerror -i docs/demo/tallylane-product-demo.mp4 -f null -
```

Inspect the opening, the appearance switch, the Automation result, and the end card. Confirm that the background stays white, results remain readable, and each route advances once per action. The final MP4 should contain 2,235 video frames at 30 fps and 74.50 seconds of stereo audio.

## QA evidence

- [V] The iOS Debug simulator build completed with Xcode 27.2. `testSuggestedTaskCanBeAcceptedAndCompleted`, `testInboxSourcesAndMockApproval`, and `testMockRunAndEditingRequireRenewedApproval` passed on the iPhone simulator. [Test report excerpt](test-summary.txt) · [Test source](../../apps/ios/TallylaneUITests/PrototypeFlowTests.swift)
- [V] The iPhone and iPad captures show the updated Task state, Automation approval, and sample result. The exported white-background cut decoded end to end with the paired appearance switch at 00:38.47.
- [V] A rebuild with the local MP3 matched both retained files byte for byte. A rebuild with the checked-in MP4 as the audio source matched the poster byte for byte and reproduced both encoded streams with identical SHA-256 checksums.
- [S] The paired streams were recorded in separate Simulator sessions. The ledger, receipt, rent Automation run, and bank sample use synthetic data.
- [U] Physical-device behavior, spoken VoiceOver output, background Automation execution, and live bank delivery are outside the demonstrated scope.
