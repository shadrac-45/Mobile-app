# Contrast Measurement Report (before)

Method: WCAG 2.1 contrast ratio against the **worst (lowest-contrast) pixel** inside each visible text/icon bounding box on a paired background-only PNG rendered at 390x844 (2x DPR).

- Total items measured: **400**
- Passed: **244**
- Failed: **156**
- Lowest ratio: **1.0:1** on `HOME` (light) — `Search reference or name...` (`#FF57534E` on `#933511`, threshold `4.5:1`)

| Screen | Theme | Items | Pass | Fail | Min Ratio |
| --- | --- | ---: | ---: | ---: | ---: |
| HOME | light | 139 | 70 | 69 | 1.0:1 |
| HOME | dark | 139 | 55 | 84 | 1.01:1 |
| TRANSFERS | light | 16 | 14 | 2 | 2.26:1 |
| HISTORY | light | 25 | 24 | 1 | 3.56:1 |
| PROFILE | light | 45 | 45 | 0 | 4.52:1 |
| CHOOSE-BANK | light | 15 | 15 | 0 | 5.49:1 |
| RESULT | light | 8 | 8 | 0 | 5.18:1 |
| DIALOG | light | 4 | 4 | 0 | 5.18:1 |
| REVIEW | light | 9 | 9 | 0 | 16.03:1 |

## Failures

| Screen | Theme | Kind | Label | FG | Worst BG | Ratio | Threshold |
| --- | --- | --- | --- | --- | --- | ---: | ---: |
| HOME | light | text | Available Balance | `#B3FFFFFF` | `#AC4014` | 3.76:1 | 4.5:1 |
| HOME | light | text | View all | `#FFC2410C` | `#B95E5E` | 1.19:1 | 4.5:1 |
| HOME | light | text | 1 | `#FFFFFFFF` | `#F5F5F4` | 1.09:1 | 4.5:1 |
| HOME | light | text | Search reference or name... | `#FF57534E` | `#933511` | 1.0:1 | 4.5:1 |
| HOME | light | icon | Icon(58727) | `#FF57534E` | `#AA3E13` | 1.24:1 | 3.0:1 |
| HOME | light | text |  | `#FF57534E` | `#AC3F13` | 1.26:1 | 3.0:1 |
| HOME | light | icon | Icon(57499) | `#FF57534E` | `#89371A` | 1.05:1 | 3.0:1 |
| HOME | light | text |  | `#FF57534E` | `#89371A` | 1.05:1 | 3.0:1 |
| HOME | light | text | All | `#FFFFFFFF` | `#E5C5B9` | 1.61:1 | 4.5:1 |
| HOME | light | text | Transfers | `#FF57534E` | `#933511` | 1.0:1 | 4.5:1 |
| HOME | light | text | Bills | `#FF57534E` | `#893010` | 1.1:1 | 4.5:1 |
| HOME | light | text | QuickMart Online | `#FF1C1917` | `#903310` | 2.22:1 | 4.5:1 |
| HOME | light | text | Online payment · NB-TXN-88412 | `#FF57534E` | `#9A3412` | 1.04:1 | 4.5:1 |
| HOME | light | text | GH₵ 320.00 | `#FF57534E` | `#8A3010` | 1.1:1 | 4.5:1 |
| HOME | light | text | SUCCESSFUL | `#FF166534` | `#8B3110` | 1.16:1 | 4.5:1 |
| HOME | light | text | Received · NB-TXN-88390 | `#FF57534E` | `#B91C1C` | 1.18:1 | 4.5:1 |
| HOME | light | text | SUCCESSFUL | `#FF166534` | `#EDB0B0` | 3.88:1 | 4.5:1 |
| HOME | light | text | GH₵ 150.00 | `#FF57534E` | `#3E3E3E` | 1.4:1 | 4.5:1 |
| HOME | light | text | PENDING | `#FF1D4ED8` | `#3E3E3E` | 1.6:1 | 4.5:1 |
| HOME | light | text | Kofi Boateng | `#FF1C1917` | `#000000` | 1.2:1 | 4.5:1 |
| HOME | light | text | GH₵ 200.00 | `#FF57534E` | `#166534` | 1.07:1 | 4.5:1 |
| HOME | light | text | FAILED | `#FFB91C1C` | `#1D4ED8` | 1.04:1 | 4.5:1 |
| HOME | light | text | History | `#FF1C1917` | `#7A7876` | 3.98:1 | 4.5:1 |
| HOME | light | text | Active Alerts | `#FF1C1917` | `#812C0E` | 1.92:1 | 4.5:1 |
| HOME | light | text | Unfamiliar debit of GH₵ 320.00 | `#FF1C1917` | `#8F3210` | 2.19:1 | 4.5:1 |
| HOME | light | text | UNFAMILIAR | `#FF92400E` | `#862F10` | 1.22:1 | 4.5:1 |
| HOME | light | text | QuickMart Online · Today, 09:15 | `#FF1C1917` | `#79290D` | 1.78:1 | 4.5:1 |
| HOME | light | text | I recognise this | `#FFC2410C` | `#9D3912` | 1.34:1 | 4.5:1 |
| HOME | light | text | Dispute Reports | `#FF1C1917` | `#494745` | 1.89:1 | 4.5:1 |
| HOME | light | text | Alerts & Disputes | `#FF1C1917` | `#7A7876` | 3.98:1 | 4.5:1 |
| HOME | light | text | Mark read | `#FFC2410C` | `#6E6C6A` | 1.01:1 | 4.5:1 |
| HOME | light | icon | Icon(58519) | `#FFC2410C` | `#AD3F14` | 1.16:1 | 3.0:1 |
| HOME | light | text |  | `#FFC2410C` | `#AD3F14` | 1.16:1 | 3.0:1 |
| HOME | light | text | Alex Mensah | `#FF1C1917` | `#842D0F` | 1.97:1 | 4.5:1 |
| HOME | light | text | 0245550101 · Greater Accra | `#FF57534E` | `#933511` | 1.0:1 | 4.5:1 |
| HOME | light | text | Display & Accessibility | `#FF1C1917` | `#7A290E` | 1.79:1 | 4.5:1 |
| HOME | light | icon | Icon(61177) | `#FF57534E` | `#A33B12` | 1.16:1 | 3.0:1 |
| HOME | light | text |  | `#FF57534E` | `#A33B12` | 1.16:1 | 3.0:1 |
| HOME | light | text | Theme | `#FF1C1917` | `#8E3210` | 2.18:1 | 4.5:1 |
| HOME | light | text | Light | `#FF1C1917` | `#7F2B0E` | 1.88:1 | 4.5:1 |
| HOME | light | text | Dark | `#FF1C1917` | `#812C0E` | 1.92:1 | 4.5:1 |
| HOME | light | text | System | `#FF1C1917` | `#7D2A0E` | 1.84:1 | 4.5:1 |
| HOME | light | icon | Icon(57496) | `#FF616161` | `#802C0F` | 1.48:1 | 3.0:1 |
| HOME | light | text |  | `#FF616161` | `#802C0F` | 1.48:1 | 3.0:1 |
| HOME | light | icon | Icon(983582) | `#FF57534E` | `#9A3412` | 1.04:1 | 3.0:1 |
| HOME | light | text | 󰈞 | `#FF57534E` | `#9A3412` | 1.04:1 | 3.0:1 |
| HOME | light | text | Text size | `#FF1C1917` | `#953511` | 2.33:1 | 4.5:1 |
| HOME | light | text | Default | `#FF1C1917` | `#9A3412` | 2.39:1 | 4.5:1 |
| HOME | light | text | Large | `#FF1C1917` | `#9A3412` | 2.39:1 | 4.5:1 |
| HOME | light | text | Extra large | `#FF1C1917` | `#9A3412` | 2.39:1 | 4.5:1 |
| HOME | light | text | Reduce transparency | `#FF1C1917` | `#B91C1C` | 2.7:1 | 4.5:1 |
| HOME | light | text | Reduce motion | `#FF1C1917` | `#B91C1C` | 2.7:1 | 4.5:1 |
| HOME | light | text | Hide balance when I sign in | `#FF1C1917` | `#166534` | 2.45:1 | 4.5:1 |
| HOME | light | icon | Icon(984622) | `#FF57534E` | `#1C1917` | 2.29:1 | 3.0:1 |
| HOME | light | text | 󰘮 | `#FF57534E` | `#1C1917` | 2.29:1 | 3.0:1 |
| HOME | light | text | Change PIN | `#FF1C1917` | `#166534` | 2.45:1 | 4.5:1 |
| HOME | light | icon | Icon(57695) | `#FF57534E` | `#166534` | 1.07:1 | 3.0:1 |
| HOME | light | text |  | `#FF57534E` | `#166534` | 1.07:1 | 3.0:1 |
| HOME | light | icon | Icon(61396) | `#FF57534E` | `#1C1917` | 2.29:1 | 3.0:1 |
| HOME | light | text |  | `#FF57534E` | `#1C1917` | 2.29:1 | 3.0:1 |
| HOME | light | text | Backend Server URL | `#FF1C1917` | `#000000` | 1.2:1 | 4.5:1 |
| HOME | light | icon | Icon(57695) | `#FF57534E` | `#1D4ED8` | 1.14:1 | 3.0:1 |
| HOME | light | text |  | `#FF57534E` | `#1D4ED8` | 1.14:1 | 3.0:1 |
| HOME | light | text |  | `#FFC2410C` | `#E7E5E4` | 4.12:1 | 4.5:1 |
| HOME | light | text | Sign Out | `#FFC2410C` | `#E7E5E4` | 4.12:1 | 4.5:1 |
| HOME | light | text | Sign out from all devices | `#FFB91C1C` | `#57534E` | 1.18:1 | 4.5:1 |
| HOME | light | text | Settings | `#FF1C1917` | `#7A7876` | 3.98:1 | 4.5:1 |
| HOME | light | icon | Icon(63477) | `#FFFFFFFF` | `#FFEDD5` | 1.15:1 | 3.0:1 |
| HOME | light | text |  | `#FFFFFFFF` | `#FFEDD5` | 1.15:1 | 3.0:1 |
| HOME | dark | text | Available Balance | `#B3FFFFFF` | `#A2360A` | 4.15:1 | 4.5:1 |
| HOME | dark | icon | Icon(57695) | `#FFFFFFFF` | `#FEE2E2` | 1.22:1 | 3.0:1 |
| HOME | dark | text |  | `#FFFFFFFF` | `#FEE2E2` | 1.22:1 | 3.0:1 |
| HOME | dark | text | View all | `#FFEA580C` | `#C47777` | 1.06:1 | 4.5:1 |
| HOME | dark | text | GH₵ 320.00 | `#FF166534` | `#1C1917` | 2.45:1 | 4.5:1 |
| HOME | dark | icon | Icon(63028) | `#FF166534` | `#1C1917` | 2.45:1 | 3.0:1 |
| HOME | dark | text |  | `#FF166534` | `#1C1917` | 2.45:1 | 4.5:1 |
| HOME | dark | text | GH₵ 1,200.00 | `#FF166534` | `#1C1917` | 2.45:1 | 4.5:1 |
| HOME | dark | icon | Icon(63028) | `#FF166534` | `#1C1917` | 2.45:1 | 3.0:1 |
| HOME | dark | text |  | `#FF166534` | `#1C1917` | 2.45:1 | 4.5:1 |
| HOME | dark | text | GH₵ 150.00 | `#FF1D4ED8` | `#1C1917` | 2.61:1 | 4.5:1 |
| HOME | dark | icon | Icon(983339) | `#FF1D4ED8` | `#1C1917` | 2.61:1 | 3.0:1 |
| HOME | dark | text | 󰄫 | `#FF1D4ED8` | `#1C1917` | 2.61:1 | 4.5:1 |
| HOME | dark | text | GH₵ 200.00 | `#FFB91C1C` | `#1C1917` | 2.7:1 | 4.5:1 |
| HOME | dark | icon | Icon(61224) | `#FFB91C1C` | `#1C1917` | 2.7:1 | 3.0:1 |
| HOME | dark | text |  | `#FFB91C1C` | `#1C1917` | 2.7:1 | 4.5:1 |
| HOME | dark | icon | Icon(62007) | `#FFFAFAF9` | `#EFCDBF` | 1.42:1 | 3.0:1 |
| HOME | dark | text |  | `#FFFAFAF9` | `#EFCDBF` | 1.42:1 | 3.0:1 |
| HOME | dark | text | Search reference or name... | `#FFA8A29E` | `#BB6E4F` | 1.53:1 | 4.5:1 |
| HOME | dark | icon | Icon(58727) | `#FFA8A29E` | `#DCB3A3` | 1.32:1 | 3.0:1 |
| HOME | dark | text |  | `#FFA8A29E` | `#BF6F4F` | 1.49:1 | 3.0:1 |
| HOME | dark | icon | Icon(57499) | `#FFA8A29E` | `#A3634D` | 1.87:1 | 3.0:1 |
| HOME | dark | text |  | `#FFA8A29E` | `#A3634D` | 1.87:1 | 3.0:1 |
| HOME | dark | text | All | `#FFFFFFFF` | `#E3C3B6` | 1.65:1 | 4.5:1 |
| HOME | dark | text | Transfers | `#FFA8A29E` | `#CB9B88` | 1.03:1 | 4.5:1 |
| HOME | dark | text | Bills | `#FFA8A29E` | `#9E614C` | 1.95:1 | 4.5:1 |
| HOME | dark | text | QuickMart Online | `#FFFAFAF9` | `#F2E3DD` | 1.2:1 | 4.5:1 |
| HOME | dark | text | Online payment · NB-TXN-88412 | `#FFA8A29E` | `#DE9E62` | 1.1:1 | 4.5:1 |
| HOME | dark | text | GH₵ 320.00 | `#FFA8A29E` | `#EDE1DC` | 1.97:1 | 4.5:1 |
| HOME | dark | text | SUCCESSFUL | `#FF166534` | `#832908` | 1.29:1 | 4.5:1 |
| HOME | dark | text | Meridian Payroll | `#FFFAFAF9` | `#BDBCBA` | 1.82:1 | 4.5:1 |
| HOME | dark | text | Received · NB-TXN-88390 | `#FFA8A29E` | `#E18D8D` | 1.01:1 | 4.5:1 |
| HOME | dark | text | SUCCESSFUL | `#FF166534` | `#12100E` | 2.66:1 | 4.5:1 |
| HOME | dark | text | GH₵ 150.00 | `#FFA8A29E` | `#C3C304` | 1.34:1 | 4.5:1 |
| HOME | dark | text | PENDING | `#FF1D4ED8` | `#2F2A27` | 2.12:1 | 4.5:1 |
| HOME | dark | text | GH₵ 200.00 | `#FFA8A29E` | `#166534` | 2.83:1 | 4.5:1 |
| HOME | dark | text | FAILED | `#FFB91C1C` | `#1D4ED8` | 1.04:1 | 4.5:1 |
| HOME | dark | text | History | `#FFFAFAF9` | `#DEDEDC` | 1.29:1 | 4.5:1 |
| HOME | dark | text | Active Alerts | `#FFFAFAF9` | `#C0704F` | 3.55:1 | 4.5:1 |
| HOME | dark | text | Unfamiliar debit of GH₵ 320.00 | `#FFFAFAF9` | `#F2E3DD` | 1.2:1 | 4.5:1 |
| HOME | dark | text | UNFAMILIAR | `#FF92400E` | `#892B09` | 1.23:1 | 4.5:1 |
| HOME | dark | text | QuickMart Online · Today, 09:15 | `#FFFAFAF9` | `#F2E3DD` | 1.2:1 | 4.5:1 |
| HOME | dark | text | I recognise this | `#FFEA580C` | `#933009` | 2.21:1 | 4.5:1 |
| HOME | dark | text | Dispute Reports | `#FFFAFAF9` | `#DDDDDB` | 1.3:1 | 4.5:1 |
| HOME | dark | text | No dispute reports submitted. | `#FFFAFAF9` | `#FEE2E2` | 1.17:1 | 4.5:1 |
| HOME | dark | text | Alerts & Disputes | `#FFFAFAF9` | `#DEDEDC` | 1.29:1 | 4.5:1 |
| HOME | dark | text | Mark read | `#FFEA580C` | `#D98C6C` | 1.34:1 | 4.5:1 |
| HOME | dark | icon | Icon(58519) | `#FFC2410C` | `#A5370A` | 1.29:1 | 3.0:1 |
| HOME | dark | text |  | `#FFC2410C` | `#A5370A` | 1.29:1 | 3.0:1 |
| HOME | dark | text | Alex Mensah | `#FFFAFAF9` | `#E7D6D1` | 1.35:1 | 4.5:1 |
| HOME | dark | text | 0245550101 · Greater Accra | `#FFA8A29E` | `#B46445` | 1.72:1 | 4.5:1 |
| HOME | dark | text | Display & Accessibility | `#FFFAFAF9` | `#F2E3DD` | 1.2:1 | 4.5:1 |
| HOME | dark | icon | Icon(61177) | `#FFA8A29E` | `#F1E3DD` | 2.01:1 | 3.0:1 |
| HOME | dark | text |  | `#FFA8A29E` | `#F1E3DD` | 2.01:1 | 3.0:1 |
| HOME | dark | text | Light | `#FFFAFAF9` | `#EDE1DC` | 1.23:1 | 4.5:1 |
| HOME | dark | text | Dark | `#FFFAFAF9` | `#EDE1DC` | 1.23:1 | 4.5:1 |
| HOME | dark | text | System | `#FFFAFAF9` | `#EDE1DC` | 1.23:1 | 4.5:1 |
| HOME | dark | icon | Icon(983582) | `#FFA8A29E` | `#DE9E62` | 1.1:1 | 3.0:1 |
| HOME | dark | text | 󰈞 | `#FFA8A29E` | `#DE9E62` | 1.1:1 | 3.0:1 |
| HOME | dark | text | Text size | `#FFFAFAF9` | `#DDDDDB` | 1.3:1 | 4.5:1 |
| HOME | dark | text | Default | `#FFFAFAF9` | `#FDBA74` | 1.61:1 | 4.5:1 |
| HOME | dark | text | Large | `#FFFAFAF9` | `#FDBA74` | 1.61:1 | 4.5:1 |
| HOME | dark | text | Extra large | `#FFFAFAF9` | `#FDBA74` | 1.61:1 | 4.5:1 |
| HOME | dark | icon | Icon(61782) | `#FFA8A29E` | `#CB9999` | 1.03:1 | 3.0:1 |
| HOME | dark | text |  | `#FFA8A29E` | `#CB9999` | 1.03:1 | 3.0:1 |
| HOME | dark | text | Reduce transparency | `#FFFAFAF9` | `#FEE2E2` | 1.17:1 | 4.5:1 |
| HOME | dark | icon | Icon(61932) | `#FFA8A29E` | `#B78B8A` | 1.18:1 | 3.0:1 |
| HOME | dark | text |  | `#FFA8A29E` | `#B78B8A` | 1.18:1 | 3.0:1 |
| HOME | dark | text | Reduce motion | `#FFFAFAF9` | `#FEE2E2` | 1.17:1 | 4.5:1 |
| HOME | dark | text | Hide balance when I sign in | `#FFFAFAF9` | `#C0BFBE` | 1.76:1 | 4.5:1 |
| HOME | dark | icon | Icon(984622) | `#FFA8A29E` | `#C0BFBE` | 1.37:1 | 3.0:1 |
| HOME | dark | text | 󰘮 | `#FFA8A29E` | `#C0BFBE` | 1.37:1 | 3.0:1 |
| HOME | dark | text | Change PIN | `#FFFAFAF9` | `#D6D5D4` | 1.4:1 | 4.5:1 |
| HOME | dark | icon | Icon(57695) | `#FFA8A29E` | `#166534` | 2.83:1 | 3.0:1 |
| HOME | dark | text |  | `#FFA8A29E` | `#166534` | 2.83:1 | 3.0:1 |
| HOME | dark | icon | Icon(61396) | `#FFA8A29E` | `#C0BFBE` | 1.37:1 | 3.0:1 |
| HOME | dark | text |  | `#FFA8A29E` | `#C0BFBE` | 1.37:1 | 3.0:1 |
| HOME | dark | text | Backend Server URL | `#FFFAFAF9` | `#C0BFBE` | 1.76:1 | 4.5:1 |
| HOME | dark | icon | Icon(57695) | `#FFA8A29E` | `#1D4ED8` | 2.66:1 | 3.0:1 |
| HOME | dark | text |  | `#FFA8A29E` | `#1D4ED8` | 2.66:1 | 3.0:1 |
| HOME | dark | text |  | `#FFEA580C` | `#2F2A27` | 3.98:1 | 4.5:1 |
| HOME | dark | text | Sign Out | `#FFEA580C` | `#2F2A27` | 3.98:1 | 4.5:1 |
| HOME | dark | text | Sign out from all devices | `#FFB91C1C` | `#431407` | 2.42:1 | 4.5:1 |
| HOME | dark | text | Settings | `#FFFAFAF9` | `#DEDEDC` | 1.29:1 | 4.5:1 |
| TRANSFERS | light | text | Check recipient | `#611C1917` | `#F5F5F4` | 2.36:1 | 4.5:1 |
| TRANSFERS | light | text | Review Transfer | `#611C1917` | `#DBDAD9` | 2.26:1 | 4.5:1 |
| HISTORY | light | text | All | `#FFFFFFFF` | `#EA580C` | 3.56:1 | 4.5:1 |
