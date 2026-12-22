# Contrast Measurement Report (after)

Method: WCAG 2.1 contrast ratio against the **worst (lowest-contrast) pixel** inside each visible text/icon bounding box on a paired background-only PNG rendered at 390x844 (2x DPR).

- Total items measured: **203**
- Passed: **193**
- Failed: **10**
- Lowest ratio: **1.33:1** on `HOME` (light) — `1` (`#FFFFFFFF` on `#FED9B9`, threshold `4.5:1`)

| Screen | Theme | Items | Pass | Fail | Min Ratio |
| --- | --- | ---: | ---: | ---: | ---: |
| HOME | light | 42 | 38 | 4 | 1.33:1 |
| HOME | dark | 42 | 37 | 5 | 1.49:1 |
| TRANSFERS | light | 18 | 18 | 0 | 10.27:1 |
| HISTORY | light | 23 | 22 | 1 | 3.56:1 |
| PROFILE | light | 28 | 28 | 0 | 4.52:1 |
| CHOOSE-BANK | light | 15 | 15 | 0 | 5.28:1 |
| GALLERY | light | 7 | 7 | 0 | 5.19:1 |
| GALLERY | dark | 7 | 7 | 0 | 6.03:1 |
| RESULT | light | 8 | 8 | 0 | 5.18:1 |
| DIALOG | light | 4 | 4 | 0 | 6.18:1 |
| REVIEW | light | 9 | 9 | 0 | 5.5:1 |

## Failures

| Screen | Theme | Kind | Label | FG | Worst BG | Ratio | Threshold |
| --- | --- | --- | --- | --- | --- | ---: | ---: |
| HOME | light | icon | Icon(62007) | `#FF1C1917` | `#9A3412` | 2.39:1 | 3.0:1 |
| HOME | light | text | 1 | `#FFFFFFFF` | `#FED9B9` | 1.33:1 | 4.5:1 |
| HOME | light | text | Transfers | `#FF44403C` | `#ADAAA7` | 4.44:1 | 4.5:1 |
| HOME | light | text | History | `#FF44403C` | `#ACA9A6` | 4.39:1 | 4.5:1 |
| HOME | dark | icon | Icon(57695) | `#FFFFFFFF` | `#FCA5A5` | 1.9:1 | 3.0:1 |
| HOME | dark | icon | Icon(62007) | `#FFFAFAF9` | `#E4CAC1` | 1.49:1 | 3.0:1 |
| HOME | dark | text | Transfers | `#FFC4BDB7` | `#87817D` | 2.07:1 | 4.5:1 |
| HOME | dark | text | History | `#FFC4BDB7` | `#88827E` | 2.04:1 | 4.5:1 |
| HOME | dark | text | Profile | `#FFC4BDB7` | `#504F4D` | 4.41:1 | 4.5:1 |
| HISTORY | light | text | All | `#FFFFFFFF` | `#EA580C` | 3.56:1 | 4.5:1 |
