# Responsive layout test matrix

The v0.3.5 layout uses the current viewport size to switch navigation columns and stack compact action rows. The following are suggested manual test sizes, not completed device tests:

| Screen size | Orientation | Expected layout |
|---|---|---|
| 320 × 640 | Portrait | 2 navigation columns; stacked overview and action rows |
| 360 × 800 | Portrait | 2 navigation columns; stacked overview and action rows |
| 412 × 915 | Portrait | 2 navigation columns; stacked overview and action rows |
| 800 × 360 | Landscape | 3 navigation columns; compact/stacked layout |
| 915 × 412 | Landscape | 5 navigation columns when viewport width reaches the wide breakpoint; landscape overview where applicable |
| 1280 × 800 | Tablet landscape | 5 navigation columns; two-column overview |

Also test Android display-size and font-size settings, the soft keyboard while editing, rotation while a tab is open, and scrolling on shorter screens. No physical-device rendering test was available during this source update.
