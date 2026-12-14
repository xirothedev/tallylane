# Web feature preview QA

December 14, 2026. Tested the static export in Chrome on macOS at `http://127.0.0.1:4319`. The two pages show sample data and require no account. Both returned `noindex, nofollow` in the exported HTML.

| Route | Control or state | Observed result | Evidence | Viewport width |
| --- | --- | --- | --- | --- |
| `/` | Landing and navigation | The video sits below the introduction. The Features link stays visible and the page fits without horizontal scrolling. | Layout assertions and screenshots at 390 and 1280 px | 320, 390, 768, 1024, 1280, 1440 px |
| `/#video-demo` | Watch video and native player | The link focuses the video region. The poster is visible before playback. Space plays and pauses the 74.5-second video at normal volume, and the Vietnamese track exposes caption cues. | No MP4 request before play, then HTTP 206 for MP4 and HTTP 200 for WebVTT | 1280 px |
| `/features` | Feature cards | Six cards form three equal pairs on wider screens and stack in a single column on narrow screens. | Layout assertions and screenshots at 390 and 1280 px | 320, 390, 768, 1024, 1280, 1440 px |
| `/features` | Six motion controls | Each illustration plays when it enters view. Space stops it and Enter plays it again. Scrolling away stops playback. | GIF decoded and visible after play, still visible after stop, no unexpected console errors or HTTP failures | 1280 px |
| `/features` | Reduce Motion | The page displays stills without any automatic GIF requests. A reader can play or stop an illustration explicitly. | Chrome preference emulation and recorded requests | 390 px |
| `/features` | GIF loading, error, and retry | The still remains visible while the GIF loads. A forced failure leaves the still visible and announces a retry message. Retrying successfully plays the GIF. | Playwright request hold and forced HTTP 503, followed by a successful decode | 390 px |
| `/features` → `/#video-demo` | Return to demo | The Features header opens the homepage at the video anchor. | Browser URL assertion | 1280 px |
| `/`, `/features`, and `/wrong-route-for-qa` | JavaScript disabled | The native player and six stills are present. The preview server returns HTTP 404 for an unknown path. | Static HTML assertions and HTTP status | 390 px |

The static build, lint, typecheck, and six unit tests passed. The six feature GIFs are 576 × 432 and total about 1.2 MiB. The downloadable 1080p MP4 contains the same AAC stream as the 4K master. The preview serves the soundtrack only inside the MP4.

Lighthouse mobile emulation scored both routes 82/100 for performance and 100/100 for accessibility and best practices. The simulated largest contentful paint was 4.9 s on `/` and 4.8 s on `/features`. The crawlability audit identified the preview's intentional `noindex` setting.

The browser pass covered Chrome viewport emulation and used footage from the existing simulator demo. Safari, a physical iPhone or iPad browser, and production hosting were outside this pass.

## Homepage hero redesign

The split layout separated the supporting copy and primary action from the headline. The full-width player and its inactive controls drew attention early. The [Acctual reference](../research/acctual-reference/effects.md#persistent-navigation-and-product-layers) informed the centered hierarchy and edge placement. The revised opening uses one centered reading order, a narrower video frame, an explicit play button, and two original decorative photos. The receipt and pencil refer to capture, and the cardholder and coins refer to everyday spending.

| Route | Control or state | Observed result | Evidence | Viewport width |
| --- | --- | --- | --- | --- |
| `/` | Hero and side items | The copy and video stay centered with no horizontal overflow. Both photos load from 1100 px. Narrower screens issue no requests for either asset. | Live geometry, resource assertions, and screenshots | 320, 375, 390, 480, 768, 1024, 1099, 1100, 1280, 1440, 1920 px |
| `/#du-bao-mau` | Forecast link and evidence | Enter on the hero action focuses the forecast. The evidence disclosure opens and closes by keyboard. | Focus and disclosure assertions | 1440 px |
| `/#video-demo` | Video link and play button | The link focuses the figure. Tab reaches the play button. Space starts playback, hands focus to native controls, and can pause the video. The Vietnamese caption file loads and exposes cues. | Playwright trace, HTTP 206 for MP4, HTTP 200 for WebVTT | 1440 px |
| `/` | Failed video and Reduced Motion | A forced MP4 failure announces the error and leaves the download action visible. Reduced Motion disables the smooth anchor scroll. | Forced HTTP 503 and computed style | 390 px |
| `/` | JavaScript disabled | The browser's native video controls and download action are present. | Browser session with JavaScript disabled | 390 px |
| `/features` → `/#video-demo` | Shared navigation | The Features page retains six illustrations, and its video link returns to the redesigned hero's video. | Route and card assertions, no unexpected console or response errors in the normal flow | 1440 px |

The final static build, lint, typecheck, and six unit tests passed. The two WebP photos add 121,014 bytes when requested. The Lighthouse mobile rerun scored 82/100 for performance and 100/100 for accessibility and best practices. Simulated largest contentful paint was 4.9 seconds and cumulative layout shift was 0.003. The hero verification used Chrome on macOS.

## Forecast layout and motion

The forecast's total now has its own row sized to the card. The evidence disclosure spans the card and explains each of the five expenses, including why the missing amount is excluded. The iPhone capture carries its description in alt text. The standalone preview badges and redundant caption beside the MP4 download were removed.

| Route | Control or state | Observed result | Evidence | Viewport width |
| --- | --- | --- | --- | --- |
| `/#du-bao-mau` | Forecast layout | The total stays within its card and above the breakdown. Expense labels, states, and amounts fit without overlap. | Layout and text geometry assertions, screenshots at 390, 800, and 1440 px | 320, 375, 390, 480, 640, 768, 799, 800, 1024, 1099, 1100, 1280, 1440, 1920 px |
| `/#du-bao-mau` | Forecast evidence | The forecast link focuses the card. Tab reaches the disclosure. Space and Enter open and close the five explanations, and keyboard focus stays on the control. | Playwright focus assertions and expanded screenshots at 390 and 1440 px | 390 and 1440 px |
| `/` | Count and scroll reveals | The visual count reaches the exact forecast total. Nine homepage elements reveal once. Revisiting the forecast by scrolling does not replay the count or reveal. | Number mutations and intercepted animation invocations | 390 px |
| `/` | Reduced Motion | The exact total is shown from first render, with no count changes or reveal animations when the target enters view. | Browser preference emulation | 390 px |
| `/` and `/features` | Copy and media | The standalone preview badges and extra captions are absent. The photograph retains its alt text, the six feature cards remain reachable, and the homepage MP4 plays on demand. | Text and alt assertions, navigation, and HTTP 206 for the MP4 | 390 and 1440 px |
| `/` | JavaScript disabled | The correct forecast total, native evidence disclosure, and native video controls are available. | Browser session with JavaScript disabled | 390 px |

The static build, lint, typecheck, and six unit tests passed. This pass used Chrome on macOS.
