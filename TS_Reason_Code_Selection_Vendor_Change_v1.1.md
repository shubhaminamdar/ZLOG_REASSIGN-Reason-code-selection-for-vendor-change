# Technical Specification: Reason Code Selection for Vendor Change

| Field            | Value                                                                                     |
|------------------|-------------------------------------------------------------------------------------------|
| **Program**      | ZLOG_CHNGE_TRUCK_VEND                                                                     |
| **Module**       | Logistics / Transportation Management                                                     |
| **Version**      | 1.1                                                                                       |
| **Date**         | 21-Apr-2026                                                                               |
| **Status**       | Draft                                                                                     |
| **Reference FS** | FS_Reason_Code_Selection_Vendor_Change v1.1                                               |

---

> **CHANGE HISTORY**
>
> | Version | Date        | Author | Summary of Changes |
> |---------|-------------|--------|--------------------|
> | 1.0     | 21-Apr-2026 | —      | Initial draft      |
> | 1.1     | 21-Apr-2026 | —      | Code review incorporation: Screen 9006 conflict resolved — sub-reason popup screen number changed from 9006 to 9008 throughout (CH-RC04, CH-RC07, transport list, GUI objects); OI-3/OI-4 escalated from 🟠 HIGH to 🔴 BLOCKING; note added in Section 1.1 that Screen 9006 is already occupied by delivery inclusion logic. |

---

> **⚠️ OPEN ITEMS — Must be resolved before build begins**
>
> | # | Item | Owner | Priority |
> |---|------|-------|----------|
> | OI-0 | **DOI Scope:** Confirm that all changes target the Enhanced path (`p_rb1`, Screen 9000) and not the Standard path (`p_rb2`). | Product Owner | 🔴 BLOCKING |
> | OI-1 | **ZLOG_EXEC_VAR Configuration:** Confirm that parameter entries `ZSCM_GLOBAL_VEND_REASSIGN`, `ZSCM_SPOT_VEND_REASSIGN`, and `ZSCM_REASSIGN_SUB_REASON` exist and are populated in the target SAP system before development testing. | Basis / Config | 🔴 BLOCKING |
> | OI-2 | **ZSCMLTCLANEVEN — APPLEVEL Field:** Confirm the field `APPLEVEL` exists in `ZSCMLTCLANEVEN` via SE11 in the target system and that `'A2'` is the correct qualifying value. Check whether existing data is populated in this field. | Developer | 🔴 BLOCKING |
> | OI-3 | **Screen Numbers:** Screen 9006 is already in use within `ZLOG_CHNGE_TRUCK_VEND` (delivery inclusion logic in `ZLOG_CHNGE_TRUCK_VEND_MOD`). The sub-reason popup is assigned to Screen 9008 in this TS (v1.1). Confirm via SE51 that Screen 9008 and the primary reason code screen (9007) are not in use within the program before development begins. If occupied, assign the next available numbers and update this TS accordingly. | Developer | 🔴 BLOCKING |
> | OI-4 | **Screen 9004 Suppression:** Confirm with Product Owner whether Screen 9004 should be suppressed when the Reason Code checkbox pre-selection flow has already captured a reason code before save. | Product Owner | 🔴 BLOCKING |
> | OI-5 | **Multi-MFRGR Shipments:** Confirm business rule (ANY vs ALL MFRGR match required) for vendor eligibility when a shipment spans multiple material freight groups. | Business | 🟠 HIGH |
> | OI-6 | **Alpha Conversion:** Confirm whether vendor codes in `ZLOG_EXEC_VAR-LIFNR` require alpha conversion (`CONVERSION_EXIT_ALPHA_INPUT`) before comparison with `ZSCMLTCLANEVEN-CARRIER` — consistent with the conversion already applied in the existing `USER_COMMAND_9004` module. | Developer | 🟠 HIGH |
> | OI-7 | **Rate Check Methods Verification:** Confirm via SE38/SE24 that all nine rate-check methods are present in `lcl_change_truck_vend` in the target system. Document finding before delivery. | Developer | 🔴 BLOCKING |
> | OI-8 | **Message Class/Numbers:** Confirm message class (`ZLOG` or other) and assign specific message numbers for each new message (empty vendor list, belt not found, MFRGR not found). | Developer | 🟠 HIGH |

---

## 1. System Architecture

### 1.1 Program Structure — ZLOG_CHNGE_TRUCK_VEND

The program is an ABAP report structured across five includes:

```
ZLOG_CHNGE_TRUCK_VEND            (Main Report — INITIALIZATION, AT SELECTION-SCREEN,
                                   START-OF-SELECTION, screen PBO/PAI modules)
 ├── ZLOG_CHNGE_TRUCK_VEND_TOP       (Global types, data declarations, constants)
 ├── ZLOG_CHNGE_TRUCK_VEND_SEL       (Selection screen definitions)
 ├── ZLOG_CHNGE_TRUCK_VEND_CLS       (Local class definitions and implementations:
 │                                     lcl_change_truck_vend, lcl_event_reciever;
 │                                     Screen 9004 PBO/PAI modules)
 └── ZLOG_CHNGE_TRUCK_VEND_MOD       (Screen 9005/9006 modules; lcl_main class)
```

> **⚠️ Screen Allocation Note (v1.1):** Screen 9006 is already occupied by delivery inclusion logic in `ZLOG_CHNGE_TRUCK_VEND_MOD`. It must **not** be reused for any new popup. The sub-reason popup introduced by this feature is assigned to **Screen 9008** (see CH-RC04). Verify Screen 9007 and Screen 9008 are both free via SE51 before development begins (OI-3).

### 1.2 Existing Enhanced Path Execution Flow

```
START-OF-SELECTION (p_rb1 = 'X')
  └── go_assign->select_data( )
        ├── SELECT from VTTK  → gw_exec_var, route
        ├── SELECT from ZLOG_BELT_ROUTE → belt
        ├── SELECT from VTTP  → delivery numbers
        ├── SELECT from LIPS  → MFRGR
        ├── SELECT from ZSCMLTCLANEVEN → eligible carriers → gt_dropdown
        └── SELECT from ZLOG_EXEC_VAR  → gw_exec_var (rate-rectification flag)
  └── CALL SCREEN 9000

Screen 9000 — MODULE display_data OUTPUT
  └── go_grid->set_drop_down_table( gt_dropdown )   [if exec_var active]
  └── go_grid->set_table_for_first_display( gt_final )

USER_COMMAND_9000 INPUT — WHEN 'SAVE'
  └── detect vendor change (old ≠ new TDLNR)
  └── IF lw_vres_c = 1 AND old ≠ new  →  CALL SCREEN 9004
  └── go_assign->get_reason_code( )
  └── go_assign->handle_same_rate_logic( )
  └── go_assign->perform_rate_validation( )
  └── go_assign->determine_interchange_vendor( )
  └── go_assign->handle_rate_error( )
  └── go_assign->update_shipment_header( )
  └── go_assign->apply_special_procedure( )
  └── go_assign->update_ship_flag_log( )

Screen 9004 — MODULE status_9004 OUTPUT
  └── go_assign->fill_vendor_reason( )   [populates gt_values from ZLOG_VEND_RES]

USER_COMMAND_9004 INPUT — WHEN 'OKAY'
  └── validate gw_vend_res against gt_values
  └── IF R15 or R18 → validate carrier against ZSCMLTCLANEVEN
  └── LEAVE TO SCREEN 0
```

### 1.3 Change Summary for This Feature

| Change ID | Include / Artifact          | Description |
|-----------|-----------------------------|-------------|
| CH-RC01   | `ZLOG_CHNGE_TRUCK_VEND_TOP` | New global variables: `gw_reason_pre` (pre-selected reason code), `gw_subreason_pre` (sub-reason), `gv_rc_checkbox` (checkbox flag), `gt_exec_vend` (filtered vendor internal table), new local type `gty_exec_vend` |
| CH-RC02   | `ZLOG_CHNGE_TRUCK_VEND_CLS` | New method `build_vendor_list` on `lcl_change_truck_vend`: reads vendor candidates from `ZLOG_EXEC_VAR` based on reason code, applies `ZSCMLTCLANEVEN` eligibility filter (including `APPLEVEL = 'A2'`), rebuilds `gt_dropdown` |
| CH-RC03   | `ZLOG_CHNGE_TRUCK_VEND_CLS` | New method `fill_sub_reason` on `lcl_change_truck_vend`: reads `ZLOG_EXEC_VAR` where `NAME = ZSCM_REASSIGN_SUB_REASON`, populates VRM values for sub-reason popup field |
| CH-RC04   | `ZLOG_CHNGE_TRUCK_VEND_CLS` | New **Screen 9008** PBO (`STATUS_9008 OUTPUT`) and PAI (`USER_COMMAND_9008 INPUT`) modules — Sub-Reason Selection popup *(screen number updated from 9006 in v1.0; Screen 9006 is already in use — see OI-3)* |
| CH-RC05   | `ZLOG_CHNGE_TRUCK_VEND_CLS` | New Screen 9007 PBO (`STATUS_9007 OUTPUT`) and PAI (`USER_COMMAND_9007 INPUT`) modules — Primary Reason Code Selection popup (reuses `fill_vendor_reason` for value population) |
| CH-RC06   | `ZLOG_CHNGE_TRUCK_VEND`     | Update `MODULE display_data OUTPUT` (Screen 9000): add checkbox field and reason/sub-reason display elements; register checkbox field change event |
| CH-RC07   | `ZLOG_CHNGE_TRUCK_VEND`     | Update `USER_COMMAND_9000 INPUT`: handle checkbox activation event — trigger Screen 9007 (primary reason code), then Screen 9008 (sub-reason), then call `build_vendor_list`, refresh ALV dropdown |
| CH-RC08   | `ZLOG_CHNGE_TRUCK_VEND`     | Update `USER_COMMAND_9000 INPUT` — SAVE handling: if `gv_rc_checkbox = 'X'`, carry `gw_reason_pre` into `gw_header-zzres_des` and optionally suppress Screen 9004 (pending OI-4) |
| CH-RC09   | `ZLOG_CHNGE_TRUCK_VEND_CLS` | Rate check modularisation — **confirmation only**, no new changes to existing nine methods |

> **Screen number guidance:** Screen 9007 is assigned to the primary reason code popup. Screen 9008 is assigned to the sub-reason popup. Both must be verified as unused via SE51 (OI-3). Screen 9006 is already occupied and must not be used. If 9007 or 9008 are also found to be occupied, the next available numbers must be used and this TS updated accordingly.

---

## 2. Detailed Changes

### CH-RC01 — ZLOG_CHNGE_TRUCK_VEND_TOP: New Global Declarations

**Location:** Include `ZLOG_CHNGE_TRUCK_VEND_TOP`, appended after existing global data declarations.

**New local type** (added within the existing `TYPES` block or immediately after):

```abap
TYPES: BEGIN OF gty_exec_vend,
         name   TYPE rvari_vnam,
         numb   TYPE tvarv_numb,
         lifnr  TYPE lifnr,
         active TYPE char1,
       END OF gty_exec_vend.
```

> **Field names in `ZLOG_EXEC_VAR`:** The field used to store vendor codes is `LIFNR`. Confirm the exact field name and data element via SE11 in the target system before writing code referencing this field (OI-1).

**New global data declarations:**

```abap
DATA: gv_rc_checkbox   TYPE flag,          " 'X' = Reason Code checkbox is active
      gw_reason_pre    TYPE char80,        " Pre-selected reason code (code - description)
      gw_subreason_pre TYPE char80,        " Pre-selected sub-reason (REMARKS value)
      gt_exec_vend     TYPE STANDARD TABLE OF gty_exec_vend,
      gw_exec_vend     TYPE gty_exec_vend,
      gw_subreason     TYPE char80.        " Screen field for sub-reason popup VRM
```

---

### CH-RC02 — ZLOG_CHNGE_TRUCK_VEND_CLS: New Method `build_vendor_list`

**Location:** Include `ZLOG_CHNGE_TRUCK_VEND_CLS`, inside `CLASS lcl_change_truck_vend IMPLEMENTATION`.

**Method declaration** (add to the `PUBLIC SECTION` of `lcl_change_truck_vend` definition):

```abap
METHODS build_vendor_list
  EXPORTING ev_empty TYPE abap_bool.
```

**Method implementation logic (pseudo-code outline):**

```abap
METHOD build_vendor_list.
  " 1. Determine which ZLOG_EXEC_VAR parameter to read based on pre-selected reason code
  "    Extract 3-char code from gw_reason_pre (first token before ' - ')
  "    IF code = 'R01' → lv_exec_name = 'ZSCM_SPOT_VEND_REASSIGN'
  "    ELSE             → lv_exec_name = 'ZSCM_GLOBAL_VEND_REASSIGN'

  " 2. Read vendor candidate list from ZLOG_EXEC_VAR
  "    SELECT name numb lifnr active FROM zlog_exec_var
  "      WHERE name = lv_exec_name AND active = 'X'
  "    → populate lt_cand_vend

  " 3. Apply alpha conversion to each LIFNR entry (OI-6)

  " 4. Derive belt range for the current shipment
  "    (already in gt_belt_route from select_data; reuse)
  "    Build lr_belt range from gt_belt_route

  " 5. Apply ZSCMLTCLANEVEN eligibility filter
  "    SELECT belt mfrgr carrier date_from date_to
  "      FROM zscmltclaneven
  "      WHERE belt    IN lr_belt
  "        AND mfrgr   = gt_rate-mfrgr        " for all entries in MFRGR list
  "        AND date_from LE sy-datum
  "        AND date_to   GE sy-datum
  "        AND status    = 'R'
  "        AND applevel  = 'A2'               " NEW condition vs existing logic
  "    → populate lt_eligible

  " 6. Cross-reference: retain only candidates that exist in lt_eligible
  "    LOOP AT lt_cand_vend
  "      READ TABLE lt_eligible WITH KEY carrier = lw_cand-lifnr
  "      IF found → APPEND to lt_filtered

  " 7. Rebuild gt_dropdown from lt_filtered
  "    REFRESH gt_dropdown.
  "    LOOP AT lt_filtered
  "      gw_dropdown-handle = '1'
  "      gw_dropdown-value  = lw_filtered-lifnr
  "      APPEND gw_dropdown TO gt_dropdown

  " 8. If gt_dropdown is empty → ev_empty = abap_true, else ev_empty = abap_false
ENDMETHOD.
```

**Key design notes:**

- The method reuses `gt_belt_route` (already populated in `select_data`) to avoid re-reading `VTTK` and `ZLOG_BELT_ROUTE`.
- The method reuses `gt_rate` (the MFRGR-belt combination table already built in `select_data`) to avoid re-reading `VTTP` and `LIPS`.
- After `build_vendor_list` executes, the caller must call `go_grid->set_drop_down_table( gt_dropdown )` to push the new dropdown into the ALV grid. The grid must also be refreshed.
- The `APPLEVEL = 'A2'` filter is **new** and is only applied when this method is invoked (i.e., when the checkbox is active). The existing `select_data` method which runs at Screen 9000 load time does **not** receive this additional filter and continues to use only `STATUS = 'R'` — preserving the existing fall-back dropdown behaviour when the checkbox is not used.

---

### CH-RC03 — ZLOG_CHNGE_TRUCK_VEND_CLS: New Method `fill_sub_reason`

**Location:** Include `ZLOG_CHNGE_TRUCK_VEND_CLS`, inside `CLASS lcl_change_truck_vend IMPLEMENTATION`.

**Method declaration** (add to the `PUBLIC SECTION` of `lcl_change_truck_vend` definition):

```abap
METHODS fill_sub_reason.
```

**Method implementation logic:**

```abap
METHOD fill_sub_reason.
  TYPES: BEGIN OF lty_sub_reason,
           name    TYPE rvari_vnam,
           numb    TYPE tvarv_numb,
           active  TYPE char1,
           remarks TYPE textr,
         END OF lty_sub_reason.

  DATA: lt_sub_reason  TYPE STANDARD TABLE OF lty_sub_reason,
        lw_sub_reason  TYPE lty_sub_reason,
        lw_val         TYPE vrm_value,
        lt_sub_values  TYPE STANDARD TABLE OF vrm_value.

  CONSTANTS: lc_sub_name TYPE rvari_vnam VALUE 'ZSCM_REASSIGN_SUB_REASON'.

  REFRESH lt_sub_values.
  CLEAR gw_subreason.

  SELECT name numb active remarks
    FROM zlog_exec_var CLIENT SPECIFIED
    INTO TABLE lt_sub_reason
    WHERE mandt  = sy-mandt
      AND name   = lc_sub_name
      AND active = 'X'.

  IF sy-subrc = 0.
    SORT lt_sub_reason BY numb.
    LOOP AT lt_sub_reason INTO lw_sub_reason.
      CLEAR lw_val.
      lw_val-key  = lw_sub_reason-numb.
      lw_val-text = lw_sub_reason-remarks.
      APPEND lw_val TO lt_sub_values.
    ENDLOOP.
  ENDIF.

  CALL FUNCTION 'VRM_SET_VALUES'
    EXPORTING
      id              = 'GW_SUBREASON'
      values          = lt_sub_values
    EXCEPTIONS
      id_illegal_name = 1
      OTHERS          = 2.
  IF sy-subrc <> 0.
    MESSAGE ID sy-msgid TYPE sy-msgty NUMBER sy-msgno
            WITH sy-msgv1 sy-msgv2 sy-msgv3 sy-msgv4.
  ENDIF.
ENDMETHOD.
```

**Design notes:**

- The screen field bound to this VRM call is `GW_SUBREASON` — a global variable declared in CH-RC01 (`gw_subreason TYPE char80`), placed on the sub-reason popup screen (Screen 9008).
- The method structure mirrors the existing `fill_vendor_reason` method pattern for consistency.

---

### CH-RC04 — ZLOG_CHNGE_TRUCK_VEND_CLS: Screen 9008 PBO/PAI Modules (Sub-Reason Popup)

**Location:** Include `ZLOG_CHNGE_TRUCK_VEND_CLS`, appended after the existing `MODULE status_9004` and `MODULE user_command_9004` blocks.

> **Screen Number Change (v1.1):** This screen was originally proposed as Screen 9006 in v1.0. Screen 9006 is already allocated to delivery inclusion logic in `ZLOG_CHNGE_TRUCK_VEND_MOD` and must not be reused. The sub-reason popup is now assigned to **Screen 9008**. Verify availability via SE51 before creation (OI-3).

#### Screen 9008 Properties

| Property      | Value                                    |
|---------------|------------------------------------------|
| Screen Number | 9008 *(confirm availability — see OI-3)* |
| Screen Type   | Modal Dialog Box                         |
| Short Text    | Sub-Reason Selection                     |
| Next Screen   | 0                                        |

#### Screen 9008 Elements

| Element Name  | Type    | Field Name     | Description                    |
|---------------|---------|----------------|--------------------------------|
| `GW_SUBREASON`| Listbox | `GW_SUBREASON` | VRM-driven sub-reason dropdown |

#### PBO Module — Screen 9008

```abap
MODULE status_9008 OUTPUT.
  SET PF-STATUS 'S9008'.
  SET TITLEBAR  'T9008'.

  IF go_assign IS BOUND.
    CALL METHOD go_assign->fill_sub_reason( ).
  ENDIF.
ENDMODULE.
```

**GUI Status `S9008`** and **Title Bar `T9008`** must be created in SE41:

| Object        | Name    | Description / Title Text |
|---------------|---------|--------------------------|
| GUI Status    | `S9008` | OK/Cancel buttons; no menu |
| Title Bar     | `T9008` | Sub-Reason Selection      |

GUI Status `S9008` must contain at minimum:

| Function Code | Description | Key |
|---------------|-------------|-----|
| `OKAY`        | Confirm     | Enter / F5 |
| `CANCEL`      | Cancel      | F12 |

#### PAI Module — Screen 9008

```abap
MODULE user_command_9008 INPUT.
  CASE sy-ucomm.
    WHEN 'OKAY'.
      IF gw_subreason IS INITIAL.
        MESSAGE s000(zlog) WITH 'Please select a sub-reason.' DISPLAY LIKE 'E'.  " << confirm msg
        LEAVE TO SCREEN 9008.
      ENDIF.
      gw_subreason_pre = gw_subreason.
      LEAVE TO SCREEN 0.

    WHEN 'CANCEL'.
      CLEAR: gw_subreason, gw_subreason_pre.
      gv_rc_checkbox = abap_false.
      LEAVE TO SCREEN 0.
  ENDCASE.
ENDMODULE.
```

---

### CH-RC05 — ZLOG_CHNGE_TRUCK_VEND_CLS: Screen 9007 PBO/PAI Modules (Primary Reason Code Popup)

**Location:** Include `ZLOG_CHNGE_TRUCK_VEND_CLS`, appended after the Screen 9008 modules.

> **OI-3 Dependency:** Confirm screen number 9007 is not already in use within `ZLOG_CHNGE_TRUCK_VEND` via SE51.

#### Screen 9007 Properties

| Property      | Value                                    |
|---------------|------------------------------------------|
| Screen Number | 9007 *(confirm availability — see OI-3)* |
| Screen Type   | Modal Dialog Box                         |
| Short Text    | Reason Code Selection                    |
| Next Screen   | 0                                        |

#### Screen 9007 Elements

| Element Name  | Type    | Field Name   | Description                       |
|---------------|---------|--------------|-----------------------------------|
| `GW_VEND_RES` | Listbox | `GW_VEND_RES`| VRM-driven reason code dropdown   |

> **Reuse of `GW_VEND_RES`:** The existing global field `gw_vend_res TYPE char80` (already used by Screen 9004) is reused here. The existing `fill_vendor_reason` method already populates the VRM values for this field. No new screen field or method is required for the primary reason code popup.

#### PBO Module — Screen 9007

```abap
MODULE status_9007 OUTPUT.
  SET PF-STATUS 'S9007'.
  SET TITLEBAR  'T9007'.

  IF go_assign IS BOUND.
    CALL METHOD go_assign->fill_vendor_reason( ).  " reuse existing method
  ENDIF.
ENDMODULE.
```

**GUI Status `S9007`** and **Title Bar `T9007`**:

| Object     | Name    | Description / Title Text |
|------------|---------|--------------------------|
| GUI Status | `S9007` | OK/Cancel buttons        |
| Title Bar  | `T9007` | Select Reason Code        |

Function codes for `S9007`:

| Function Code | Description | Key   |
|---------------|-------------|-------|
| `OKAY`        | Confirm     | Enter |
| `CANCEL`      | Cancel      | F12   |

#### PAI Module — Screen 9007

```abap
MODULE user_command_9007 INPUT.
  CASE sy-ucomm.
    WHEN 'OKAY'.
      IF gw_vend_res IS INITIAL.
        MESSAGE s000(zlog) WITH 'Please select a reason code.' DISPLAY LIKE 'E'.  " << confirm msg
        LEAVE TO SCREEN 9007.
      ENDIF.
      " Capture the full reason text (code - description) into gw_reason_pre
      READ TABLE gt_values INTO DATA(lw_val) WITH KEY key = gw_vend_res.
      IF sy-subrc = 0.
        CONCATENATE lw_val-key '-' lw_val-text INTO gw_reason_pre SEPARATED BY space.
      ENDIF.
      LEAVE TO SCREEN 0.
      " Caller (USER_COMMAND_9000) will next call SCREEN 9008 for sub-reason

    WHEN 'CANCEL'.
      CLEAR: gw_vend_res, gw_reason_pre.
      gv_rc_checkbox = abap_false.
      LEAVE TO SCREEN 0.
  ENDCASE.
ENDMODULE.
```

---

### CH-RC06 — ZLOG_CHNGE_TRUCK_VEND: Screen 9000 — Checkbox and Display Elements

**Location:** The Screen 9000 dynpro must be modified in SE51 to add three new screen elements above the existing ALV container control:

| Element Name      | Type     | Field Name        | Description                                        |
|-------------------|----------|-------------------|----------------------------------------------------|
| `GV_RC_CHECKBOX`  | Checkbox | `GV_RC_CHECKBOX`  | "Reason Code" checkbox; bound to global `gv_rc_checkbox` |
| `GW_REASON_PRE`   | Output   | `GW_REASON_PRE`   | Display field: selected reason code (code - desc)  |
| `GW_SUBREASON_PRE`| Output   | `GW_SUBREASON_PRE`| Display field: selected sub-reason text            |

Labels (text elements to create):

| Text Element | Text              |
|--------------|-------------------|
| `text-110`   | `Reason Code`     |
| `text-111`   | `Sub-Reason`      |

The checkbox field `GV_RC_CHECKBOX` must have a **function code** assigned (e.g., `'RCCB'`) so that checking or unchecking it sends the PAI event to `USER_COMMAND_9000`.

The display fields `GW_REASON_PRE` and `GW_SUBREASON_PRE` are output-only (no input enabled). They are positioned to the right of or below the checkbox.

**Update `MODULE display_data OUTPUT`** (Main program, Screen 9000 PBO):

In the existing `MODULE display_data OUTPUT`, no structural change to the ALV instantiation is required. However, if the checkbox value (`gv_rc_checkbox`) is set, the output fields `gw_reason_pre` and `gw_subreason_pre` will be auto-populated at PBO time from the global variables set by the popup flows.

---

### CH-RC07 — ZLOG_CHNGE_TRUCK_VEND: USER_COMMAND_9000 — Checkbox Event Handling

**Location:** Main program `ZLOG_CHNGE_TRUCK_VEND`, inside `MODULE user_command_9000 INPUT`.

**Add handling for the new function code `'RCCB'`** (checkbox activation):

```abap
WHEN 'RCCB'.
  IF gv_rc_checkbox = abap_true.
    " User just checked the box → trigger reason code popup flow
    CLEAR: gw_vend_res, gw_reason_pre,
           gw_subreason, gw_subreason_pre.

    " Step 1: Primary reason code selection (Screen 9007)
    CALL SCREEN 9007 STARTING AT 10 3.

    IF gv_rc_checkbox = abap_false.
      " User cancelled; checkbox already reverted in Screen 9007 PAI
      LEAVE TO SCREEN 9000.
    ENDIF.

    " Step 2: Sub-reason selection (Screen 9008)
    CALL SCREEN 9008 STARTING AT 10 3.

    IF gv_rc_checkbox = abap_false.
      " User cancelled sub-reason; entire flow discarded in Screen 9008 PAI
      LEAVE TO SCREEN 9000.
    ENDIF.

    " Both confirmed → build filtered vendor list
    DATA(lv_empty) TYPE abap_bool.
    IF go_assign IS BOUND.
      CALL METHOD go_assign->build_vendor_list
        IMPORTING ev_empty = lv_empty.
    ENDIF.

    IF lv_empty = abap_true.
      MESSAGE i000(zlog) WITH                                 " << confirm message
        'No eligible vendors found for selected reason code and shipment.'.
    ELSE.
      " Refresh ALV dropdown with new vendor list
      CALL METHOD go_grid->set_drop_down_table
        EXPORTING it_drop_down = gt_dropdown.
      CALL METHOD go_grid->refresh_table_display
        EXCEPTIONS finished = 1 OTHERS = 2.
    ENDIF.

  ELSE.
    " User unchecked the box → revert to default dropdown
    CLEAR: gw_reason_pre, gw_subreason_pre,
           gw_vend_res, gw_subreason.

    " Rebuild the original dropdown (all eligible from ZSCMLTCLANEVEN, STATUS='R')
    IF go_assign IS BOUND.
      CALL METHOD go_assign->select_data.    " or a dedicated method to rebuild gt_dropdown only
    ENDIF.

    CALL METHOD go_grid->set_drop_down_table
      EXPORTING it_drop_down = gt_dropdown.
    CALL METHOD go_grid->refresh_table_display
      EXCEPTIONS finished = 1 OTHERS = 2.
  ENDIF.
```

> **Design note:** The `select_data` call on uncheck rebuilds `gt_dropdown` from `ZSCMLTCLANEVEN` using the existing filter (Belt, MFRGR, date validity, `STATUS='R'`, without `APPLEVEL='A2'`). If calling the full `select_data` has undesirable side effects (re-reading and re-sorting all data), a more focused private method `rebuild_dropdown` should be extracted from `select_data` for this purpose. This refactoring should be evaluated during implementation.

---

### CH-RC08 — ZLOG_CHNGE_TRUCK_VEND: USER_COMMAND_9000 — SAVE Handling Update

**Location:** Main program `ZLOG_CHNGE_TRUCK_VEND`, inside `MODULE user_command_9000 INPUT`, `WHEN 'SAVE'` block.

**Existing logic (unchanged):**

```abap
IF lw_vres_c EQ 1.
  CLEAR: lw_final, gw_header-zzres_des, gw_vend_can.
  READ TABLE lt_final_o INTO lw_final INDEX 1.
  IF sy-subrc EQ 0.
    IF lw_final-tdlnr NE <gfs_final>-tdlnr.
      CALL SCREEN 9004 STARTING AT 10 3.    " ← existing Screen 9004
      ...
    ENDIF.
  ENDIF.
ENDIF.
```

**Required change** — before the `CALL SCREEN 9004` statement, check whether the pre-selection flow already captured a reason code:

```abap
IF lw_vres_c EQ 1.
  CLEAR: lw_final, gw_header-zzres_des, gw_vend_can.
  READ TABLE lt_final_o INTO lw_final INDEX 1.
  IF sy-subrc EQ 0.
    IF lw_final-tdlnr NE <gfs_final>-tdlnr.

      " NEW: if reason code was pre-selected via checkbox, use it directly
      IF gv_rc_checkbox = abap_true AND gw_reason_pre IS NOT INITIAL.
        gw_reason = gw_reason_pre.
        " OI-4: Confirm with PO whether Screen 9004 should be skipped here.
        " Conditional skip (recommended):
        " CALL SCREEN 9004 only if checkbox was NOT used (see comment below)
      ELSE.
        CALL SCREEN 9004 STARTING AT 10 3.   " existing post-selection prompt
        IF gw_vend_can EQ abap_true.
          " ... existing cancel handling ...
          RETURN.
        ENDIF.
      ENDIF.

      IF gw_reason IS NOT INITIAL.
        gw_header-zzres_des = gw_reason.
      ENDIF.
    ENDIF.
  ENDIF.

  IF gw_header-zzres_des IS NOT INITIAL.
    CLEAR lw_vendres.
    lw_vendres = gw_header-zzres_des.
    EXPORT lw_vendres TO MEMORY ID 'ZZRES_DES'.
  ENDIF.
ENDIF.
```

> **OI-4 Note:** The block above conditionally skips Screen 9004 when the checkbox pre-selection flow was used. This is the **recommended approach**, but it must be confirmed with the Product Owner (OI-4). If the Product Owner requires both flows to run independently, the `IF gv_rc_checkbox` branch must be removed and Screen 9004 must always fire.

---

### CH-RC09 — Rate Check Modularisation (Confirmation)

**Status:** No code changes are required. The nine rate-check methods listed below are confirmed as present in `lcl_change_truck_vend` in the `ZLOG_CHNGE_TRUCK_VEND_CLS` include:

| Method                      | Purpose                                                                      |
|-----------------------------|------------------------------------------------------------------------------|
| `get_reason_code`           | Extracts the 3-character code from the reason description string             |
| `handle_same_rate_logic`    | Sets original vendor for R13/R16; sets premium flag for R15/R18             |
| `perform_rate_validation`   | Guards single rate-check execution per save cycle                            |
| `calculate_freight_rate`    | Entry point for freight rate calculation; delegates to `validate_rate`       |
| `determine_interchange_vendor` | Interchange detection resolved within `validate_rate`                    |
| `handle_rate_error`         | Rate error handling — PNC email and error message                            |
| `update_shipment_header`    | Writes condition record or preserves old vendor values for interchange       |
| `apply_special_procedure`   | Assigns PTPK / PREM special procedure for R15/R18 only                      |
| `update_ship_flag_log`      | Writes TFN flag status for R13; skipped for R16                              |

> **OI-7 — Developer must verify** that all nine methods above are present in the class in the **target SAP system** before delivery. If any is missing, that method must be created before this feature is transported.

---

## 3. Data Dictionary Reference

### 3.1 Table: ZLOG_VEND_RES

| Field      | Data Element | Type  | Description                        |
|------------|--------------|-------|------------------------------------|
| `RES_CODE` | —            | CHAR  | Reason code key (e.g. `R01`, `R13`) |
| `RES_CODD` | —            | CHAR  | Reason code description             |

Accessed in the existing `fill_vendor_reason` method (reused for Screen 9007 PBO). No structural changes required.

### 3.2 Table: ZLOG_EXEC_VAR

| Field     | Data Element    | Type    | Description                        |
|-----------|-----------------|---------|------------------------------------|
| `NAME`    | `RVARI_VNAM`    | CHAR30  | Parameter name (key)               |
| `NUMB`    | `TVARV_NUMB`    | NUMC3   | Sequence number (key)              |
| `ACTIVE`  | `ZACTIVE_FLAG`  | CHAR1   | Active flag — only `'X'` entries used |
| `REMARKS` | `TEXTR`         | CHAR    | Sub-reason text (for `ZSCM_REASSIGN_SUB_REASON`) |
| `LIFNR`   | `LIFNR`         | CHAR10  | Vendor code (for vendor list parameters) |

> **Note on `LIFNR` field:** Confirm via SE11 that `LIFNR` is the exact field name in `ZLOG_EXEC_VAR` for storing vendor codes. If the field stores values without leading zeros, apply `CONVERSION_EXIT_ALPHA_INPUT` before comparing against `ZSCMLTCLANEVEN-CARRIER` (OI-6).

**Configuration requirements** (prerequisite — not created by this development):

| Parameter Name              | `NAME` Value                | Content in `LIFNR`           |
|-----------------------------|-----------------------------|------------------------------|
| Global Vendor List          | `ZSCM_GLOBAL_VEND_REASSIGN` | One entry per global vendor code |
| Spot Vendor List            | `ZSCM_SPOT_VEND_REASSIGN`   | One entry per spot vendor code |
| Sub-Reason Descriptions     | `ZSCM_REASSIGN_SUB_REASON`  | One entry per sub-reason (`REMARKS`) |

### 3.3 Table: ZSCMLTCLANEVEN

| Field       | Type  | Description                                    | Role in New Logic                          |
|-------------|-------|------------------------------------------------|--------------------------------------------|
| `BELT`      | CHAR  | Logistics belt                                 | Match against shipment's belt              |
| `MFRGR`     | CHAR  | Material freight group                         | Match against delivery MFRGR               |
| `CARRIER`   | CHAR  | Vendor / carrier code                          | Cross-ref with ZLOG_EXEC_VAR vendor list   |
| `DATE_FROM` | DATS  | Contract valid from                            | `<= SY-DATUM`                              |
| `DATE_TO`   | DATS  | Contract valid to                              | `>= SY-DATUM`                              |
| `STATUS`    | CHAR1 | `'R'` = Ratified / Active                      | Filter: must be `'R'`                      |
| `APPLEVEL`  | CHAR2 | Application level                              | **New filter:** must be `'A2'` (OI-2)      |

> **APPLEVEL Field — OI-2 Dependency:** The `APPLEVEL` field must be verified via SE11 before this select is written. If it does not exist in the table in the target system, the filter cannot be applied and this requirement must be re-discussed with the business.

### 3.4 Derivation Chain for Belt and MFRGR

```
Input: Shipment Number (lv_tknum from s_tknum-low)
  │
  ├── SELECT VTTK WHERE TKNUM = lv_tknum
  │     → Field: ROUTE
  │
  ├── SELECT ZLOG_BELT_ROUTE WHERE ROUTE = VTTK-ROUTE
  │     → Field: BELT  →  used to build lr_belt range
  │
  ├── SELECT VTTP WHERE TKNUM = lv_tknum
  │     → Field: VBELN (delivery number)
  │
  └── SELECT LIPS WHERE VBELN = VTTP-VBELN
        → Field: MFRGR  →  used to filter ZSCMLTCLANEVEN
```

Both derivation steps are **already performed** in the existing `select_data` method (`gt_belt_route` and `gt_rate` internal tables). The `build_vendor_list` method reuses these populated tables rather than re-reading the database.

---

## 4. Affected SAP Objects and Transport

| Object Type   | Object Name / Description                                  | Change Type  |
|---------------|------------------------------------------------------------|--------------|
| Program       | `ZLOG_CHNGE_TRUCK_VEND`                                    | Changed      |
| Include       | `ZLOG_CHNGE_TRUCK_VEND_TOP`                                | Changed (new types and data declarations) |
| Include       | `ZLOG_CHNGE_TRUCK_VEND_CLS`                                | Changed (new methods, new screen modules) |
| Screen        | `ZLOG_CHNGE_TRUCK_VEND` — Screen 9000                      | Changed (new checkbox and display elements) |
| Screen        | `ZLOG_CHNGE_TRUCK_VEND` — Screen 9007 (primary reason code popup) | New     |
| Screen        | `ZLOG_CHNGE_TRUCK_VEND` — Screen 9008 (sub-reason popup)  | New *(was 9006 in v1.0 — changed due to conflict)* |
| GUI Status    | `S9007` in `ZLOG_CHNGE_TRUCK_VEND`                         | New          |
| GUI Status    | `S9008` in `ZLOG_CHNGE_TRUCK_VEND`                         | New *(was S9006 in v1.0)* |
| Title Bar     | `T9007` in `ZLOG_CHNGE_TRUCK_VEND`                         | New          |
| Title Bar     | `T9008` in `ZLOG_CHNGE_TRUCK_VEND`                         | New *(was T9006 in v1.0)* |
| Text Elements | `text-110`, `text-111` in `ZLOG_CHNGE_TRUCK_VEND`          | New          |
| Custom Table  | `ZLOG_EXEC_VAR`                                            | Read-only (no structural change) |
| Custom Table  | `ZLOG_VEND_RES`                                            | Read-only (no structural change) |
| Custom Table  | `ZSCMLTCLANEVEN`                                           | Read-only (no structural change) |
| Message Class | To be confirmed — new messages for empty vendor list, belt/MFRGR warnings | New messages (if class exists) |

All changed and new objects must be collected into a single **Workbench Transport Request** in the development system.

---

## 5. Error and Message Handling

| # | Situation | ABAP Handling | Message Class / Text |
|---|-----------|---------------|----------------------|
| 1 | No eligible vendors after applying all filters (`gt_dropdown` empty) | `MESSAGE i000(zlog) WITH '...'` in `USER_COMMAND_9000` after `build_vendor_list` returns `ev_empty = abap_true` | ZLOG / new — confirm number |
| 2 | User confirms Screen 9007 without selecting a reason code | `MESSAGE s000(zlog) WITH '...' DISPLAY LIKE 'E'` in `USER_COMMAND_9007`, then `LEAVE TO SCREEN 9007` | ZLOG / new — confirm number |
| 3 | User confirms Screen 9008 without selecting a sub-reason | `MESSAGE s000(zlog) WITH '...' DISPLAY LIKE 'E'` in `USER_COMMAND_9008`, then `LEAVE TO SCREEN 9008` | ZLOG / new — confirm number |
| 4 | Belt cannot be derived (no route in VTTK or no match in ZLOG_BELT_ROUTE) | `MESSAGE w000(zlog) WITH 'Belt could not be determined for Shipment' lv_tknum '.'` in `build_vendor_list` — execution continues with empty belt range; eligible list may be empty | ZLOG / new — confirm number |
| 5 | MFRGR cannot be derived (no VTTP entries or no LIPS entries) | `MESSAGE w000(zlog) WITH 'MFRGR could not be determined for Shipment' lv_tknum '.'` in `build_vendor_list` — execution continues; eligible list may be empty | ZLOG / new — confirm number |
| 6 | `ZLOG_EXEC_VAR` parameter not found (NAME not populated) | If SELECT returns no entries: treat as empty vendor candidate list; proceed to ZSCMLTCLANEVEN filter which yields empty result; inform user via case 1 above | No new message — falls through to empty list message |
| 7 | `ZSCMLTCLANEVEN` returns no entries (APPLEVEL / STATUS filter removes all) | Falls through to empty vendor list; handled by case 1 | No new message |
| 8 | `VRM_SET_VALUES` fails in `fill_sub_reason` | Propagate existing message via `MESSAGE ID sy-msgid TYPE sy-msgty NUMBER sy-msgno` (consistent with `fill_vendor_reason` pattern) | Existing ABAP message |
| 9 | Screen 9004 rate-check validation (R15/R18) — carrier not nominated | Existing: `MESSAGE lv_msg TYPE 'S' DISPLAY LIKE 'E'` + `LEAVE TO SCREEN 9004` | Existing — no change |

> **Note on message numbers:** All `s000(zlog)` / `i000(zlog)` / `w000(zlog)` references above are placeholders. Each distinct new message requires its own message number in the confirmed message class. Using number `000` for all is not valid in production code.

---

## 6. Test Scenarios

| # | Type | Scenario | Steps | Expected Result |
|---|------|----------|-------|-----------------|
| 1 | Positive | Full happy-path flow — Reason Code R13 | Execute Enhanced mode; check Reason Code checkbox; select R13; confirm; select sub-reason; confirm; F4 on vendor; select eligible vendor; SAVE | Screen 9007 and 9008 appear in sequence; after confirmation, F4 on TDLNR shows only global vendors eligible for the belt; save updates shipment and writes reason to ZZRES_DES |
| 2 | Positive | Spot vendor flow — Reason Code R01 | Execute Enhanced mode; check checkbox; select R01; confirm; confirm sub-reason; F4 | F4 shows only spot vendors from ZSCM_SPOT_VEND_REASSIGN, filtered by ZSCMLTCLANEVEN |
| 3 | Negative | Cancel on Screen 9007 (primary reason) | Check checkbox; click Cancel on Screen 9007 | Checkbox reverts to unchecked; no reason stored; vendor F4 falls back to original dropdown |
| 4 | Negative | Cancel on Screen 9008 (sub-reason) | Check checkbox; select reason; confirm; click Cancel on Screen 9008 | Checkbox reverts to unchecked; both reason and sub-reason cleared |
| 5 | Negative | Confirm primary reason without selecting | Open Screen 9007; click Confirm without selecting | Error message; user stays on Screen 9007 |
| 6 | Negative | Empty eligible vendor list | Configure test so no vendor in ZLOG_EXEC_VAR passes ZSCMLTCLANEVEN filter | Informational message; F4 on vendor shows empty list |
| 7 | Negative | Uncheck checkbox after selection | Check checkbox and complete both popups; then uncheck checkbox | gw_reason_pre, gw_subreason_pre cleared; gt_dropdown rebuilt from original ZSCMLTCLANEVEN filter (no APPLEVEL filter); grid refreshed |
| 8 | Regression | Existing vendor dropdown when checkbox not used | Execute Enhanced mode; do NOT check checkbox; trigger F4 on vendor | Existing dropdown from ZSCMLTCLANEVEN (STATUS='R' only, no APPLEVEL filter) is shown — existing behaviour unchanged |
| 9 | Regression | Screen 9004 fires when checkbox not used | Change vendor without using checkbox; click SAVE | Screen 9004 post-selection reason prompt appears as before |
| 10 | Regression | R15/R18 rate validation at save time | Select R15 via checkbox pre-selection; choose a vendor not nominated for the belt; SAVE | Existing USER_COMMAND_9004 or equivalent save-time ZSCMLTCLANEVEN check fires; carrier-not-nominated error shown |
| 11 | Regression | Standard path (p_rb2) unaffected | Execute Standard path | Screen 9005 behaviour unchanged; no checkbox visible |
| 12 | Regression | Bulk Upload path (p_rb3) unaffected | Execute Bulk Upload | main_controller behaviour unchanged |
| 13 | Positive | APPLEVEL filter in effect | Set up test data in ZSCMLTCLANEVEN where a vendor has STATUS='R' but APPLEVEL ≠ 'A2'; activate checkbox | That vendor should NOT appear in the F4 list (new APPLEVEL filter applied) |
| 14 | Positive | Alpha conversion on vendor code | ZLOG_EXEC_VAR stores vendor as '100' (no leading zeros); ZSCMLTCLANEVEN stores as '0000000100' | After alpha conversion, cross-reference correctly matches vendor code |
| 15 | Positive | Screen back navigation | Execute full pre-selection flow; view Screen 9000 with checkbox checked; click Back | Selection screen reappears; re-execution starts fresh |

---

## 7. Open Items

> **⚠️ Items marked 🔴 BLOCKING must be resolved and documented before any feature code is written.**

| # | Item | Owner | Status | Priority |
|---|------|-------|--------|----------|
| 1 | Confirm target path (p_rb1 Enhanced) with Product Owner; update DOI. | Product Owner | Open | 🔴 BLOCKING |
| 2 | Confirm `ZLOG_EXEC_VAR` parameter entries (`ZSCM_GLOBAL_VEND_REASSIGN`, `ZSCM_SPOT_VEND_REASSIGN`, `ZSCM_REASSIGN_SUB_REASON`) are created and populated in the target system. | Config / Basis | Open | 🔴 BLOCKING |
| 3 | Confirm `APPLEVEL` field exists in `ZSCMLTCLANEVEN` in the target system via SE11; confirm `'A2'` is the valid value for ratified contracts; confirm data population. | Developer | Open | 🔴 BLOCKING |
| 4 | **Screen Numbers — Known Conflict with Screen 9006:** Screen 9006 is confirmed in use within `ZLOG_CHNGE_TRUCK_VEND_MOD` (delivery inclusion). This TS assigns Screen 9008 to the sub-reason popup and Screen 9007 to the primary reason code popup. Verify both are free via SE51 before development begins. If occupied, assign next available numbers and update this TS. | Developer | Open | 🔴 BLOCKING |
| 5 | Confirm Screen 9004 suppression behaviour when pre-selection checkbox flow is active (OI-4 in FS). | Product Owner | Open | 🔴 BLOCKING |
| 6 | Confirm multi-MFRGR handling rule (ANY vs ALL). | Business | Open | 🟠 HIGH |
| 7 | Confirm alpha conversion requirement for `ZLOG_EXEC_VAR-LIFNR` vs `ZSCMLTCLANEVEN-CARRIER`. | Developer | Open | 🟠 HIGH |
| 8 | Confirm and assign message class / message numbers for all new messages. | Developer | Open | 🟠 HIGH |
| 9 | Confirm all nine rate-check methods are present in `lcl_change_truck_vend` in target system (SE38/SE24 inspection). Document finding. | Developer | Open | 🔴 BLOCKING |
| 10 | Confirm `BAPI_SHIPMENT_CHANGE` is the authorised BAPI for carrier update and is already called in save logic, or identify the correct call to update TDLNR. | Developer | Open | 🟠 HIGH |

---

## 8. Performance Considerations

### 8.1 Database Reads in `build_vendor_list`

The `build_vendor_list` method performs the following database accesses:

1. **`ZLOG_EXEC_VAR` SELECT** — filtered by `NAME` (primary key field); expected result set: O(10s) of entries per parameter. Performance negligible.
2. **`ZSCMLTCLANEVEN` SELECT** — filtered by belt range, MFRGR, date, status, and APPLEVEL. Performance depends on existing indexes. If the table is large, ensure that `BELT`, `MFRGR`, and `DATE_FROM`/`DATE_TO` are indexed. Check existing indexes via SE11 before UAT.

### 8.2 Reuse of Pre-read Internal Tables

The method reuses `gt_belt_route` and `gt_rate` already populated by `select_data` at program start. This eliminates redundant reads of `VTTK`, `ZLOG_BELT_ROUTE`, `VTTP`, and `LIPS` during the checkbox event.

### 8.3 ALV Grid Refresh

Calling `go_grid->set_drop_down_table` followed by `go_grid->refresh_table_display` on an ALV with a large number of rows may cause a visible pause. For typical logistics screens (O(100s) of rows), this is acceptable. If performance is a concern with large datasets, consider a targeted row refresh rather than a full display refresh.
