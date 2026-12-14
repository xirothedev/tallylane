# Web design tokens

The Tallylane landing applies Acctual's measured editorial scale and control geometry to a separate composition. The hero centers the Vietnamese heading and product video, with original still-life cutouts along the desktop edges. The [implemented tokens](../../../apps/web/src/app/tokens.css) are the source of truth for the web app.

| Token family | Acctual observation | Tallylane application |
| --- | --- | --- |
| Responsive layout | Main variants at 800 and 1100 px, content at 1024 px, navigation capped at 1072 px | The forecast and iPhone illustration sit side by side from 800 px. Decorative hero assets load from 1100 px. |
| Display typography | 40/48, 56/64, and 64/72 px. Weight 600 and tracking −0.03 em. | The display styles use responsive sizing and tighter tracking. Inter Variable is bundled for Vietnamese and Latin glyphs. |
| Supporting typography | 14 px interface text and 16 px body text. Secondary feature titles measure 24/32 px. | Shared 12/16, 14/20, 16/24, and 24/32 text pairs with weights 400 to 600. |
| Space | 16–24 px outer gutters and 48–64 px spacing between major groups | The same gutters and section spacing, plus a 4 px base spacing scale for controls and the forecast sheet. |
| Color | Off-white canvas, ink text, dark primary actions, and blue accents | Neutral canvas and actions, accessible secondary text, and a Tallylane blue accent for focus and forecast states. A warm pending state gives unknown values their own visual treatment. |
| Shape and depth | 24 px navigation rounding, pill buttons, fine borders, and a short button shadow | 24 px image stage, 12 px paper sheet, 8 px support shapes, pill controls, a short pressable button shadow, and a subtle shadow under the product video. |
| Interaction | Controls change state without replacing the page; FAQ opens in normal flow; Reduced Motion is recognized | Native disclosures use short transitions. A forecast count and brief section reveals run once on first view. Reduced Motion disables these effects and smooth scrolling. |

The 40 px/s proof-strip measurement remains documented in the [motion study](effects.md). Other route families have their own boundaries in the [responsive source matrix](responsive-source.md).

See [product media](../../../apps/web/README.md#product-media) for the current hero assets and the [Inter OFL notice](../../../apps/web/public/fonts/OFL-Inter.txt) for the font license.
