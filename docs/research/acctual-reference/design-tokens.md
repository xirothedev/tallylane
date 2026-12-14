# Web design tokens

The Tallylane landing applies Acctual's measured editorial scale and control geometry to a separate composition. The hero places Vietnamese copy beside a forecast on a periwinkle paper photograph. The [implemented tokens](../../../apps/web/src/app/tokens.css) are the source of truth for the web app.

| Token family | Acctual observation | Tallylane application |
| --- | --- | --- |
| Responsive layout | Main variants at 800 and 1100 px, content at 1024 px, navigation capped at 1072 px | The same layout boundaries and max widths. A single-column hero becomes an editorial split grid at 800 px. |
| Display typography | 40/48, 56/64, and 64/72 px. Weight 600 and tracking −0.03 em. | The measured display settings. Inter Variable is bundled for consistent Vietnamese and Latin glyphs. |
| Supporting typography | 14 px interface text and 16 px body text. Secondary feature titles measure 24/32 px. | Shared 12/16, 14/20, 16/24, and 24/32 text pairs with weights 400 to 600. |
| Space | 16–24 px outer gutters and 48–64 px spacing between major groups | The same gutters and section spacing, plus a 4 px base spacing scale for controls and the forecast sheet. |
| Color | Off-white canvas, ink text, dark primary actions, and blue accents | Neutral canvas and actions, accessible secondary text, and a Tallylane blue accent for focus and forecast states. A warm pending state gives unknown values their own visual treatment. |
| Shape and depth | 24 px navigation rounding, pill buttons, fine borders, and a short button shadow | 24 px image stage, 12 px paper sheet, 8 px support shapes, pill controls, a short pressable button shadow, and one forecast shadow over the photograph. |
| Interaction | Controls change state without replacing the page; FAQ opens in normal flow; Reduced Motion is recognized | Native disclosures with a 150 ms control transition and 220 ms reveal. Reduced Motion sets both durations to zero and disables smooth scrolling. |

The 40 px/s proof-strip measurement remains documented in the [motion study](effects.md). Other route families have their own boundaries in the [responsive source matrix](responsive-source.md).

The first token pass used an ImageGen studio photograph with periwinkle paper, graph-paper corners, and a translucent ruler under soft daylight. The current hero uses a [native Tallylane capture](../../../apps/web/README.md#product-media) and the landing still bundles Inter with the [OFL notice](../../../apps/web/public/fonts/OFL-Inter.txt).

<details>
<summary>ImageGen prompt</summary>

Original photograph for Tallylane, a Vietnamese personal spending planning web landing. Portrait 4:5 studio editorial still life, very close macro crop of a muted pale periwinkle recycled-paper desktop, sheets of textured warm white graph paper and a translucent blue acrylic ruler partially visible only at the edges, a thin soft diagonal cast shadow from afternoon window light. Broad calm uninterrupted matte blue gray paper in the center reserved for an overlaid white forecast card. The photograph is a subtle stage for product UI, contemporary premium stationery, realistic fibers and natural tonal variation, cinematic soft daylight, understated rather than whimsical. No desk objects in the center. No words, letters, digits, logos, people, bills with text, interface, calculator, device, UI mockup or labels.

</details>
