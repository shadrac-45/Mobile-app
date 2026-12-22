# Contrast Measurement Report (rebrand)

Method: WCAG 2.1 contrast ratio against the **worst (lowest-contrast) pixel** in a 2..5 px halo directly outside each visible text/icon bounding box on a screenshot rendered at 390x844 (2x DPR).

- Total items measured: **224**
- Passed: **211**
- Failed: **13**
- Lowest ratio: **1.13:1** on `SPLASH-stage2` (light) — `Ember Bank` (`#FF0B1536` on `#041768`, threshold `4.5:1`)

| Screen | Theme | Items | Pass | Fail | Min Ratio |
| --- | --- | ---: | ---: | ---: | ---: |
| SPLASH-stage1 | light | 2 | 1 | 1 | 1.16:1 |
| SPLASH-stage2 | light | 2 | 1 | 1 | 1.13:1 |
| LOGIN | light | 17 | 15 | 2 | 2.31:1 |
| HOME | light | 42 | 38 | 4 | 1.26:1 |
| HOME | dark | 42 | 37 | 5 | 1.64:1 |
| TRANSFERS | light | 18 | 18 | 0 | 7.54:1 |
| HISTORY | light | 23 | 23 | 0 | 4.57:1 |
| PROFILE | light | 28 | 28 | 0 | 5.16:1 |
| CHOOSE-BANK | light | 15 | 15 | 0 | 7.21:1 |
| GALLERY | light | 7 | 7 | 0 | 5.89:1 |
| GALLERY | dark | 7 | 7 | 0 | 7.53:1 |
| RESULT | light | 8 | 8 | 0 | 4.57:1 |
| DIALOG | light | 4 | 4 | 0 | 6.47:1 |
| REVIEW | light | 9 | 9 | 0 | 5.72:1 |

## Failures

| Screen | Theme | Kind | Label | FG | Worst BG | Ratio | Threshold |
| --- | --- | --- | --- | --- | --- | ---: | ---: |
| SPLASH-stage1 | light | text | Ember Bank | `#FF0B1536` | `#03186E` | 1.16:1 | 4.5:1 |
| SPLASH-stage2 | light | text | Ember Bank | `#FF0B1536` | `#041768` | 1.13:1 | 4.5:1 |
| LOGIN | light | text | Ember Bank | `#FF0B1536` | `#0148C3` | 2.31:1 | 4.5:1 |
| LOGIN | light | text | Sign In | `#FFFFFFFF` | `#F06B11` | 3.08:1 | 4.5:1 |
| HOME | light | icon | Icon(62007) | `#FF0B1536` | `#0A2484` | 1.36:1 | 3.0:1 |
| HOME | light | text | 1 | `#FFFFFFFF` | `#D8E6FE` | 1.26:1 | 4.5:1 |
| HOME | light | text | Transfers | `#FF465475` | `#ADB3C2` | 3.59:1 | 4.5:1 |
| HOME | light | text | History | `#FF465475` | `#AEB2BF` | 3.56:1 | 4.5:1 |
| HOME | dark | icon | Icon(57695) | `#FFFFFFFF` | `#FCA5A5` | 1.9:1 | 3.0:1 |
| HOME | dark | icon | Icon(62007) | `#FFF8FAFC` | `#BFC5DF` | 1.64:1 | 3.0:1 |
| HOME | dark | text | Transfers | `#FFA8B7D4` | `#707D9A` | 2.04:1 | 4.5:1 |
| HOME | dark | text | History | `#FFA8B7D4` | `#717D9B` | 2.03:1 | 4.5:1 |
| HOME | dark | text | Profile | `#FFA8B7D4` | `#545A6F` | 3.39:1 | 4.5:1 |
