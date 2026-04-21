# Functional Specification: Reason Code Selection for Vendor Change

| Field          | Value                                                                                   |
|----------------|-----------------------------------------------------------------------------------------|
| **Program**    | ZLOG_CHNGE_TRUCK_VEND                                                                   |
| **Module**     | Logistics / Transportation Management                                                   |
| **Version**    | 1.1                                                                                     |
| **Date**       | 21-Apr-2026                                                                             |
| **Status**     | Draft                                                                                   |
| **Reference**  | DOI: Reason Code Selection for Vendor Change / DOI (R01 – R18 Vendor Type Logic)       |
| **Related FS** | FS_Multiple_Vendor_Reassignment_Validation v1.1, FS_Same_Rate_Vendor_Change v1.2       |

---

> **CHANGE HISTORY**
>
> | Version | Date        | Author | Summary of Changes |
> |---------|-------------|--------|--------------------|
> | 1.0     | 21-Apr-2026 | —      | Initial draft      |
> | 1.1     | 21-Apr-2026 | —      | Code review incorporation: Open Item 7 (screen number conflict) escalated from 🟠 HIGH to 🔴 BLOCKING; note added that Screen 9006 is already allocated to delivery inclusion in `ZLOG_CHNGE_TRUCK_VEND_MOD` and must not be reused for the sub-reason popup. |

---

> **⚠️ DOI CLARIFICATION NOTE — Radio Button Reference**
>
> The DOI states: *"Changes to be done for 'Enhanced' radio button (p_rb2 RADIOBUTTON)."*
>
> In the current program, radio button `p_rb1` is labelled **Enhanced** (default selection) and `p_rb2` is labelled **Standard**. All functional requirements described in this FS apply exclusively to the **Enhanced path (`p_rb1`)**, which uses Screen 9000 and supports rate-rectification and vendor reassignment.
>
> **This interpretation must be confirmed with the Product Owner before development begins.** If the intent was to apply changes to the Standard path (`p_rb2`) instead, this FS and the Technical Specification must be revised accordingly.

---

## 1. Purpose

This document describes the functional requirements for the **Reason Code Selection for Vendor Change** enhancement to the custom program `ZLOG_CHNGE_TRUCK_VEND`.

The objective is to introduce a structured, pre-selection reason code and sub-reason code workflow into the Enhanced path (Screen 9000) of the program, before the user selects a replacement vendor for a shipment. The selected reason code governs which category of vendor (Global or Spot) is eligible for selection, and the vendor list displayed on screen is further restricted to only those vendors who are actively contracted and nominated for the shipment's logistics belt, material freight group, and validity date.

This enhancement replaces the existing implicit vendor list behaviour (where all vendors passing the rate table filter are shown) with an **explicit, reason-code-driven vendor selection workflow**, ensuring audit traceability and contractual compliance at the point of vendor reassignment.

---

## 2. Background and Context

### 2.1 Custom Program: ZLOG_CHNGE_TRUCK_VEND

`ZLOG_CHNGE_TRUCK_VEND` is the custom Truck Vendor Change program used by the Logistics team to manage reassignment of delivery, vehicle, and vendor against SAP shipments. The program operates in three modes:

| Radio Button | Label       | Description                                                                  |
|--------------|-------------|------------------------------------------------------------------------------|
| `p_rb1`      | Enhanced    | Shipment-level vendor / truck reassignment with rate validation (Screen 9000) |
| `p_rb2`      | Standard    | Delivery-level reassignment via Screen 9005                                  |
| `p_rb3`      | Bulk Upload | Mass reassignment via Excel file upload                                       |

### 2.2 Existing Vendor Selection Behaviour (Enhanced Path)

In the current implementation, when the Enhanced path is active and the rate-rectification feature is enabled:

- The Vendor / Carrier column (TDLNR) in the main ALV grid (Screen 9000) presents a programmatic dropdown populated from the custom rate-contract table `ZSCMLTCLANEVEN`.
- Eligible vendors are filtered using the shipment's logistics belt, material freight group, and current-date validity against `ZSCMLTCLANEVEN`, retaining only those with `STATUS = 'R'` (Ratified).
- After the user modifies the vendor and saves, Screen 9004 is triggered as a post-selection popup where the user enters a **vendor change reason code** (sourced from table `ZLOG_VEND_RES`).

### 2.3 Business Gap

The current design has two limitations:

1. **Reason code is captured after vendor selection** — The user first selects a vendor, saves, and only then is prompted for a reason code. This means the vendor list shown to the user is not yet filtered based on the reason for change, which can result in the user selecting a vendor that is not appropriate for their stated reason.

2. **No vendor-type segmentation** — There is no distinction between Global vendors and Spot vendors. All rate-contract-eligible vendors are shown together, regardless of whether the underlying business reason calls for a spot engagement or a permanent global re-assignment.

### 2.4 Enhancement Overview

This enhancement introduces a **Reason Code Checkbox** on Screen 9000. When selected, it triggers a two-step popup workflow:

1. **Step 1 — Reason Code Selection:** The user selects the primary reason for the vendor change from a list sourced from `ZLOG_VEND_RES`.
2. **Step 2 — Sub-Reason Selection:** Based on the reason code, a second popup is shown with supplementary sub-reasons sourced from a configuration parameter in `ZLOG_EXEC_VAR`.

Once reason and sub-reason are confirmed, the program determines whether the change is a **Spot** engagement (reason code `R01`) or a **Global** reassignment (all other reason codes), and the F4 help for the Vendor field then shows only the vendors belonging to the applicable category — further filtered by rate-contract eligibility from `ZSCMLTCLANEVEN`.

---

## 3. Scope

### 3.1 In Scope

- Addition of a **"Reason Code" checkbox** to Screen 9000 (Enhanced path, main ALV display).
- A **primary reason code selection popup** triggered on checkbox activation, sourcing values from `ZLOG_VEND_RES`.
- A **sub-reason selection popup** triggered after primary reason code selection, sourcing values from `ZLOG_EXEC_VAR` where parameter name = `ZSCM_REASSIGN_SUB_REASON`.
- **Vendor type classification** logic:
  - Reason code `R01` → Spot vendors (read from `ZLOG_EXEC_VAR` parameter `ZSCM_SPOT_VEND_REASSIGN`)
  - All other reason codes → Global vendors (read from `ZLOG_EXEC_VAR` parameter `ZSCM_GLOBAL_VEND_REASSIGN`)
- **Vendor eligibility filter** applied to the selected vendor list using `ZSCMLTCLANEVEN`, retaining only vendors whose contract record satisfies:
  - Belt matches the shipment's logistics belt (derived from route via `ZLOG_BELT_ROUTE`)
  - Material freight group matches the shipment's delivery items (derived via `VTTP` → `LIPS`)
  - Current system date falls within the contract validity period (`DATE_FROM` to `DATE_TO`)
  - `APPLEVEL = 'A2'`
  - `STATUS = 'R'`
- **F4 help on the Vendor field** (TDLNR) updated to display only the filtered eligible vendor list.
- On **SAVE**, the selected vendor is updated against the input shipment via `BAPI_SHIPMENT_CHANGE`.
- **Rate check logic modularisation** — confirmation that existing rate-validation logic is structured as discrete named functional modules (no new business rules; see Section 4.5).

### 3.2 Out of Scope

- Changes to the Standard path (`p_rb2`) or Bulk Upload path (`p_rb3`).
- Modification to the existing post-selection Screen 9004 reason code popup and its behaviour (it continues to apply when old vendor ≠ new vendor, independently of the pre-selection checkbox flow).
- Creation or maintenance of the `ZLOG_EXEC_VAR` parameter entries (`ZSCM_GLOBAL_VEND_REASSIGN`, `ZSCM_SPOT_VEND_REASSIGN`, `ZSCM_REASSIGN_SUB_REASON`) — these are configuration-time activities to be performed by the Basis / configuration team.
- Changes to `ZLOG_VEND_RES` master data maintenance.
- Modifications to VT02N or any other SAP transaction.

---

## 4. Functional Requirements

### FR-RC01 — Reason Code Checkbox on Screen 9000

A new **"Reason Code"** checkbox shall be added at the top of Screen 9000, visible when the Enhanced path is active. The checkbox shall be available before the user makes any changes to the ALV grid.

- The checkbox shall default to unchecked.
- Activating (checking) the checkbox triggers the primary reason code selection popup (FR-RC02).
- The selected reason code and sub-reason shall be retained and visible on the screen for the duration of the user session on Screen 9000, so the user can confirm their selection before proceeding to vendor selection.

### FR-RC02 — Primary Reason Code Selection Popup

When the "Reason Code" checkbox is activated, the program shall display a popup screen presenting all active reason code entries from the custom table `ZLOG_VEND_RES` as a selectable list.

- Each entry shall display the reason code and its description.
- The user must select exactly one reason code before confirming.
- The popup must provide a **Confirm** action and a **Cancel** action.
- If the user cancels, the checkbox reverts to unchecked state and no vendor type classification is performed.
- The selected reason code is stored in memory for use in subsequent processing steps (FR-RC03, FR-RC04, FR-RC05).

### FR-RC03 — Sub-Reason Code Selection Popup

Immediately after the user confirms the primary reason code selection (FR-RC02), the program shall display a second popup presenting sub-reason options.

- Sub-reason values are sourced from `ZLOG_EXEC_VAR` where parameter name (`NAME`) = `ZSCM_REASSIGN_SUB_REASON`. The `REMARKS` field of each entry is displayed as the sub-reason option text.
- The user must select exactly one sub-reason before confirming.
- The popup must provide a **Confirm** action and a **Cancel** action.
- If the user cancels the sub-reason popup, the entire reason code selection (primary and sub-reason) is discarded and the checkbox reverts to unchecked state.
- The selected sub-reason is stored in memory alongside the primary reason code.

### FR-RC04 — Vendor Type Classification Based on Reason Code

After the reason code is confirmed (FR-RC02 and FR-RC03 completed), the program classifies the vendor selection as one of two types:

| Condition | Vendor Type | Configuration Parameter in `ZLOG_EXEC_VAR` |
|-----------|-------------|---------------------------------------------|
| Reason code = `R01` | Spot Vendor | `NAME = ZSCM_SPOT_VEND_REASSIGN` |
| Any other reason code | Global Vendor | `NAME = ZSCM_GLOBAL_VEND_REASSIGN` |

The vendor codes listed in the `LIFNR` field of the applicable `ZLOG_EXEC_VAR` parameter entries form the **initial vendor candidate list** for the shipment.

### FR-RC05 — Vendor Eligibility Validation via Rate Contract Table

The initial vendor candidate list derived in FR-RC04 is further filtered by cross-referencing with the rate contract table `ZSCMLTCLANEVEN`. Only vendors satisfying **all** of the following conditions are retained in the final eligible vendor list:

| Criterion | Source | Rule |
|-----------|--------|------|
| Logistics Belt | `ZLOG_BELT_ROUTE` (via shipment route from `VTTK`) | Vendor's contract belt must match the shipment's belt |
| Material Freight Group | `LIPS` (via delivery from `VTTP`) | Vendor's contract `MFRGR` must match the delivery line item freight group |
| Date Validity | System date (`SY-DATUM`) | `ZSCMLTCLANEVEN-DATE_FROM` ≤ system date ≤ `ZSCMLTCLANEVEN-DATE_TO` |
| Application Level | `ZSCMLTCLANEVEN-APPLEVEL` | Must equal `'A2'` |
| Status | `ZSCMLTCLANEVEN-STATUS` | Must equal `'R'` (Ratified / Active) |

Vendor codes from the initial list that do not have a matching, valid entry in `ZSCMLTCLANEVEN` satisfying all the above conditions are excluded from the eligible vendor list.

> **Derivation of Belt:** The shipment number is used to read `VTTK` and obtain the route. The route is then used to look up the logistics belt in `ZLOG_BELT_ROUTE`.
>
> **Derivation of MFRGR:** The shipment number is used to read `VTTP` and obtain the associated delivery number (`VBELN`). The delivery number is then used to read `LIPS` and obtain the material freight group (`MFRGR`).

### FR-RC06 — F4 Help on Vendor Field Reflects Eligible Vendor List

The F4 help (value request help) on the Vendor / Carrier field (`TDLNR`) in the main ALV grid on Screen 9000 shall display only the vendors present in the final eligible vendor list (as determined in FR-RC05).

- Only after both the reason code (FR-RC02) and sub-reason (FR-RC03) have been selected and confirmed shall the filtered vendor list be available for F4 help.
- If the Reason Code checkbox has not been activated, the F4 help shall fall back to the existing dropdown behaviour (all vendors from `ZSCMLTCLANEVEN` passing the belt/MFRGR/date/status filter, without the ZLOG_EXEC_VAR pre-filter and without the `APPLEVEL = 'A2'` condition).
- If the eligible vendor list is empty after applying all filters, the F4 help displays no entries and the user is informed that no eligible vendors are available for the selected reason code and shipment combination.

### FR-RC07 — Save Behaviour

Upon the user clicking **SAVE** on Screen 9000 with a vendor change applied:

- The selected vendor code shall be updated against the input shipment using the standard BAPI `BAPI_SHIPMENT_CHANGE`.
- The previously-selected reason code (from the pre-selection popup) and the sub-reason shall be carried into the existing save handling and written to the shipment header field `ZZRES_DES`, consistent with the existing vendor change reason persistence logic.
- If the user has changed the vendor but did not activate the Reason Code checkbox, the existing post-selection Screen 9004 reason code prompt continues to apply (existing behaviour unchanged).

### FR-RC08 — Vendor Eligibility Validation at Save Time (Rate-Specific Reason Codes)

For reason codes associated with rate-specific re-assignments (specifically `R15` and `R18`), the existing validation at save time against `ZSCMLTCLANEVEN` (checking that the selected vendor is nominated for the shipment's belt) continues to apply. This existing validation is not removed or weakened by the pre-selection flow introduced in this feature.

### FR-RC09 — Rate Check Logic Modularisation (Confirmation)

The rate-validation logic within the Enhanced path (`p_rb1`) has been modularised into discrete, named functional modules within the program's class structure. This modularisation was defined and implemented as part of a prior specification. This FS confirms that the modular design remains the authoritative implementation; no further restructuring of rate check logic is required as part of this delivery.

---

## 5. Process Flow

```
User selects Enhanced mode (p_rb1) on selection screen
         │
         ▼
User enters Shipment Number → executes (F8)
         │
         ▼
START-OF-SELECTION
  └── go_assign->select_data( )  ← derives Belt, MFRGR, eligible vendor list
         │
         ▼
Screen 9000 — Main ALV grid displayed
  ┌──────────────────────────────────────────────────────────┐
  │  [✓] Reason Code    [Reason Code Display: __ - _______] │
  │  [Sub-Reason Display: _____________________________ ]    │
  │  ALV Grid: Shipment / Truck / Vendor (F4-enabled)        │
  └──────────────────────────────────────────────────────────┘
         │
         ├── [User checks "Reason Code" checkbox]
         │         │
         │         ▼
         │   Popup 1: Reason Code Selection
         │   (Values from ZLOG_VEND_RES)
         │         │
         │         ├── [Cancel] → Checkbox reverts to unchecked
         │         │
         │         └── [Confirm: R01 / R13 / R15 / ...]
         │                   │
         │                   ▼
         │             Popup 2: Sub-Reason Selection
         │             (REMARKS from ZLOG_EXEC_VAR
         │              NAME = ZSCM_REASSIGN_SUB_REASON)
         │                   │
         │                   ├── [Cancel] → Both popups discarded;
         │                   │             Checkbox reverts to unchecked
         │                   │
         │                   └── [Confirm Sub-Reason]
         │                             │
         │                             ▼
         │                   Determine vendor type:
         │                   R01 → ZSCM_SPOT_VEND_REASSIGN
         │                   Others → ZSCM_GLOBAL_VEND_REASSIGN
         │                             │
         │                             ▼
         │                   Read candidate vendors from
         │                   ZLOG_EXEC_VAR (NAME = <type>)
         │                             │
         │                             ▼
         │                   Filter by ZSCMLTCLANEVEN:
         │                   Belt + MFRGR + Date Validity
         │                   + APPLEVEL='A2' + STATUS='R'
         │                             │
         │                             ├── [No eligible vendors]
         │                             │   → Inform user; vendor F4 empty
         │                             │
         │                             └── [Eligible vendors found]
         │                                 → F4 on TDLNR shows only these
         │
User selects vendor from F4 help in ALV grid
         │
         ▼
User clicks SAVE
         │
         ▼
[Vendor changed and reason pre-selected via checkbox]
  └── Update shipment via BAPI_SHIPMENT_CHANGE
  └── Write reason code + sub-reason to ZZRES_DES

[Vendor changed but checkbox was NOT used]
  └── Existing Screen 9004 post-selection reason prompt applies
  └── Existing Screen 9004 validation for R15/R18 applies
         │
         ▼
Save complete
```

---

## 6. User Interface Changes

### 6.1 Screen 9000 — Reason Code Checkbox and Display Area

**Current state (before enhancement):**

```
┌─ Screen 9000 ──────────────────────────────────────────────────────────────┐
│                                                                            │
│  [ALV Grid: Shipment | Delivery | Truck No. | Vendor (TDLNR) | ...]       │
│                                                                            │
└────────────────────────────────────────────────────────────────────────────┘
```

**After enhancement:**

```
┌─ Screen 9000 ──────────────────────────────────────────────────────────────┐
│                                                                            │
│  [✓] Reason Code   Selected: R13 - Rate Issue         ◄── NEW             │
│      Sub-Reason:   Carrier Route Optimization         ◄── NEW             │
│                                                                            │
│  [ALV Grid: Shipment | Delivery | Truck No. | Vendor (TDLNR) | ...]       │
│                   (F4 now shows filtered vendor list when reason set)      │
│                                                                            │
└────────────────────────────────────────────────────────────────────────────┘
```

The checkbox and the reason code / sub-reason display labels appear above the ALV grid area.

### 6.2 Popup Screen — Primary Reason Code Selection

A modal popup dialog appears when the Reason Code checkbox is activated. It displays a dropdown or list box labelled **"Select Reason Code"** populated with all entries from `ZLOG_VEND_RES` (code + description). The popup contains **Confirm** and **Cancel** buttons.

### 6.3 Popup Screen — Sub-Reason Selection

A second modal popup dialog appears after the primary reason code is confirmed. It displays a dropdown or list box labelled **"Select Sub-Reason"** populated with the `REMARKS` values from `ZLOG_EXEC_VAR` where `NAME = ZSCM_REASSIGN_SUB_REASON`. The popup contains **Confirm** and **Cancel** buttons.

---

## 7. Data and Source Information

### 7.1 ZLOG_VEND_RES — Reason Code Master

| Logical Name       | Description                                                  |
|--------------------|--------------------------------------------------------------|
| Reason Code        | Short code identifying the reason (e.g., `R01`, `R13`, `R15`) |
| Reason Description | Human-readable description of the reason code                |

This table is the master source for the primary reason code selection popup. All active entries are presented to the user without filtering. Maintenance of entries is a configuration-time activity outside the scope of this feature.

### 7.2 ZLOG_EXEC_VAR — Vendor Lists and Sub-Reason Configuration

| Parameter Name              | Purpose                                          |
|-----------------------------|--------------------------------------------------|
| `ZSCM_GLOBAL_VEND_REASSIGN` | List of Global vendor codes (`LIFNR` field)      |
| `ZSCM_SPOT_VEND_REASSIGN`   | List of Spot vendor codes (`LIFNR` field)         |
| `ZSCM_REASSIGN_SUB_REASON`  | Sub-reason descriptions (`REMARKS` field)         |

Both vendor list parameters (`ZSCM_GLOBAL_VEND_REASSIGN` and `ZSCM_SPOT_VEND_REASSIGN`) must be created and maintained in `ZLOG_EXEC_VAR` before this feature can be used. Population of these parameters is a prerequisite configuration activity. The `ZSCM_REASSIGN_SUB_REASON` parameter must similarly be populated with at least one `REMARKS` entry.

> **Blocking Prerequisite:** The above three parameter entries must exist and be populated in the target SAP system before development testing or UAT can be performed. See Section 10 (Open Items).

### 7.3 ZSCMLTCLANEVEN — Rate Contract / Eligibility Table

| Field        | Description                                               |
|--------------|-----------------------------------------------------------|
| `BELT`       | Logistics belt identifier                                 |
| `MFRGR`      | Material freight group                                    |
| `CARRIER`    | Vendor / Carrier code                                     |
| `DATE_FROM`  | Contract validity start date                              |
| `DATE_TO`    | Contract validity end date                                |
| `APPLEVEL`   | Application level — must be `'A2'` to qualify            |
| `STATUS`     | Status — must be `'R'` (Ratified / Active) to qualify    |

> **New Condition vs Existing Logic:** The existing vendor dropdown logic filters `ZSCMLTCLANEVEN` by Belt, MFRGR, date validity, and `STATUS = 'R'`. This feature **adds the `APPLEVEL = 'A2'` condition** as an additional filter, applied when the Reason Code checkbox is active.

### 7.4 Derivation Tables

| Derivation Needed | Input | Intermediate | Source Table |
|-------------------|-------|--------------|--------------|
| Logistics Belt    | Shipment No. | Route (from `VTTK`) | `ZLOG_BELT_ROUTE` |
| Material Freight Group | Shipment No. | Delivery No. (`VBELN` from `VTTP`) | `LIPS` (field: `MFRGR`) |

---

## 8. Error and Message Handling

| Situation | Message Type | Message Text |
|-----------|--------------|--------------|
| User activates Reason Code checkbox but cancels the primary reason code popup | — (no message) | Checkbox silently reverts to unchecked |
| User confirms primary reason code but cancels the sub-reason popup | — (no message) | Checkbox silently reverts to unchecked; primary reason code selection is discarded |
| No eligible vendors found after applying all filters (FR-RC05) | Informational (I) | No eligible vendors found for the selected reason code and shipment combination. |
| User attempts to save with vendor changed but no reason code selected (checkbox unchecked, old vendor ≠ new vendor) | (Existing behaviour) | Existing Screen 9004 prompt is triggered |
| Route or Belt cannot be derived for the shipment | Warning (W) | Belt could not be determined for Shipment &1. Vendor list may not be filtered correctly. |
| MFRGR cannot be derived for the shipment | Warning (W) | Material freight group could not be determined for Shipment &1. Vendor list may not be filtered correctly. |
| Reason code selected on Screen 9004 (post-selection, R15/R18) does not match the rate contract | Error (E) | Existing message: "Selected Carrier &1 is not nominated for this belt" (existing behaviour, unchanged) |

> **Note on message class and numbers:** Message texts above are functional definitions. Actual SAP message class and message numbers must be confirmed during technical implementation.

---

## 9. Assumptions

1. The `ZLOG_EXEC_VAR` parameter entries `ZSCM_GLOBAL_VEND_REASSIGN`, `ZSCM_SPOT_VEND_REASSIGN`, and `ZSCM_REASSIGN_SUB_REASON` will be created and populated in the target SAP system prior to UAT.
2. The `ZLOG_VEND_RES` table is already populated with valid reason codes in the target system.
3. The `ZSCMLTCLANEVEN` table is actively maintained with current contract data (belt, MFRGR, carrier, dates, APPLEVEL, and STATUS).
4. The `LIFNR` field in `ZLOG_EXEC_VAR` stores vendor codes in the same format (with or without leading zeros) as the carrier field in `ZSCMLTCLANEVEN`. Any required alpha conversion is handled in the technical layer.
5. A shipment may have deliveries belonging to more than one MFRGR. In such cases, the eligibility check is performed across all MFRGR values found on the shipment's delivery line items, and a vendor must qualify for at least one MFRGR to be included.
6. The rate check modularisation (as referenced in FR-RC09) is already implemented in the codebase and is not affected by this feature.
7. The existing post-selection Screen 9004 reason code prompt is not removed by this feature. When the Reason Code checkbox pre-selection flow is used and the reason code is already known before save, the post-selection prompt behaviour must be clarified with the Product Owner (see Open Items, OI-4).

---

## 10. Open Items

> **⚠️ Items marked 🔴 BLOCKING must be resolved before development starts. Items marked 🟠 HIGH must be resolved before code review. Items marked 🟡 MEDIUM should be resolved before UAT.**

| # | Item | Owner | Status | Priority |
|---|------|-------|--------|----------|
| 0 | **DOI Scope Confirmation:** Confirm with the Product Owner that changes are intended for the Enhanced path (`p_rb1`, Screen 9000) and not the Standard path (`p_rb2`, Screen 9005). Update DOI to remove the ambiguous parenthetical `(p_rb2 RADIOBUTTON)`. | Product Owner | Open | 🔴 BLOCKING |
| 1 | **ZLOG_EXEC_VAR Parameter Creation:** Confirm that `ZSCM_GLOBAL_VEND_REASSIGN`, `ZSCM_SPOT_VEND_REASSIGN`, and `ZSCM_REASSIGN_SUB_REASON` parameter entries are created and populated in the target SAP system. This is a prerequisite for both development testing and UAT. | Basis / Configuration | Open | 🔴 BLOCKING |
| 2 | **ZLOG_VEND_RES Population:** Confirm that the reason codes to be used (including `R01` for spot vendor classification) exist in `ZLOG_VEND_RES` in the target system. | Configuration | Open | 🔴 BLOCKING |
| 3 | **ZSCMLTCLANEVEN — APPLEVEL Field:** Confirm that the `APPLEVEL` field exists in `ZSCMLTCLANEVEN` and that `'A2'` is the correct value for active rate-ratified contracts. Confirm that existing data in the target system has this field populated. | Developer / Business | Open | 🔴 BLOCKING |
| 4 | **Post-Selection Screen 9004 Interaction:** Clarify expected behaviour when the user uses the pre-selection Reason Code checkbox flow: (a) Should Screen 9004 still appear after save even though a reason code was already captured pre-selection? (b) If both flows are active, which reason code takes precedence? The recommended approach is to suppress Screen 9004 when a reason code has already been confirmed via the checkbox — but this must be confirmed with the Product Owner. | Product Owner | Open | 🟠 HIGH |
| 5 | **Multi-MFRGR Shipments:** Confirm business rule when a shipment's deliveries span more than one material freight group. Should the vendor be required to be eligible for ALL MFRGR values, or ANY? This determines the filtering logic in the eligibility check. | Business | Open | 🟠 HIGH |
| 6 | **Rate Check Modularisation Verification:** Confirm via code inspection (SE38 / SE24) that the nine rate-check methods (`get_reason_code`, `handle_same_rate_logic`, `perform_rate_validation`, `calculate_freight_rate`, `determine_interchange_vendor`, `handle_rate_error`, `update_shipment_header`, `apply_special_procedure`, `update_ship_flag_log`) are all present and intact in class `lcl_change_truck_vend`. Document finding. | Developer | Open | 🔴 BLOCKING |
| 7 | **Screen Number for New Popups:** Confirm screen numbers for the two new popup screens (primary reason code and sub-reason). **Screen 9006 is already allocated to delivery inclusion logic in the `ZLOG_CHNGE_TRUCK_VEND_MOD` include and must NOT be reused.** The sub-reason popup screen must use a number confirmed free via SE51 (suggested: 9008 subject to verification). The primary reason code popup screen may use the next available number after 9008. The Technical Specification must be updated to reflect the confirmed numbers before development begins. | Developer | Open | 🔴 BLOCKING |
| 8 | **BAPI_SHIPMENT_CHANGE Usage:** Confirm that `BAPI_SHIPMENT_CHANGE` is the correct and authorised BAPI for updating the vendor (carrier) on the shipment header, and that it is already used in the existing save logic (or is a new call required). | Developer | Open | 🟠 HIGH |

---

## 11. Acceptance Criteria

> **How to read this table:** Each criterion must be independently verifiable. Steps marked "Positive" test that the feature works correctly. Steps marked "Negative" test that the feature rejects or handles invalid input correctly. Steps marked "Regression" verify that existing functionality is unaffected.

| # | Type | Criterion | Verification Steps |
|---|------|-----------|-------------------|
| 1 | Positive | A "Reason Code" checkbox is visible at the top of Screen 9000 when the Enhanced path is executed with a valid shipment number. | Execute Enhanced mode; verify checkbox is present above the ALV grid. |
| 2 | Positive | Activating the "Reason Code" checkbox triggers a popup displaying all reason codes from `ZLOG_VEND_RES` with code and description. | Check the checkbox; verify popup appears with the complete list of reason codes. |
| 3 | Positive | Selecting a reason code and confirming the primary popup triggers a second popup displaying sub-reason options sourced from `ZLOG_EXEC_VAR` where `NAME = ZSCM_REASSIGN_SUB_REASON`. | Select any reason code; confirm; verify second popup appears with REMARKS-based sub-reason options. |
| 4 | Positive | After confirming both popups, the selected reason code and sub-reason are displayed on Screen 9000 above the ALV grid. | Confirm both popups; verify the display area on Screen 9000 shows the chosen code and description. |
| 5 | Positive | When reason code `R01` is selected, the F4 help on the Vendor field displays only vendor codes from `ZLOG_EXEC_VAR` parameter `ZSCM_SPOT_VEND_REASSIGN`, further filtered by `ZSCMLTCLANEVEN` (Belt, MFRGR, date validity, APPLEVEL=`'A2'`, STATUS=`'R'`). | Select R01; trigger F4 on the Vendor field; verify only spot vendors eligible for the shipment's belt and MFRGR are displayed. |
| 6 | Positive | When any reason code other than `R01` is selected, the F4 help on the Vendor field displays only vendor codes from `ZLOG_EXEC_VAR` parameter `ZSCM_GLOBAL_VEND_REASSIGN`, further filtered by the same `ZSCMLTCLANEVEN` criteria. | Select R13 (or any non-R01 code); trigger F4 on the Vendor field; verify only global vendors eligible for the shipment are displayed. |
| 7 | Positive | Selecting an eligible vendor from the F4 list and clicking SAVE successfully updates the shipment's vendor and persists the reason code to `ZZRES_DES`. | Select vendor, save; verify shipment header in VT02N shows updated carrier and reason description. |
| 8 | Negative | Cancelling the primary reason code popup (Step 1) reverts the checkbox to unchecked with no error, and no reason code is stored. | Activate checkbox; click Cancel on popup; verify checkbox is unchecked and no reason code is displayed. |
| 9 | Negative | Cancelling the sub-reason popup (Step 2) discards both the primary reason code and sub-reason, and reverts the checkbox to unchecked. | Select a reason code; confirm; click Cancel on sub-reason popup; verify checkbox is unchecked and no selections are shown. |
| 10 | Negative | If no eligible vendors remain after applying all filters (ZLOG_EXEC_VAR list ∩ ZSCMLTCLANEVEN eligibility = empty), an informational message is displayed and the Vendor F4 shows no entries. | Create a test scenario where no vendor in the candidate list passes ZSCMLTCLANEVEN check; activate checkbox; verify informational message and empty F4 list. |
| 11 | Regression | The existing Standard path (`p_rb2`) is not affected: select Standard, enter a valid shipment, execute; verify Screen 9005 displays correctly as before. | Execute Standard path; compare ALV output with pre-change baseline. |
| 12 | Regression | The existing Bulk Upload path (`p_rb3`) is not affected: select Bulk Upload, provide a valid file, execute; verify processing completes with the same messages as before. | Execute Bulk Upload with a test file; compare results with pre-change baseline. |
| 13 | Regression | The existing Screen 9004 post-selection reason code prompt continues to fire when a user changes the vendor on Screen 9000 **without** activating the Reason Code checkbox. | Do not check the Reason Code checkbox; change the vendor in the ALV; click SAVE; verify Screen 9004 appears. |
| 14 | Regression | The existing rate-check validation for R15/R18 at save time (checking selected carrier against `ZSCMLTCLANEVEN` for the shipment's belt) continues to function correctly. | Select R15 or R18 as reason code; choose a vendor not nominated for the belt; verify the existing carrier-not-nominated error is shown. |
| 15 | Regression | The rate check methods (`get_reason_code`, `handle_same_rate_logic`, etc.) within the Enhanced path continue to function correctly and are not disrupted by the new checkbox flow. | Execute a full save via p_rb1 with a rate-relevant vendor change; verify rate check outcome matches expected pre-change behaviour. |

---

## 12. Negative Test Scenarios

| # | Scenario | Input | Expected Behaviour |
|---|----------|-------|--------------------|
| N1 | Vendor F4 activated before Reason Code checkbox is set | Do not check checkbox; click F4 on TDLNR | Existing vendor dropdown from `ZSCMLTCLANEVEN` (without `APPLEVEL='A2'` filter and without ZLOG_EXEC_VAR pre-filter) is shown — existing fall-back behaviour |
| N2 | `ZSCM_REASSIGN_SUB_REASON` parameter has no entries | All REMARKS for this parameter deleted from `ZLOG_EXEC_VAR` | Sub-reason popup appears with an empty list; user cannot confirm; popup provides only Cancel to abort the flow |
| N3 | Vendor from F4 is selected but no longer eligible at save time (data changed between F4 and SAVE) | Rare race condition scenario | Existing save-time validation for R15/R18 should catch this; for other reason codes, document expected behaviour with the Product Owner (OI-4) |
| N4 | Shipment has no route in `VTTK` | Route = initial | Belt cannot be derived; warn user (FR section 8); F4 list may be empty |
| N5 | Shipment has no delivery items in `VTTP` / `LIPS` | No VBELN or MFRGR found | MFRGR cannot be derived; warn user; eligibility check may result in empty vendor list |
| N6 | Same vendor is re-selected (no change) | User selects same vendor as already assigned | Screen 9004 should not fire (existing logic: only if old ≠ new); pre-selection flow should similarly not mandate reason code if no change is made |
