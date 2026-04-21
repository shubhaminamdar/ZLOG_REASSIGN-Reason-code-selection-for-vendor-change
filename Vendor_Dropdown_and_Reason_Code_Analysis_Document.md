# ZLOG_CHNGE_TRUCK_VEND — Vendor Code Dropdown & Reason Code: Technical Analysis

**Program:** `ZLOG_CHNGE_TRUCK_VEND`  
**Date:** 21-Apr-2026  
**Subject:** How vendor code dropdown values (table `ZSCMLTCLANEVEN`) and vendor change reason codes (table `ZLOG_VEND_RES`) are populated on screen.

---

## 1. Vendor Code Dropdown — Table `ZSCMLTCLANEVEN`

### 1.1 Overview

When the rate-rectification feature is active (`gw_exec_var-active = abap_true`), the **Vendor/Carrier (TDLNR)** column in the main ALV grid (Screen 9000) is rendered as a **programmatic dropdown** whose values are sourced from the custom contract/rate table `ZSCMLTCLANEVEN`.

### 1.2 Table: `ZSCMLTCLANEVEN`

| Field | Type | Description |
|---|---|---|
| `MANDT` | CLNT | Client (Key) |
| `BELT` | CHAR | Logistics Belt (Key) |
| `MFRGR` | CHAR | Material Freight Group (Key) |
| `CARRIER` | CHAR | Carrier / Vendor Code (Key) |
| `COUNTER` | NUMC | Counter (Key) |
| `DATE_FROM` | DATS | Valid From Date |
| `DATE_TO` | DATS | Valid To Date |
| `STATUS` | CHAR | Status (`R` = Active/Ratified) |

### 1.3 Where the Dropdown is Built — `METHOD select_data` (Include: `ZLOG_CHNGE_TRUCK_VEND_CLS`)

**File:** `ABAP_Sources/Includes/ZLOG_CHNGE_TRUCK_VEND_CLS.txt`, lines 409–461

#### Step-by-step logic:

**Step 1 — Determine Belt from Route**

The program first resolves the `BELT` for each shipment by joining the shipment's route (from `VTTK`) with table `ZLOG_BELT_ROUTE`.

```abap
SELECT belt
       route
       FROM zlog_belt_route CLIENT SPECIFIED
       INTO TABLE gt_belt_route
       FOR ALL ENTRIES IN gt_vttk_tmp
       WHERE mandt = sy-mandt
       AND route = gt_vttk_tmp-route.
```

**Step 2 — Query eligible carriers from `ZSCMLTCLANEVEN`**

Using the resolved `BELT` and `MFRGR` (Material Freight Group from delivery line items), active carriers are selected from `ZSCMLTCLANEVEN` filtered by current date validity and `STATUS = 'R'`.

```abap
SELECT belt
       mfrgr
       carrier
       counter
       date_from
       date_to
       status
       FROM zscmltclaneven CLIENT SPECIFIED
       INTO TABLE gt_rate_f
       FOR ALL ENTRIES IN gt_rate
       WHERE belt = gt_rate-belt
       AND   mfrgr = gt_rate-mfrgr
       AND   date_from LE sy-datum
       AND   date_to   GE sy-datum.
IF sy-subrc = 0.
  SORT gt_rate_f BY carrier.
  DELETE gt_rate_f WHERE status NE 'R'.
  DELETE ADJACENT DUPLICATES FROM gt_rate_f COMPARING carrier.
ENDIF.
```

**Step 3 — Populate the dropdown internal table**

Each unique qualifying carrier is appended to `gt_dropdown` with `handle = '1'`.

```abap
LOOP AT gt_rate_f INTO gw_rate.
  gw_dropdown-handle = '1'.
  gw_dropdown-value  = gw_rate-carrier.
  APPEND gw_dropdown TO gt_dropdown.
  CLEAR: gw_dropdown.
ENDLOOP.
```

### 1.4 How the Dropdown is Attached to the ALV Grid — `MODULE DISPLAY_DATA OUTPUT` (Main Program)

**File:** `ABAP_Sources/Programs/ZLOG_CHNGE_TRUCK_VEND.txt`, lines 163–189

The dropdown table is registered with the ALV grid instance **only when** the exec-var flag is active:

```abap
MODULE display_data OUTPUT.
  IF go_cont IS INITIAL.
    CREATE OBJECT go_cont EXPORTING container_name = 'GC_CONT'.
    IF go_grid IS INITIAL.
      CREATE OBJECT go_grid EXPORTING i_parent = go_cont.
    ENDIF.
    IF gw_exec_var-active = abap_true.
      CALL METHOD go_grid->set_drop_down_table
        EXPORTING it_drop_down = gt_dropdown.
    ENDIF.
  ENDIF.
  ...
ENDMODULE.
```

### 1.5 Field Catalog Assignment — `FORM FILL_FLDCAT` (Main Program)

**File:** `ABAP_Sources/Programs/ZLOG_CHNGE_TRUCK_VEND.txt`, lines 228–238

The `TDLNR` column's field catalog entry is conditionally set to use the dropdown handle (or fall back to standard F4 on `LFA1`):

```abap
IF lp_fieldname = 'TDLNR'.
  gw_fcat-f4availabl = 'X'.
  IF gw_exec_var-active = abap_true.
    gw_fcat-drdn_hndl = 1.          " Use programmatic dropdown from ZSCMLTCLANEVEN
    CLEAR: gw_fcat-ref_field,
           gw_fcat-ref_table.
  ELSE.
    CLEAR gw_fcat-drdn_hndl.
    gw_fcat-ref_field = 'LIFNR'.    " Fallback: standard F4 on LFA1
    gw_fcat-ref_table = 'LFA1'.
  ENDIF.
ENDIF.
```

### 1.6 Additional Usage — Screen 9004 (Reason Popup Carrier Validation)

**File:** `ABAP_Sources/Includes/ZLOG_CHNGE_TRUCK_VEND_CLS.txt`, lines 3910–4031  
**Module:** `USER_COMMAND_9004 INPUT`

When reason codes `R15` or `R18` are selected (rate-related reasons), `ZSCMLTCLANEVEN` is queried **again** at save time to validate that the selected carrier is nominated for the shipment's belt. If not found, an error is shown and the user cannot proceed.

```abap
SELECT belt mfrgr carrier date_from date_to
  FROM zscmltclaneven
  INTO TABLE lt_carrier_map
  FOR ALL ENTRIES IN gt_final_tmp
  WHERE belt    IN lr_belt
    AND mfrgr   = gt_final_tmp-mfrgr
    AND carrier = gw_final-tdlnr
    AND date_from LE sy-datum
    AND date_to   GE sy-datum
    AND status = 'R'.
```

---

## 2. Vendor Change Reason Code — Table `ZLOG_VEND_RES`

### 2.1 Overview

When a user changes the vendor (carrier) on a shipment and the old and new carriers differ, the program triggers **Screen 9004** — a popup dialog that requires the user to select a **Vendor Change Reason Code**. The available reason codes are sourced entirely from the custom table `ZLOG_VEND_RES`.

### 2.2 Table: `ZLOG_VEND_RES`

| Field | Description |
|---|---|
| `RES_CODE` | Reason Code (key, e.g., `R13`, `R15`, `R18`) |
| `RES_CODD` | Reason Description (display text) |

### 2.3 Where the Dropdown is Populated — `METHOD fill_vendor_reason` (Include: `ZLOG_CHNGE_TRUCK_VEND_CLS`)

**File:** `ABAP_Sources/Includes/ZLOG_CHNGE_TRUCK_VEND_CLS.txt`, lines 3547–3622

#### Step-by-step logic:

**Step 1 — Select all reason codes from `ZLOG_VEND_RES`**

```abap
SELECT * FROM zlog_vend_res
         INTO TABLE lt_zlog_vend_res.
IF sy-subrc EQ 0.
  SORT lt_zlog_vend_res BY res_code.
ENDIF.
```

**Step 2 — Map to VRM value list**

Each reason code entry is mapped into the `gt_values` VRM (Value Request Module) table, with `res_code` as the key and `res_codd` as the display text:

```abap
LOOP AT lt_zlog_vend_res INTO lw_zlog_vend_res.
  lw_values-key  = lw_zlog_vend_res-res_code.  CONDENSE lw_values-key.
  lw_values-text = lw_zlog_vend_res-res_codd.
  APPEND lw_values TO gt_values.
  CLEAR: lw_values, lw_zlog_vend_res.
ENDLOOP.
```

**Step 3 — Set values on screen field `GW_VEND_RES`**

The VRM function module binds the value list to the screen dropdown field:

```abap
CALL FUNCTION 'VRM_SET_VALUES'
  EXPORTING
    id              = 'GW_VEND_RES'
    values          = gt_values
  EXCEPTIONS
    id_illegal_name = 1
    OTHERS          = 2.
```

### 2.4 When `fill_vendor_reason` is Called — `MODULE STATUS_9004 OUTPUT`

**File:** `ABAP_Sources/Includes/ZLOG_CHNGE_TRUCK_VEND_CLS.txt`, lines 3894–3903

Every time Screen 9004 is rendered (on each PBO — Process Before Output), the method is called to refresh the dropdown values:

```abap
MODULE status_9004 OUTPUT.
  SET PF-STATUS 'S9004'.
  SET TITLEBAR  'T9004'.

  IF go_assign IS BOUND.
    CALL METHOD go_assign->fill_vendor_reason( ).
  ENDIF.
ENDMODULE.
```

### 2.5 Screen Field Declaration

**File:** `ABAP_Sources/Includes/ZLOG_CHNGE_TRUCK_VEND_TOP.txt`, line 294

The screen field `GW_VEND_RES` is a global program variable of type `CHAR80`:

```abap
gw_vend_res TYPE char80,
```

This field is placed on Screen 9004 as a list box (dropdown), populated via `VRM_SET_VALUES`.

### 2.6 When Screen 9004 is Triggered

**File:** `ABAP_Sources/Programs/ZLOG_CHNGE_TRUCK_VEND.txt`, lines 2217–2225

Screen 9004 is called during the Save operation when **exactly one vendor change** is detected (`lw_vres_c EQ 1`) and the new vendor differs from the old vendor:

```abap
IF lw_vres_c EQ 1.
  CLEAR: lw_final, gw_header-zzres_des, gw_vend_can.
  READ TABLE lt_final_o INTO lw_final INDEX 1.
  IF sy-subrc EQ 0.
    IF lw_final-tdlnr NE <gfs_final>-tdlnr.
      CALL SCREEN 9004 STARTING AT 10 3.
```

### 2.7 How the Selected Reason Code is Used

**File:** `ABAP_Sources/Includes/ZLOG_CHNGE_TRUCK_VEND_CLS.txt`, lines 3927–3940  
**Module:** `USER_COMMAND_9004 INPUT`, `WHEN 'OKAY'`

On confirmation, the selected key is looked up in `gt_values` and concatenated into `gw_reason` as `{code} - {description}`:

```abap
READ TABLE gt_values INTO lw_values
                     WITH KEY key = gw_vend_res.
IF sy-subrc EQ 0.
  CONCATENATE lw_values-key '-' lw_values-text
         INTO gw_reason SEPARATED BY space.
ELSE.
  MESSAGE s040(zlog) WITH text-058 DISPLAY LIKE 'E'.
  LEAVE TO SCREEN 9004.
ENDIF.
```

The reason is then exported to ABAP memory and written to the shipment header field `ZZRES_DES`:

```abap
IF gw_header-zzres_des IS NOT INITIAL.
  lw_vendres = gw_header-zzres_des.
  EXPORT lw_vendres TO MEMORY ID 'ZZRES_DES'.
ENDIF.
```

---

## 3. Summary

| Aspect | Vendor Code Dropdown | Vendor Change Reason Code |
|---|---|---|
| **Source Table** | `ZSCMLTCLANEVEN` | `ZLOG_VEND_RES` |
| **Screen** | Screen 9000 (Main ALV grid — TDLNR column) | Screen 9004 (Reason Code popup) |
| **Screen Field** | `TDLNR` (ALV column with `drdn_hndl = 1`) | `GW_VEND_RES` (VRM dropdown, `CHAR80`) |
| **Populated in** | `lcl_change_truck_vend->select_data` (Include `ZLOG_CHNGE_TRUCK_VEND_CLS`) | `lcl_change_truck_vend->fill_vendor_reason` (Include `ZLOG_CHNGE_TRUCK_VEND_CLS`) |
| **Bound to UI via** | `cl_gui_alv_grid->set_drop_down_table` | `VRM_SET_VALUES` with ID `'GW_VEND_RES'` |
| **Filter criteria** | Belt, MFRGR, current date validity, `STATUS = 'R'` | No filter — all active entries from `ZLOG_VEND_RES` |
| **Condition to activate** | `gw_exec_var-active = abap_true` (exec-var `ZSCM_RATE_RECTIFICATION`) | Vendor change detected (`lw_vres_c = 1`, old ≠ new TDLNR) |
| **Key fields read** | `CARRIER` (displayed as vendor code) | `RES_CODE` (key), `RES_CODD` (description) |
| **Result stored in** | `<gfs_final>-tdlnr` (ALV cell update) | `gw_reason` → `gw_header-zzres_des` → `VTTK-ZZRES_DES` |

---

## 4. Code Reference Map

| Location | File | Lines |
|---|---|---|
| `select_data` — ZSCMLTCLANEVEN SELECT | `ABAP_Sources/Includes/ZLOG_CHNGE_TRUCK_VEND_CLS.txt` | 431–451 |
| `select_data` — dropdown population loop | `ABAP_Sources/Includes/ZLOG_CHNGE_TRUCK_VEND_CLS.txt` | 454–460 |
| `DISPLAY_DATA OUTPUT` — `set_drop_down_table` | `ABAP_Sources/Programs/ZLOG_CHNGE_TRUCK_VEND.txt` | 163–189 |
| `FILL_FLDCAT` — TDLNR dropdown handle | `ABAP_Sources/Programs/ZLOG_CHNGE_TRUCK_VEND.txt` | 228–238 |
| `USER_COMMAND_9004` — ZSCMLTCLANEVEN validation | `ABAP_Sources/Includes/ZLOG_CHNGE_TRUCK_VEND_CLS.txt` | 3984–4001 |
| `fill_vendor_reason` — ZLOG_VEND_RES SELECT | `ABAP_Sources/Includes/ZLOG_CHNGE_TRUCK_VEND_CLS.txt` | 3569–3583 |
| `fill_vendor_reason` — VRM_SET_VALUES call | `ABAP_Sources/Includes/ZLOG_CHNGE_TRUCK_VEND_CLS.txt` | 3609–3618 |
| `STATUS_9004 OUTPUT` — fill_vendor_reason call | `ABAP_Sources/Includes/ZLOG_CHNGE_TRUCK_VEND_CLS.txt` | 3894–3903 |
| `USER_COMMAND_9004` — reason code lookup | `ABAP_Sources/Includes/ZLOG_CHNGE_TRUCK_VEND_CLS.txt` | 3927–3940 |
| Screen 9004 trigger (CALL SCREEN) | `ABAP_Sources/Programs/ZLOG_CHNGE_TRUCK_VEND.txt` | 2225 |
