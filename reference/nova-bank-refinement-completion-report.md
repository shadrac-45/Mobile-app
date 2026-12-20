# Ember Bank prototype: refinement completion report

Group 8, HCI Interface Development. Refinement brief: BANKING_APP_REFINEMENT_MASTER_PROMPT.md.
Built as hand-coded HTML, CSS and JS (the lecturer asked for code, not Figma), so the brief's Figma wording was mapped to CSS tokens, shared components and the in-browser prototype.

Note: the group renamed the bank from Nova Bank to Ember Bank after this report was written. The measurements below were taken on the Nova Bank build and apply to the same interface.

Everything below was run or measured. Where a figure is not measured, it says so.

## 1. Screens reviewed

Welcome, Sign in, Fingerprint, Sign-in paused, Create account (3 steps, PIN, done), Reset PIN (3 steps, done), Home, Alerts list, Alert detail, Receive Money, Account details, Transfers, Recipient, Choose bank, Check recipient, Amount, Review, Confirm with PIN, Processing, Result (success, pending, failed not deducted, failed deducted), Transaction detail, Receipt, Pay Bills, Select service provider, Bill details, Bill amount, Airtime, History (with filter sheet and empty state), Profile, Your information, Settings, Display and text, Help centre, Questions, Report a problem, Report a transaction, Report received, Support requests, Request status. About 45 screens in total.

## 2. Problems identified (audit of the previous version)

| # | Problem | Section | Severity |
| --- | --- | --- | --- |
| 1 | Green brand colour and low-glass flat cards | 2 | High |
| 2 | Home balance card tall, with account number and balance competing; quick actions not four separate tiles | 6 | High |
| 3 | One word "payment" used for transfers, bills and airtime on review, PIN, processing, result and receipt titles | 4 | High |
| 4 | Success, pending and failed copy did not follow the state matrix; failed never said whether money was deducted; no "deducted, reversal in progress" case | 5 | High |
| 5 | No offline or reconnecting handling; a drop after the PIN had no defined result | 5 | High |
| 6 | Full account number shown on Account details, Receive Money and Your information | 9 | High |
| 7 | Receive Money and Airtime had no proper entry on Home | 6 | Medium |
| 8 | Buttons stayed active with invalid input and showed the error only after tapping | 10 | Medium |
| 9 | Cancel at Review or PIN discarded the draft with no confirmation | 10 | Medium |
| 10 | Bill details always said "Meter number", including for water and internet | 4 | Medium |
| 11 | History types were "Money in", "Money out", "Bill" instead of Transfer, Payment, Airtime, Received | 4 | Medium |
| 12 | Sender and account line did not name Alex Mensah, Everyday Account and the masked number on every receipt | 3 | Medium |
| 13 | Nav tabs 42.6 px high, "Edit" link 41.5 px wide, toggle switches 32 px high | 10 | Medium |
| 14 | No reduce-transparency option | 10 | Medium |
| 15 | Wrong PIN on the payment step had no try limit | 9 | Low |

## 3. Changes implemented

**Tokens.** Orange primary (#c2410c, accent #ea580c), warm neutral surfaces, ink #1c1917. Status colours kept separate: success green, pending slate blue, failed red, each with an icon and a word. Glass is a set of variables (fill, blur, border, shadow, orbs) so one change restyles every glass surface. Light and dark themes both defined.

**Components.** Compact two-section balance card, round glass icon button, glass quick-action tile, glass alert panel, solid list, solid summary card, status chip, notice banners (info, warning, error, status), glass dialog and sheet, "why is this disabled" line, pressed states on all buttons.

**Dashboard.** Order: greeting with alerts and help, balance card, four independent tiles (Send Money, Receive Money, Pay Bills, Airtime), one alert panel only when something needs attention, Recent transactions with View all. The card has the masked account number and copy on top, Available Balance with hide and show below. No nested cards.

**Send Money.** Recipient, bank, verify, amount, review, PIN, processing, result and receipt. Buttons stay disabled until valid and say what is missing. Verify shows Continue and a separate Edit recipient details. Review has Confirm directly under the summary and Cancel at the bottom, and Cancel asks first.

**Pay Bills.** Category, "Select service provider" with a one-line description for each, bill details with the right label (Meter number for electricity, Customer reference otherwise), account type or plan where it matters, customer name before the amount.

**Receive Money and Airtime.** Receive Money shows the masked number, Reveal, Hide, Copy and Share. Airtime has network, phone number, quick amounts and a disabled-until-valid button. Nothing else was added.

**Terminology.** Transfer, Payment and Purchase follow the brief's table on review, confirm, processing, success, pending, failed and receipt titles. Shared areas use "Transaction" with a type label.

**Data.** One identity everywhere: Alex Mensah, Everyday Account, •••• 4756, starting balance GH₵ 4,827.50. Balance is deducted by the total (amount plus fee) only on success, or on the "failed, deducted" case.

## 4. Interactions verified (Section 12)

Run in headless Chromium with an automated script (114 checks, all pass, no console errors).

| # | Scenario | Result | Notes |
| --- | --- | --- | --- |
| 1 | Balance check | Pass | Sign in, hide balance, show balance, Recent transactions visible |
| 2 | Money transfer | Pass | Full path to Transfer Receipt; GH₵ 200.00 plus GH₵ 1.00 fee gives GH₵ 201.00 and balance 4,626.50 |
| 3 | Bill payment | Pass | Electricity to Payment Receipt; GH₵ 250.00 plus GH₵ 2.00 fee |
| 4 | Pending | Pass | Payment Pending, "Do not repeat this payment", Refresh status, Last updated; no claim about money; resolves on the second check |
| 5 | Failed | Pass | Not deducted: "No money has been deducted", Try again. Deducted: "will be returned", Contact support, no Try again |
| 6 | Quick actions | Pass | All four tiles open the right screen and return to Home |
| 7 | Cancel and edit | Pass | Cancel at Review and at PIN each ask first; Keep going stays; Cancel returns to Transfers; Edit recipient details keeps the typed number |

Also tested: network drop before the PIN is accepted (nothing sent, Retry works), drop after the PIN (Pending, reconnecting banner, never Failed), Airtime end to end (Purchase terms), Receive Money reveal, hide and 8-second automatic re-mask, copy confirmation, sign-in lockout and PIN reset, registration, PIN change, sign out, keyboard PIN entry, text size, reduce transparency toggle, 390 px width with no horizontal scroll.

## 5. Accessibility checks (measured)

Method: for every visible text item on 21 screens, the text was hidden, the background under it sampled from a screenshot, and the contrast worked out against the real text colour (worst pixel in the box).

- **Contrast, light theme:** lowest 4.65:1 (sign-in screen); most screens 5.18:1 or better. Requirement 4.5:1 met on all 21 screens.
- **Contrast, dark theme:** lowest 5.89:1.
- **Count badge on the bell:** the sampler reads it wrongly because it is tiny. Computed from its colours: 5.18:1 light, 8.48:1 dark.
- **Hero card:** white on the dense orange glass measured 5.18:1 or better. I kept the glass about 92% opaque rather than the brief's 55 to 70%, because lighter fills dropped the text near 3.6:1.
- **Touch targets:** 168 targets across the same screens, smallest 44 × 44 px (nav tabs 48 px, links 48 px, switches 44 px).
- **Text size:** body is 16 px. Status chips and tab labels are 12 to 13 px (116 of 421 text items are under 14 px). Three text sizes scale everything; Extra large measured 20.8 px.
- **Icon buttons** have labels; the balance eye announces hidden or shown; screen changes are announced through a live region.
- **Reduced motion:** the spinner's animation duration drops to effectively zero.
- **Reduce transparency:** in-app switch tested (solid backgrounds apply). The OS-level media query is in the CSS but I did not test it, because the browser I used cannot emulate it.

## 6. Decisions made

- **Pending colour:** slate blue, so it is clearly not the orange brand, not success green and not failure red. Always with a clock icon and the word Pending.
- **Balance visibility:** shown after sign-in (turn on "Hide balance when I sign in" in Settings to change it). It hides itself when the app goes to the background.
- **Reveal:** the account number re-masks after 8 seconds or when leaving the screen.
- **Titles:** Title Case for flow titles to match the brief's table.
- **Failed deducted:** shown with the sample window "within 1 business day (sample)", defined in the sample data as the brief allows.
- **Cancel:** always confirms, so one mistap cannot discard a transaction.
- **Wrong PIN at payment:** three tries (tested), then the app returns to the pause screen.

## 7. Remaining issues and what I could not implement

- **Session timeout** is not implemented. Documented here and in the presenter notes; only the background-hide is built.
- **Nobody outside the team has tested it.** Checks were scripted. No screen reader pass, no real devices, no usability session.
- **Fonts:** Google Fonts are blocked in my environment, so tests ran on fallback fonts. Widths may differ slightly with Inter.
- **Glass effect** is strongest on the hero card and over the orange background shapes. On the light theme the tiles sit over mostly white, so the effect is subtle there.
- **Small text:** status chips and tab labels are 12 to 13 px, under the 16 pt guideline. They always sit beside a word and an icon, and results are also given as full sentences at body size.
- **"Ember Bank" and the orange palette** are still unconfirmed with the group.
- **Copy and Share** are simulated where the browser blocks the clipboard; a message says so.

## 8. Out-of-scope problems found (documented, not fixed)

- Create account says "Four short steps" but the steps show "Step 1 of 3".
- A newly registered user replaces Alex Mensah for that session ("Welcome, Test"), so the one-identity rule holds only on the main journeys.
- Fictional banks, providers and meter lookups are fixed lists; entering any other number gives "not found".

## 9. Round 2 changes (after the first review)

1. **Logo.** The supplied bank logo replaces the placeholder on the Welcome screen. It slides in from the top when the app opens (and again after signing out). The animation is switched off when the device asks for reduced motion. Welcome now has only the logo, "Welcome", one line, and the two buttons.
2. **Sign out** goes straight to Welcome (Sign in or Create account). The separate "signed out" screen is no longer used.
3. **Home is lighter.** Recent transactions show only the name on the left and the amount on the right: green with a tick for successful, blue with a clock for pending, red with a cross for failed. The word for each state is still read by screen readers. The balance card shows just the masked number, and the alerts have shorter text.
4. **One name everywhere.** Creating an account now signs you straight in as that person ("Hello, <first name>" with a short confirmation). Their name appears in the profile and initials, information screen, review and receipts, bill lookup for the demo meter, and the sign-in screen after signing out. The first screen on a fresh open is Welcome with nobody signed in; the demo customer Alex Mensah (PIN 1234) is used only when someone signs in without creating an account.
5. New tests: logo loads and animates, Welcome has no clutter, four compact home rows with state colours, sign-out lands on Welcome, and the new-name checks above. All pass.

Contrast, tap-target and text-size figures in section 5 were re-measured after these changes and are unchanged (smallest target 44 px; the only low reading is the bell badge, 5.18:1 when computed from its colours).

**Open point:** the logo has its own pale sage background, so the Welcome screen uses that colour behind it. This is the one place where the app is not orange and white. It is easy to change if the group prefers the logo on orange.

---

Final visual direction: premium orange fintech, selective glass, compact card layout, accessible interactions.
