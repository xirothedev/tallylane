# Acctual layout and motion inspection

Observed in Chromium on 2026-12-14. Measurements use CSS px. The local evidence package contains viewport screenshots, two clips, and `effects/computed-styles.json` with scoped DOM shape, computed styles, and Web Animations API readings. This page gives the corresponding implementation notes for a distinct Tallylane design. [Reference site](https://www.acctual.com/)

## Persistent navigation and product layers

[V] The home navigation has an announcement strip from the top of the viewport to 32 px, followed by a 48 px navigation row. The row's position stayed at y=32 throughout the recorded scroll samples. Its lower corners measured 24 px. The row has 16 px outer margins at the compact widths. At 1440 px viewport width its measured width was 1034 px. The phone version shows a logo and menu toggle. Opening it exposed a vertically stacked link list and two actions. [Reference site](https://www.acctual.com/)

[V] Hero type measured 40/48, 56/64, and 64/72 px for font size and line height at 390, 900, and 1440 px respectively. The observed tracking was about −0.03 em and the desktop content group was capped at 1024 px. The composition separates the content group from absolute-positioned images and clipped product layers. One tilted layer held about 11 degrees of rotation throughout the sampled scroll points. The desktop clip records how the layers enter and leave the viewport as the page scrolls. [Reference site](https://www.acctual.com/)

## Continuous proof strip

[V] The visible track is a flex list of repeated visual items with a 64 px gap. A mask on the viewport fades its left and right edges. The runtime Web Animations effect reported a linear infinite translation from 0 to −1863 px over 46,575 ms at 390 and 900 px. At 1440 px it reported −3726 px over 93,150 ms. Both correspond to 40 CSS px/s. The browser reported 18 or 27 list children depending on width. At 390 px, after reloading with Reduced Motion enabled and scrolling to the strip, the browser reported zero active list animations. [Reference site](https://www.acctual.com/)

The minimal element hierarchy observed is a clipped viewport containing a list of repeated image items. The following markup names the roles of those layers and omits the site's content and attributes.

```html
<div class="proof-viewport">
  <ul class="proof-track">
    <li><img src="own-visual.webp" alt="Descriptive text"></li>
    <li aria-hidden="true"><img src="own-visual.webp" alt=""></li>
  </ul>
</div>
```

Two measured CSS declarations capture the masking and spacing techniques.

```css
.proof-viewport {
  mask-image: linear-gradient(to right, transparent 5%, black 50%, black 50%, transparent 95%);
}

.proof-track {
  display: flex;
  gap: 64px;
}
```

[I] If Tallylane needs a moving sequence, measure one repeat group and derive animation duration from its measured span. Keep a single accessible group and hide repeated presentation copies from assistive technology. Make the same information available in a stationary layout with Reduced Motion. The first landing can establish confidence through Tallylane's synthetic product preview even when there are no approved proof items to display.

## Interactive product preview and FAQ

[V] The reference places a small interactive payment control inside a larger staged illustration. The selector contains three focusable controls, each with a label and an icon. The controls are rendered from focusable divs. The mobile clip captures taps while the graphic is on screen. The structural capture records the control grouping and its computed geometry. Tallylane can use native buttons and make selected state programmatically available when using the pattern to switch between synthetic app views. [Reference site](https://www.acctual.com/)

[V] The first FAQ row changes between distinct closed and open variants. The focusable control's measured height changed from 25 px to 260 px on the recorded phone viewport with the answer visible, then returned to 25 px. The open state moved the neighboring rows down. The mobile clip and stills record the result. [I] A Tallylane disclosure can use native `details` and `summary` with a visible focus style. Keep the text in normal flow and avoid coupling access to the disclosure text to the animation. [Reference site](https://www.acctual.com/)

## Visual evidence index

| Folder | Evidence |
| --- | --- |
| `responsive/home/` | 11 homepage viewport captures and three full-page captures |
| `responsive/templates/` | 152 viewport captures on 17 representative public routes with adjacent breakpoint widths and measurements |
| `responsive/source-rules.ndjson` | Detected viewport media-query conditions for 89 distinct public responses |
| `motion/` | Desktop scroll study and mobile menu, payment demonstration, and FAQ interaction study |
| `effects/` | Computed DOM and CSS evidence and stills of interactive states |
| `app/` | Cropped onboarding form captures and 21 viewport measurements |

The desktop clip is trimmed from the longer viewport capture. The mobile clip combines the documented menu-open and subsequent interaction portions and crops the blank space outside the emulated viewport. Viewport metrics record CSS dimensions and device pixel ratio. Coordinate differences of up to a scrollbar width can occur between capture contexts.
