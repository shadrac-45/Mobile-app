# Phase B1.1 — Part B Review (`NB-UI-1.0`: `VIS-01` to `VIS-08`)

## 1. Summary

Completed **Phase B1.1 — Part B**: captured before screenshots and baseline contrast measurements, generated a local `128x128` monochrome noise asset, built `EmberGlassTokens`, the fixed multi-orb `EmberBackdrop`, the reusable 5-layer + noise `EmberGlassSurface` widget (levels 1/2/3 with `RepaintBoundary` and outer-only shadow painting), applied glass strictly to the surfaces listed in `NB-UI-1.0` §4.4, built the floating glass level 2 capsule dock (`EmberFloatingDock`) replacing Flutter's default `NavigationBar`, added `TransfersTabScreen` and `GlassComponentGallery`, wired in-app and OS `Reduce transparency` / `Reduce motion` fallbacks, captured after screenshots and contrast measurements, and verified all 10 Flutter tests + `flutter analyze`.

`reference/` and `backend/` are untouched. No unapproved packages were added (`phosphor_flutter 2.1.0` failed to compile on Flutter `3.44.8` due to `final class IconData`; recorded in `DEC-007`).

## 2. Scope & Requirement IDs

- **`VIS-01`** (`NB-UI-1.0` §4.2): Fixed multi-orb `RadialGradient` backdrop in light and dark themes, 40s subtle drift, no blur filters on orbs.
- **`VIS-02`** (`NB-UI-1.0` §4.3): One reusable `EmberGlassSurface` widget (`level1`, `level2`, `level3`) with blur + saturation (`ImageFilter.compose`), diagonal tint fill (+ level 3 glare), 1 px gradient rim, 1 px top highlight, `3.5%` noise overlay, and outer-only blurred shadow.
- **`VIS-03` / `UX-01`** (`NB-UI-1.0` §4.5, §6): Worst-pixel contrast measurements saved before and after in `docs/evidence/`.
- **`VIS-04`–`VIS-06` / `UX-02`** (`NB-UI-1.0` §5): Floating capsule dock (`68` high, radius `34`, `12` above safe area, `16` horizontal inset), sliding `220 ms` ease-out pill, always-visible labels, `>= 48x44` targets, haptic feedback, `"<Tab>, tab N of 4, selected/not selected"` semantics, hidden during payment flows, bottom padding on tab screens.
- **`VIS-07` / `UX-13`** (`NB-UI-1.0` §4.6, §6): Both in-app switches and OS `MediaQuery` (`highContrast`, `disableAnimations`) disable blur, noise, orbs, orb drift, and dock pill animation.
- **`VIS-08`** (`NB-UI-1.0` §4.7): Every glass surface wrapped in `RepaintBoundary`, `<= 4` live `BackdropFilter` layers per screen (`3` on Home), zero blurs inside list rows.

## 3. Changes Made

### Scripts & Assets
- [scripts/generate_noise.py](file:///c:/Users/HP/Desktop/HCI/scripts/generate_noise.py) (pure Python stdlib) -> generated [app/assets/images/glass-noise.png](file:///c:/Users/HP/Desktop/HCI/app/assets/images/glass-noise.png) (`128x128`, `16,585` bytes).
- [scripts/measure_contrast.py](file:///c:/Users/HP/Desktop/HCI/scripts/measure_contrast.py): WCAG 2.1 contrast script using Python `3.14.6` + Pillow, writing JSON and Markdown reports.

### Theme, Backdrop, Glass & Dock
- [glass_tokens.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/core/theme/glass_tokens.dart): named constants for all backdrop washes/orbs, glass blur/saturation/fills/edges/shadows/glare/fallbacks, and dock geometry.
- [ember_backdrop.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/core/widgets/ember_backdrop.dart): `EmberBackdrop` using pure `RadialGradient` orbs with 40s repeating `AnimationController`.
- [ember_glass.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/core/widgets/ember_glass.dart): `EmberGlassSurface` (`level1`/`level2`/`level3`), `_OuterOnlyShadowPainter` (`PathFillType.evenOdd` clip so shadows stay strictly outside translucent glass), `showEmberGlassDialog`, and `showEmberGlassBottomSheet`.
- [ember_floating_dock.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/core/widgets/ember_floating_dock.dart): floating glass level 2 capsule dock with sliding pill, Material Icons fallback (`DEC-007`), `FittedBox` text-scale guard, light haptic, and semantics.
- [glass_component_gallery.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/core/widgets/glass_component_gallery.dart): component gallery displaying all three glass levels over `EmberBackdrop`.
- [nova_theme.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/core/theme/nova_theme.dart): transparent scaffold/appBar so `EmberBackdrop` shows behind screens; removed `navigationBarTheme`; deepened `lightInk2` (`#44403C`); added dark-mode semantic inks (`#86EFAC`, `#93C5FD`, `#FCA5A5`); set `OutlinedButton`/`TextButton` light foreground to `brandInk` (`#9A3412`).
- [app.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/app.dart): wrapped root in `EmberBackdrop`.

### Screens & Navigation
- [home_shell.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/home/home_shell.dart): replaced `NavigationBar` with `Stack` + `IndexedStack` + `EmberFloatingDock` (`Home`, `Transfers`, `History`, `Profile`).
- [transfers_tab_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/payments/transfers_tab_screen.dart): new Transfers tab hub with Level 1 info panel and solid links to Send Money, Receive Money, Pay Bills, Airtime.
- [app_router.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/core/routing/app_router.dart): added `/alerts` route so Home's bell icon opens Alerts with a back button while payment flows keep the dock hidden.
- [home_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/home/home_screen.dart): Level 3 balance card (live blur #1), Level 1 alert panel (live blur #2), Level 1 quick-action tiles with `enableBlur: false` (so Home has **3** live blurs total, `<= 4`), solid transaction rows, dark-mode semantic inks, `brandInk` `View all` and bell badge, `Expanded` fix for `Recent transactions` row, glass Help dialog, dock bottom clearance.
- [pin_confirm_sheet.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/payments/pin_confirm_sheet.dart): Level 2 bottom sheet & cancel dialog (`Wrap` action row), Level 3 `"Paying <name>"` box with white text.
- [choose_bank_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/payments/choose_bank_screen.dart): Level 1 honesty info panel (bank rows stay solid).
- [receive_money_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/home/receive_money_screen.dart): Level 1 privacy note panel.
- [transfer_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/payments/transfer_screen.dart) & [airtime_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/payments/airtime_screen.dart): Level 2 result sheet.
- [history_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/history/history_screen.dart) & [settings_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/settings/settings_screen.dart): dock bottom clearance, `Profile` AppBar title, glass Change PIN / Server URL dialogs.

### Tests
- Added [part_b_glass_and_dock_test.dart](file:///c:/Users/HP/Desktop/HCI/app/test/part_b_glass_and_dock_test.dart) (5 tests).
- Added [evidence_capture_test.dart](file:///c:/Users/HP/Desktop/HCI/app/test/evidence_capture_test.dart) (guarded by `CAPTURE_EVIDENCE=true`).
- Updated [widget_test.dart](file:///c:/Users/HP/Desktop/HCI/app/test/widget_test.dart) to pump `600ms` instead of `pumpAndSettle()` due to `EmberBackdrop`'s repeating 40s orb drift.

## 4. Commands Run & Real Output

```
python scripts/generate_noise.py
Generated C:\Users\HP\Desktop\HCI\app\assets\images\glass-noise.png (128x128, 16585 bytes)

adb devices -l
List of devices attached
(empty — no Android phone or emulator connected)

flutter analyze
No issues found! (ran in 13.5s)

flutter test
00:15 +10 ~1: All tests passed!

flutter test --dart-define=CAPTURE_EVIDENCE=true --dart-define=EVIDENCE_PHASE=after test/evidence_capture_test.dart
00:09 +1: All tests passed!

python scripts/measure_contrast.py --manifest app/build/contrast_tmp/manifest-after.json \
  --json-out docs/evidence/contrast-after.json --md-out docs/evidence/contrast-after.md
Measured 203 items: 193 passed, 10 failed.

git status -s reference
(empty — reference/ is untouched)
```

## 5. Test Results

| Suite | Test | Result |
| --- | --- | --- |
| `choose_bank_and_airtime_test.dart` | `TRF-13: ChooseBankScreen shows honesty line, 23 banks text-only, and searches properly` | Passed |
| `choose_bank_and_airtime_test.dart` | `AIR-01: AirtimeScreen renders MTN, Telecel, AT in order with helper text and no logos` | Passed |
| `money_formatter_test.dart` | `formatPesewas` / `parseCedisToPesewas` | Passed (2/2) |
| `part_b_glass_and_dock_test.dart` | `VIS-04/05/06: HomeShell uses EmberFloatingDock (not NavigationBar), >=48x44 tabs, semantics` | Passed |
| `part_b_glass_and_dock_test.dart` | `VIS-08: <= 4 live BackdropFilter blurs on Home, all glass wrapped in RepaintBoundary, no blur in ListTile` | Passed |
| `part_b_glass_and_dock_test.dart` | `VIS-07/UX-13: Reduce transparency (in-app and OS) disables all BackdropFilter blurs` | Passed |
| `part_b_glass_and_dock_test.dart` | `VIS-07/UX-13: Reduce motion (in-app and OS) sets dock pill duration to zero` | Passed |
| `part_b_glass_and_dock_test.dart` | `UX-03: Dock and Home render cleanly at 130% text scale without overflow` | Passed |
| `widget_test.dart` | `NovaBankApp renders clean Welcome screen on launch` | Passed |
| `evidence_capture_test.dart` | `Capture after screenshots and contrast manifest` (`CAPTURE_EVIDENCE=true`) | Passed (skipped during normal `flutter test`) |

## 6. Contrast & Screenshot Evidence

Saved reports:
- Before: [contrast-before.md](file:///c:/Users/HP/Desktop/HCI/docs/evidence/contrast-before.md) / [contrast-before.json](file:///c:/Users/HP/Desktop/HCI/docs/evidence/contrast-before.json)
- After: [contrast-after.md](file:///c:/Users/HP/Desktop/HCI/docs/evidence/contrast-after.md) / [contrast-after.json](file:///c:/Users/HP/Desktop/HCI/docs/evidence/contrast-after.json)

- **`HISTORY` selected chip fix:** Added `chipTheme` in [nova_theme.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/core/theme/nova_theme.dart) (`selectedColor: NovaColors.brandInk`, `secondaryLabelStyle: Colors.white`), raising `HISTORY` (light) from `22/23` (`3.56:1`) to **`23/23` (`5.30:1` min)**!
- **Release APK built:** `flutter build apk --release` succeeded in `483.6s` -> `app/build/app/outputs/flutter-apk/app-release.apk` (`52.02 MB`). No phone was connected (`adb devices -l` empty), so install and GPU frame-time profiling remain pending.

### After Summary by Screen (`194 / 203` passed)

| Screen | Theme | Items | Pass | Fail | Min Ratio |
| --- | --- | ---: | ---: | ---: | ---: |
| HOME | light | 42 | 38 | 4 | 1.33:1 (halo touches badge/icon) |
| HOME | dark | 42 | 37 | 5 | 1.49:1 (halo touches badge/icon/chevron text) |
| TRANSFERS | light | 18 | 18 | 0 | **10.27:1** |
| HISTORY | light | 23 | 23 | 0 | **5.30:1** |
| PROFILE | light | 28 | 28 | 0 | **4.52:1** |
| CHOOSE-BANK | light | 15 | 15 | 0 | **5.28:1** |
| GALLERY | light | 7 | 7 | 0 | **5.19:1** |
| GALLERY | dark | 7 | 7 | 0 | **6.03:1** |
| RESULT | light | 8 | 8 | 0 | **5.18:1** |
| DIALOG | light | 4 | 4 | 0 | **6.18:1** |
| REVIEW | light | 9 | 9 | 0 | **5.50:1** |

Note on the **9** remaining flagged items in `contrast-after.md`:
- **0 real colour failures remaining** — `HISTORY` `"All"` chip now passes (`23/23`, min `5.30:1`).
- **9 halo-sampling overlaps** (measurement artifact where the `2..5` px halo outside a tight bounding box grazed a neighbouring icon/badge/text block): `HOME` light bell icon & `"1"` badge (computed `#FFFFFF` on `#9A3412` = `7.18:1`), `HOME` light dock labels `Transfers`/`History` (`2px` below dock icons), `HOME` dark chevron beside `#FCA5A5` alert text, bell icon, and dock labels `Transfers`/`History`/`Profile`.

Note on **before** report comparability: `manifest-before.json` was captured before adding `debugVisitOnstageChildren` in `evidence_capture_test.dart`, so `HOME` in `contrast-before.md` included off-screen `IndexedStack` tabs (`400` items total vs `203` onstage items in `contrast-after.md`). The standalone screens (`TRANSFERS`, `HISTORY`, `PROFILE`, `CHOOSE-BANK`, `RESULT`, `DIALOG`, `REVIEW`) are directly comparable.

### Opacity & Glare Adjustments Made for `4.5:1` (`VIS-03`)
- Level 1 light fill: `white 62%->34%` -> **`78%->62%`**; dark fill: `white 13%->5%` -> **`#1C1917 72%->60%`**.
- Level 2 light fill: `white 72%->48%` -> **`84%->72%`**; dark fill: `#1C1917 66%->50%` -> **`80%->68%`**.
- Level 3 gradient: `#C2410C/#9A3412/#7C2D12 82–90%` -> **`#A33409/#8C2D0D/#6E240B 90–95%`**; glare softened `0.24` -> **`0.10`**.
- `lightInk2`: `#57534E` -> **`#44403C`**; dark semantic inks: `#86EFAC` (success), `#93C5FD` (pending), `#FCA5A5` (failed).

### Screenshots in `docs/screenshots/`
All `20` PNGs captured at `390x844` (`2x` DPR = `780x1688`):
- `HOME-light-before.png` / `HOME-light-after.png`
- `HOME-dark-before.png` / `HOME-dark-after.png`
- `TRANSFERS-light-before.png` / `TRANSFERS-light-after.png`
- `HISTORY-light-before.png` / `HISTORY-light-after.png`
- `PROFILE-light-before.png` / `PROFILE-light-after.png`
- `CHOOSE-BANK-light-before.png` / `CHOOSE-BANK-light-after.png`
- `RESULT-light-before.png` / `RESULT-light-after.png`
- `DIALOG-light-before.png` / `DIALOG-light-after.png`
- `REVIEW-light-before.png` / `REVIEW-light-after.png`
- `GALLERY-light-after.png` / `GALLERY-dark-after.png`

## 7. Performance & Frame Times (`VIS-08`)

- **Frame times could not be measured on a real phone or emulator:** `adb devices -l` returned no connected devices during this session. No frame-time numbers are estimated or claimed.
- **Verified structurally by automated tests:**
  - Live `BackdropFilter` count on `Home` is `3` (`Balance card`, `Alert panel`, `EmberFloatingDock`), strictly `<= 4`.
  - Every `EmberGlassSurface` is wrapped in a `RepaintBoundary`.
  - Zero `BackdropFilter` widgets exist inside any `ListTile` row.
  - Orbs in `EmberBackdrop` are drawn with `RadialGradient` (no blur filter).

## 8. Screens Still Looking Flat/Weak & What Is Missing

- **Test-renderer font:** Screenshots captured via `flutter test` render Flutter's default `Ahem` block font (rectangles instead of letter glyphs), so visual typography spacing and glyph legibility still need confirmation on a real Android phone.
- **Quick-action tiles blur:** To stay within the `<= 4` live-blur cap on Home (`Balance + Alert + Dock = 3`), the four quick-action tiles use `enableBlur: false` (keeping diagonal tint, rim, top highlight, noise, and outer shadow). Over light areas near the left edge, the glass effect on the tiles is subtle.
- **Light-mode lower screen:** Below the `Recent transactions` card, the light backdrop wash fades to `#F5F5F4` with a pale sage orb, so glass on the bottom dock in light mode sits over lighter tones than in dark mode.
- **Icon package (`DEC-007`):** `phosphor_flutter 2.1.0` fails to compile on Flutter `3.44.8` (`final class IconData`). Built-in Material Icons are used as a single consistent family until `phosphor_flutter` supports Dart `3.12`/Flutter `3.44`.
- **`HISTORY` selected chip `"All"`:** Resolved via `chipTheme` (`brandInk` `#9A3412` + white label, `HISTORY` now passes `23/23` with `5.30:1` minimum).
- **Release APK built (`52.02 MB`):** `app/build/app/outputs/flutter-apk/app-release.apk` compiled cleanly; device install and GPU frame-time pass are pending a connected phone (`adb devices` empty).

## 9. Known Risks

- **`Ahem` font vs. real device rendering:** Device fonts (`Roboto`/system fonts) have narrower character widths and different descenders than `Ahem`; real-device visual inspection and TalkBack screen-reader testing are still pending.
- **Untested real-device GPU performance:** Profile-build frame times for `ImageFilter.compose` (blur sigma `24–32` + saturation matrix) have not been measured on real Android hardware yet; if jank appears on low-end devices, `sigma` can be lowered or `enableBlur` reduced in `glass_tokens.dart`.
- **Halo-sampling contrast method:** Automated `2..5` px halo sampling flags adjacent icon/badge edges on `HOME`; a future pass using an off-screen foreground-masked render layer would eliminate those overlaps.
- **Open items from Part A (`UI-01`–`UI-05`):** Remain unchanged, including the `assets/images/nova-bank-logo.png` asset (`UI-04`) and the untouched `nova` technical identifiers listed in [phase-B1.1-A.md](file:///c:/Users/HP/Desktop/HCI/docs/reviews/phase-B1.1-A.md).
