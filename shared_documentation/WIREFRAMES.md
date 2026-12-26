# CareSeva Lite — UI/UX Wireframes & Design System

## Design System Tokens

| Token | Value | Usage |
|---|---|---|
| Primary | `#0B57D0` (Deep Medical Blue) | Primary CTAs, active tabs, queue hero badge |
| Primary Container | `#E8F0FE` | Subtle highlights, chips |
| Secondary | `#0E7C7B` (Clinical Teal) | Accents, verified badges, QR frames |
| Background | `#F5F8FC` (Soft Off-White) | Scaffold background |
| Surface / Card | `#FFFFFF` | Cards, sheets, bottom bar |
| Success | `#16803C` / `#E6F4EA` | Clinic Open, Completed, Connected |
| Warning | `#B45309` / `#FEF3C7` | Queue Paused, Skipped, Reconnecting |
| Error | `#C62828` / `#FDECEC` | Clinic Closed, Cancelled, Offline |
| Text Primary | `#0F172A` | Headlines, queue numbers |
| Text Secondary | `#475569` | Metadata, helper copy |

Typography: `Plus Jakarta Sans` / system geometric sans fallback (no runtime download required to fail offline), tabular numerals (`FontFeature.tabularFigures()`) for all queue numbers and wait times.

---

## A. CareSeva Doctor App Wireframes

### 1. Dashboard Tab
```text
┌────────────────────────────────────┐
│ Good morning, Dr. Sharma     [●]   │  ← Realtime status dot
│ Sunrise Family Clinic              │
│ ID: CS-7K4M92  [Copy]  [QR]        │
├────────────────────────────────────┤
│ ┌────────────────────────────────┐ │
│ │ ● CLINIC OPEN   [Close Clinic] │ │
│ │ Queue Active   [Pause Queue]   │ │
│ └────────────────────────────────┘ │
│ ┌────────┐ ┌────────┐ ┌──────────┐ │
│ │  24    │ │  11    │ │   12     │ │
│ │ Booked │ │  Done  │ │ Waiting  │ │
│ └────────┘ └────────┘ └──────────┘ │
│ ┌────────────────────────────────┐ │
│ │ NOW CONSULTING                 │ │
│ │ #12  Ananya Verma   [Complete] │ │
│ │      Booked 09:42 AM           │ │
│ ├────────────────────────────────┤ │
│ │ NEXT IN QUEUE                  │ │
│ │ #13  Rohan Patel  [Call Next →]│ │
│ └────────────────────────────────┘ │
│ Quick Actions                      │
│ [Manage Queue] [Appointments]      │
│ [Clinic QR]    [Share Clinic]      │
└────────────────────────────────────┘
│ Dashboard │ Queue │ Appts │ Clinic │
└────────────────────────────────────┘
```

### 2. Live Queue Tab
```text
┌────────────────────────────────────┐
│ Live Queue             [Pause/▶]   │
│ Bookings: Accepting ▾  [Cap 24/40] │
├────────────────────────────────────┤
│ ┌────────────────────────────────┐ │
│ │   #12  CONSULTING              │ │
│ │   Ananya Verma • +91 98***     │ │
│ │ [✓ Complete] [Skip] [Cancel]   │ │
│ └────────────────────────────────┘ │
│ ┌────────────────────────────────┐ │
│ │      CALL NEXT PATIENT (#13)   │ │  ← Prominent primary button
│ └────────────────────────────────┘ │
│ Waiting (12)                       │
│ [#13] Rohan Patel   09:48  [⋮]     │
│ [#14] Meera Nair    09:51  [⋮]     │
│ Skipped (1)                        │
│ [#09] Vikram Rao    [Recall]       │
└────────────────────────────────────┘
```

### 3. Appointments Tab
- Segmented filter: `Today` | `Upcoming` | `Completed` | `Cancelled`
- Each card: Queue #, Patient Name, Date/Time, Status Pill, tap for details sheet (Call/Skip/Recall/Cancel if applicable).
- Header toggle: `Accepting Bookings` / `Bookings Paused` + capacity badge (`24 / 40`).

### 4. Clinic Profile Tab
- Clinic summary card, Doctor info, Working hours, Days, Avg duration, Max capacity.
- Actions: `View Clinic QR & Share Link`, `Edit Clinic Settings`, `Edit Doctor Profile`, `Sign Out`.

---

## B. CareSeva Patient App Wireframes

### 1. Home Tab (Connect to a Clinic)
```text
┌────────────────────────────────────┐
│ Hello, Rajesh                      │
│ No more waiting rooms.             │
├────────────────────────────────────┤
│ ┌────────────────────────────────┐ │
│ │   [QR ICON]  Scan Clinic QR    │ │  ← Prominent primary action
│ │   Point camera at clinic code  │ │
│ └────────────────────────────────┘ │
│ ┌────────────────────────────────┐ │
│ │  [ID ICON]  Enter Clinic ID    │ │  ← Prominent secondary action
│ │  e.g. CS-7K4M92                │ │
│ └────────────────────────────────┘ │
│ Your Active Appointment            │
│ ┌────────────────────────────────┐ │
│ │ Sunrise Family Clinic   [LIVE] │ │
│ │ Your #18 • Now #12 • ~30 min   │ │
│ └────────────────────────────────┘ │
│ Recent Sanctuaries                 │
│ > Sunrise Family Clinic   [OPEN]   │
│ > City Dental Care       [CLOSED]  │
└────────────────────────────────────┘
│ Home  │  Appointments  │  Profile  │
└────────────────────────────────────┘
```

### 2. Clinical Sanctuary (Primary Patient Experience)
```text
┌────────────────────────────────────┐
│ ←  Clinical Sanctuary      [●Live] │
├────────────────────────────────────┤
│ Sunrise Family Clinic     [● OPEN] │
│ Dr. A. Sharma • General Physician  │
│ 14 MG Road, Bengaluru • 09:00–19:00│
│ ID: CS-7K4M92                      │
├────────────────────────────────────┤
│ ┌────────────────────────────────┐ │
│ │       CURRENTLY CONSULTING     │ │
│ │              #12               │ │
│ │ ────────────────────────────── │ │
│ │  12 waiting   │   ~60 min est* │ │
│ └────────────────────────────────┘ │
│  (If booked: MY TOKEN CARD)        │
│ ┌────────────────────────────────┐ │
│ │ YOUR QUEUE #18   [WAITING]     │ │
│ │ 5 patients ahead • ~25 min*    │ │
│ │ [Track Live]   [Cancel Booking]│ │
│ └────────────────────────────────┘ │
│                                    │
│ ┌────────────────────────────────┐ │
│ │       BOOK APPOINTMENT         │ │  ← Oversized high-contrast button
│ └────────────────────────────────┘ │
│ *Estimated wait is approximate and │
│  may change.                       │
└────────────────────────────────────┘
```

### 3. Live Queue Tracking Screen
- Large animated current token `#12` vs your token `#18`
- Visual progress bar / stepper (`Booked → Waiting → Your Turn → Completed`)
- Patients ahead count & approximate wait time
- Live / Reconnecting / Offline banner with last-updated time
- Cancel appointment button (with confirmation dialog)

### 4. Booking Confirmation Screen
- Checkmark success hero, Clinic Name, Doctor Name, Patient Name
- Oversized Queue Number card (`#18`), Date, Current Token, Patients Ahead, Approximate Wait
- Actions: `Track Live Queue`, `Back to Sanctuary`
