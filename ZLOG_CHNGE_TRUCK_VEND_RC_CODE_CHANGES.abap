*&======================================================================*
*& PROGRAM  : ZLOG_CHNGE_TRUCK_VEND
*& FEATURE  : Reason Code Pre-Selection for Vendor Change
*& TS REF   : TS_Reason_Code_Selection_Vendor_Change_v1.1
*& FS REF   : FS_Reason_Code_Selection_Vendor_Change_v1.1
*& CHANGES  : CH-RC01 through CH-RC08  (CH-RC09 is confirmation-only)
*&
*& HOW TO APPLY:
*&   Each section below is labelled with its target include / program.
*&   Lines marked  >>>> CURSOR  are new additions.
*&   Lines marked  ~~~~ CURSOR  are modifications to existing code.
*&   All other lines are existing code shown for positioning context.
*&
*& PREREQUISITES BEFORE TRANSPORT:
*&   OI-3  Verify screens 9007 and 9008 are free via SE51.
*&   OI-4  Confirm Screen 9004 suppression with Product Owner.
*&   OI-2  Confirm APPLEVEL field in ZSCMLTCLANEVEN via SE11.
*&   OI-6  Confirm alpha-conversion requirement for ZLOG_EXEC_VAR-LIFNR.
*&======================================================================*


*&======================================================================*
*& SECTION 1 — Include: ZLOG_CHNGE_TRUCK_VEND_TOP
*& Change ID : CH-RC01
*& Action    : Append after the existing DATA block that ends with
*&             "gw_dropdown TYPE lvc_s_drop." (approx line 358 of TOP)
*&======================================================================*

*--- EXISTING (last lines of the DATA block — shown for positioning) ---
*  gt_dropdown        TYPE lvc_t_drop,
*  gw_dropdown        TYPE lvc_s_drop.              " <-- last existing line
*--- END EXISTING ---

">>>> CURSOR CH-RC01 BEGIN — Reason Code pre-selection: type and data >>>>

TYPES: BEGIN OF gty_exec_vend,
         name   TYPE rvari_vnam,
         numb   TYPE tvarv_numb,
         lifnr  TYPE lifnr,
         active TYPE char1,
       END OF gty_exec_vend.

DATA: gv_rc_checkbox   TYPE flag,
      gw_reason_pre    TYPE char80,
      gw_subreason_pre TYPE char80,
      gt_exec_vend     TYPE STANDARD TABLE OF gty_exec_vend,
      gw_exec_vend     TYPE gty_exec_vend,
      gw_subreason     TYPE char80.

">>>> CURSOR CH-RC01 END >>>>


*&======================================================================*
*& SECTION 2 — Include: ZLOG_CHNGE_TRUCK_VEND_CLS
*& Change ID : CH-RC02 + CH-RC03  (method declarations)
*& Action    : Inside CLASS lcl_change_truck_vend DEFINITION,
*&             PUBLIC SECTION — append after the last existing method
*&             "update_ship_flag_log ... iv_shnumber TYPE tknum."
*&             (approx line 36 of CLS)
*&======================================================================*

*--- EXISTING (last method declaration — shown for positioning) ---
*            update_ship_flag_log
*              IMPORTING iv_reason_code TYPE char3
*                        iv_shnumber    TYPE tknum.    " <-- last existing method
*--- END EXISTING ---

">>>> CURSOR CH-RC02/CH-RC03 BEGIN — method declarations >>>>

              build_vendor_list
                EXPORTING ev_empty TYPE abap_bool,
              fill_sub_reason.

">>>> CURSOR CH-RC02/CH-RC03 END >>>>


*&======================================================================*
*& SECTION 3 — Include: ZLOG_CHNGE_TRUCK_VEND_CLS
*& Change ID : CH-RC03
*& Action    : Append METHOD fill_sub_reason inside
*&             CLASS lcl_change_truck_vend IMPLEMENTATION,
*&             immediately after ENDMETHOD of fill_vendor_reason
*&             (approx after line 3622 of CLS)
*&======================================================================*

*--- EXISTING (last line of fill_vendor_reason — shown for positioning) ---
*  ENDMETHOD.                    "fill_vendor_reason
*--- END EXISTING ---

">>>> CURSOR CH-RC03 BEGIN — METHOD fill_sub_reason >>>>

  METHOD fill_sub_reason.

    TYPES: BEGIN OF lty_sub_reason,
             name    TYPE rvari_vnam,
             numb    TYPE tvarv_numb,
             active  TYPE char1,
             remarks TYPE textr,
           END OF lty_sub_reason.

    DATA: lt_sub_reason TYPE STANDARD TABLE OF lty_sub_reason,
          lw_sub_reason TYPE lty_sub_reason,
          lw_val        TYPE vrm_value,
          lt_sub_values TYPE STANDARD TABLE OF vrm_value.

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

  ENDMETHOD.                    "fill_sub_reason

">>>> CURSOR CH-RC03 END >>>>


*&======================================================================*
*& SECTION 4 — Include: ZLOG_CHNGE_TRUCK_VEND_CLS
*& Change ID : CH-RC02
*& Action    : Append METHOD build_vendor_list inside
*&             CLASS lcl_change_truck_vend IMPLEMENTATION,
*&             immediately after ENDMETHOD of fill_sub_reason
*&======================================================================*

">>>> CURSOR CH-RC02 BEGIN — METHOD build_vendor_list >>>>

  METHOD build_vendor_list.

    TYPES: BEGIN OF lty_cand_vend,
             name   TYPE rvari_vnam,
             numb   TYPE tvarv_numb,
             lifnr  TYPE lifnr,
             active TYPE char1,
           END OF lty_cand_vend.

    TYPES: BEGIN OF lty_eligible,
             belt      TYPE zbelt_de,
             mfrgr     TYPE mfrgr,
             carrier   TYPE zscm_carrier,
             date_from TYPE zdate_from,
             date_to   TYPE zdate_to,
             status    TYPE zscm_status,
             applevel  TYPE char2,
           END OF lty_eligible.

    DATA: lt_cand_vend  TYPE STANDARD TABLE OF lty_cand_vend,
          lw_cand_vend  TYPE lty_cand_vend,
          lt_eligible   TYPE STANDARD TABLE OF lty_eligible,
          lw_eligible   TYPE lty_eligible,
          lt_filtered   TYPE STANDARD TABLE OF lty_cand_vend,
          lw_filtered   TYPE lty_cand_vend,
          lv_exec_name  TYPE rvari_vnam,
          lv_code       TYPE char3,
          lr_belt       TYPE RANGE OF zbelt_de,
          lw_belt       LIKE LINE OF lr_belt,
          lw_dropdown   TYPE lvc_s_drop,
          lv_lifnr_conv TYPE lifnr.

    CONSTANTS: lc_spot   TYPE rvari_vnam VALUE 'ZSCM_SPOT_VEND_REASSIGN',
               lc_global TYPE rvari_vnam VALUE 'ZSCM_GLOBAL_VEND_REASSIGN',
               lc_r01    TYPE char3      VALUE 'R01',
               lc_a2     TYPE char2      VALUE 'A2',
               lc_r      TYPE zscm_status VALUE 'R'.

    ev_empty = abap_false.

    " Step 1: Determine vendor type from pre-selected reason code
    lv_code = gw_reason_pre(3).
    CONDENSE lv_code.
    IF lv_code = lc_r01.
      lv_exec_name = lc_spot.
    ELSE.
      lv_exec_name = lc_global.
    ENDIF.

    " Step 2: Read vendor candidate list from ZLOG_EXEC_VAR
    SELECT name numb lifnr active
      FROM zlog_exec_var CLIENT SPECIFIED
      INTO TABLE lt_cand_vend
      WHERE mandt  = sy-mandt
        AND name   = lv_exec_name
        AND active = 'X'.

    IF sy-subrc <> 0 OR lt_cand_vend IS INITIAL.
      REFRESH gt_dropdown.
      ev_empty = abap_true.
      RETURN.
    ENDIF.

    " Step 3: Alpha conversion on each LIFNR (OI-6: confirm before activating)
    LOOP AT lt_cand_vend INTO lw_cand_vend.
      CALL FUNCTION 'CONVERSION_EXIT_ALPHA_INPUT'
        EXPORTING
          input  = lw_cand_vend-lifnr
        IMPORTING
          output = lv_lifnr_conv.
      lw_cand_vend-lifnr = lv_lifnr_conv.
      MODIFY lt_cand_vend FROM lw_cand_vend.
    ENDLOOP.

    " Step 4: Build belt range from gt_belt_route (already populated by select_data)
    LOOP AT gt_belt_route INTO gw_belt_route.
      lw_belt-sign   = 'I'.
      lw_belt-option = 'EQ'.
      lw_belt-low    = gw_belt_route-belt.
      APPEND lw_belt TO lr_belt.
      CLEAR lw_belt.
    ENDLOOP.

    " Step 5: ZSCMLTCLANEVEN eligibility filter — incl. NEW APPLEVEL = 'A2' (OI-2)
    IF lr_belt IS NOT INITIAL AND gt_rate IS NOT INITIAL.
      SELECT belt mfrgr carrier date_from date_to status applevel
        FROM zscmltclaneven
        INTO TABLE lt_eligible
        FOR ALL ENTRIES IN gt_rate
        WHERE belt      IN lr_belt
          AND mfrgr     =  gt_rate-mfrgr
          AND date_from <= sy-datum
          AND date_to   >= sy-datum
          AND status    =  lc_r
          AND applevel  =  lc_a2.
      IF sy-subrc <> 0.
        REFRESH gt_dropdown.
        ev_empty = abap_true.
        " Warning: no ZSCMLTCLANEVEN entries pass APPLEVEL/belt/MFRGR filter (OI-2)
        RETURN.
      ENDIF.
    ELSE.
      " Belt or MFRGR could not be derived (OI-2/OI-5 scenario)
      MESSAGE w000(zlog) WITH
        'Belt/MFRGR could not be determined. Vendor list may be empty.'.
      REFRESH gt_dropdown.
      ev_empty = abap_true.
      RETURN.
    ENDIF.

    SORT lt_eligible BY carrier.

    " Step 6: Cross-reference — retain only candidates in lt_eligible
    REFRESH lt_filtered.
    LOOP AT lt_cand_vend INTO lw_cand_vend.
      READ TABLE lt_eligible INTO lw_eligible
                             WITH KEY carrier = lw_cand_vend-lifnr
                             BINARY SEARCH.
      IF sy-subrc = 0.
        APPEND lw_cand_vend TO lt_filtered.
      ENDIF.
    ENDLOOP.

    " Step 7: Rebuild gt_dropdown from lt_filtered
    REFRESH gt_dropdown.
    IF lt_filtered IS NOT INITIAL.
      LOOP AT lt_filtered INTO lw_filtered.
        CLEAR lw_dropdown.
        lw_dropdown-handle = '1'.
        lw_dropdown-value  = lw_filtered-lifnr.
        APPEND lw_dropdown TO gt_dropdown.
      ENDLOOP.
      ev_empty = abap_false.
    ELSE.
      ev_empty = abap_true.
    ENDIF.

  ENDMETHOD.                    "build_vendor_list

">>>> CURSOR CH-RC02 END >>>>


*&======================================================================*
*& SECTION 5 — Include: ZLOG_CHNGE_TRUCK_VEND_CLS
*& Change ID : CH-RC05  (Screen 9007 — Primary Reason Code popup)
*& Action    : Append after the existing MODULE user_command_9004 INPUT
*&             ENDMODULE (end of CLS include)
*&======================================================================*

*--- EXISTING (last module in CLS — shown for positioning) ---
*ENDMODULE.                    " USER_COMMAND_9004  INPUT  <-- last existing module
*--- END EXISTING ---

">>>> CURSOR CH-RC05 BEGIN — Screen 9007 PBO/PAI (Primary Reason Code) >>>>

*&---------------------------------------------------------------------*
*&      Module  STATUS_9007  OUTPUT
*&---------------------------------------------------------------------*
MODULE status_9007 OUTPUT.
  SET PF-STATUS 'S9007'.
  SET TITLEBAR  'T9007'.

  IF go_assign IS BOUND.
    CALL METHOD go_assign->fill_vendor_reason( ).
  ENDIF.
ENDMODULE.                    " STATUS_9007  OUTPUT

*&---------------------------------------------------------------------*
*&      Module  USER_COMMAND_9007  INPUT
*&---------------------------------------------------------------------*
MODULE user_command_9007 INPUT.
  DATA: lw_val TYPE vrm_value.

  CASE sy-ucomm.
    WHEN 'OKAY'.
      IF gw_vend_res IS INITIAL.
        MESSAGE s040(zlog) WITH text-058 DISPLAY LIKE 'E'.
        LEAVE TO SCREEN 9007.
      ENDIF.
      READ TABLE gt_values INTO lw_val WITH KEY key = gw_vend_res.
      IF sy-subrc = 0.
        CONCATENATE lw_val-key '-' lw_val-text
               INTO gw_reason_pre SEPARATED BY space.
      ENDIF.
      LEAVE TO SCREEN 0.

    WHEN 'CANCEL'.
      CLEAR: gw_vend_res, gw_reason_pre.
      gv_rc_checkbox = abap_false.
      LEAVE TO SCREEN 0.
  ENDCASE.
ENDMODULE.                    " USER_COMMAND_9007  INPUT

">>>> CURSOR CH-RC05 END >>>>


*&======================================================================*
*& SECTION 6 — Include: ZLOG_CHNGE_TRUCK_VEND_CLS
*& Change ID : CH-RC04  (Screen 9008 — Sub-Reason popup)
*& Action    : Append after MODULE user_command_9007 INPUT ENDMODULE
*&======================================================================*

">>>> CURSOR CH-RC04 BEGIN — Screen 9008 PBO/PAI (Sub-Reason) >>>>
*  NOTE: Screen 9006 is already occupied (delivery inclusion in MOD include).
*        This feature uses Screen 9008.  Verify via SE51 before creating. (OI-3)

*&---------------------------------------------------------------------*
*&      Module  STATUS_9008  OUTPUT
*&---------------------------------------------------------------------*
MODULE status_9008 OUTPUT.
  SET PF-STATUS 'S9008'.
  SET TITLEBAR  'T9008'.

  IF go_assign IS BOUND.
    CALL METHOD go_assign->fill_sub_reason( ).
  ENDIF.
ENDMODULE.                    " STATUS_9008  OUTPUT

*&---------------------------------------------------------------------*
*&      Module  USER_COMMAND_9008  INPUT
*&---------------------------------------------------------------------*
MODULE user_command_9008 INPUT.
  CASE sy-ucomm.
    WHEN 'OKAY'.
      IF gw_subreason IS INITIAL.
        MESSAGE s040(zlog) WITH 'Please select a sub-reason.' DISPLAY LIKE 'E'.
        LEAVE TO SCREEN 9008.
      ENDIF.
      gw_subreason_pre = gw_subreason.
      LEAVE TO SCREEN 0.

    WHEN 'CANCEL'.
      CLEAR: gw_subreason, gw_subreason_pre, gw_vend_res, gw_reason_pre.
      gv_rc_checkbox = abap_false.
      LEAVE TO SCREEN 0.
  ENDCASE.
ENDMODULE.                    " USER_COMMAND_9008  INPUT

">>>> CURSOR CH-RC04 END >>>>


*&======================================================================*
*& SECTION 7 — Main Program: ZLOG_CHNGE_TRUCK_VEND
*& Change ID : CH-RC07  (Checkbox event handler in USER_COMMAND_9000)
*& Action    : Inside MODULE user_command_9000 INPUT, inside CASE sy-ucomm,
*&             add WHEN 'RCCB' BEFORE the existing WHEN 'SAVE' block.
*&
*&             Screen 9000: checkbox GV_RC_CHECKBOX must have function
*&             code 'RCCB' assigned in SE51 (CH-RC06).
*&======================================================================*

*--- EXISTING (shown for positioning — do not duplicate) ---
*MODULE user_command_9000 INPUT.
*  CASE sy-ucomm.
*    WHEN 'BACK' OR 'EXIT' OR 'CANCEL'.
*      LEAVE TO SCREEN 0.
*    WHEN 'SAVE'.                             " <-- insert RCCB block above this
*--- END EXISTING ---

">>>> CURSOR CH-RC07 BEGIN — WHEN 'RCCB' checkbox handler >>>>

    WHEN 'RCCB'.
      IF gv_rc_checkbox = abap_true.
        CLEAR: gw_vend_res, gw_reason_pre,
               gw_subreason, gw_subreason_pre.

        CALL SCREEN 9007 STARTING AT 10 3.

        IF gv_rc_checkbox = abap_false.
          LEAVE TO SCREEN 9000.
        ENDIF.

        CALL SCREEN 9008 STARTING AT 10 3.

        IF gv_rc_checkbox = abap_false.
          LEAVE TO SCREEN 9000.
        ENDIF.

        DATA(lv_empty) TYPE abap_bool.
        IF go_assign IS BOUND.
          CALL METHOD go_assign->build_vendor_list
            IMPORTING ev_empty = lv_empty.
        ENDIF.

        IF lv_empty = abap_true.
          MESSAGE i000(zlog) WITH
            'No eligible vendors found for selected reason code and shipment.'.
        ELSE.
          CALL METHOD go_grid->set_drop_down_table
            EXPORTING it_drop_down = gt_dropdown.
          CALL METHOD go_grid->refresh_table_display
            EXCEPTIONS finished = 1 OTHERS = 2.
        ENDIF.

      ELSE.
        CLEAR: gw_reason_pre, gw_subreason_pre,
               gw_vend_res, gw_subreason.

        IF go_assign IS BOUND.
          CALL METHOD go_assign->select_data.
        ENDIF.

        CALL METHOD go_grid->set_drop_down_table
          EXPORTING it_drop_down = gt_dropdown.
        CALL METHOD go_grid->refresh_table_display
          EXCEPTIONS finished = 1 OTHERS = 2.
      ENDIF.

">>>> CURSOR CH-RC07 END >>>>


*&======================================================================*
*& SECTION 8 — Main Program: ZLOG_CHNGE_TRUCK_VEND
*& Change ID : CH-RC08  (SAVE handler — carry pre-selected reason code)
*& Action    : Inside WHEN 'SAVE', locate the block:
*&             "IF lw_vres_c EQ 1." (approx line 2217 of main program).
*&             Replace only the inner IF block that calls CALL SCREEN 9004
*&             with the version below.  All surrounding code is unchanged.
*&======================================================================*

*--- EXISTING code to be replaced (lines ~2217-2257 of main program) ---
*
*                IF lw_vres_c EQ 1.
*
*                  CLEAR: lw_final,gw_header-zzres_des,
*                         gw_vend_can.
*
*                  READ TABLE lt_final_o INTO lw_final INDEX 1.
*                  IF sy-subrc EQ 0.
*                    IF lw_final-tdlnr NE <gfs_final>-tdlnr.
*                      CALL SCREEN 9004 STARTING AT 10 3.          " <-- line to wrap
*                      IF gw_vend_can EQ abap_true.
*                        LOOP AT gt_final ASSIGNING <lfs_final>.
*                          <lfs_final>-tdlnr = lw_final-tdlnr.
*                        ENDLOOP.
*
*                        CALL METHOD go_grid->refresh_table_display
*                          EXCEPTIONS
*                            finished = 1
*                            OTHERS   = 2.
*                        IF sy-subrc <> 0.
*                        ENDIF.
*
*                        RETURN.
*                      ELSE.
*                        IF gw_reason IS NOT INITIAL.
*                          gw_header-zzres_des = gw_reason.
*                        ENDIF.
*
*                      ENDIF.
*                    ENDIF.
*                  ENDIF.
*
*                  " This will export the vendor change reason to
*                  " Exit ZXV56U11.
*                  IF gw_header-zzres_des IS NOT INITIAL.
*                    CLEAR lw_vendres.
*                    lw_vendres = gw_header-zzres_des.
*                    EXPORT lw_vendres TO MEMORY ID 'ZZRES_DES'.
*                  ENDIF.
*
*                ENDIF.
*
*--- END EXISTING ---

"~~~~ CURSOR CH-RC08 BEGIN — SAVE handler with pre-selection checkbox check ~~~~

                IF lw_vres_c EQ 1.

                  CLEAR: lw_final,gw_header-zzres_des,
                         gw_vend_can.

                  READ TABLE lt_final_o INTO lw_final INDEX 1.
                  IF sy-subrc EQ 0.
                    IF lw_final-tdlnr NE <gfs_final>-tdlnr.

">>>> CURSOR CH-RC08 NEW — use pre-selected reason code when checkbox was used >>>>
                      IF gv_rc_checkbox = abap_true
                         AND gw_reason_pre IS NOT INITIAL.
                        gw_reason = gw_reason_pre.
                        " OI-4: Screen 9004 suppressed when checkbox pre-selection
                        " was used. Confirm with Product Owner before go-live.
                      ELSE.
"<<<< CURSOR CH-RC08 NEW END — existing Screen 9004 call inside ELSE >>>>

                        CALL SCREEN 9004 STARTING AT 10 3.
                        IF gw_vend_can EQ abap_true.
                          LOOP AT gt_final ASSIGNING <lfs_final>.
                            <lfs_final>-tdlnr = lw_final-tdlnr.
                          ENDLOOP.

                          CALL METHOD go_grid->refresh_table_display
                            EXCEPTIONS
                              finished = 1
                              OTHERS   = 2.
                          IF sy-subrc <> 0.
                          ENDIF.

                          RETURN.
                        ELSE.
                          IF gw_reason IS NOT INITIAL.
                            gw_header-zzres_des = gw_reason.
                          ENDIF.

                        ENDIF.

">>>> CURSOR CH-RC08 NEW — close ELSE of checkbox check >>>>
                      ENDIF.
"<<<< CURSOR CH-RC08 NEW END >>>>

                    ENDIF.
                  ENDIF.

                  IF gw_reason IS NOT INITIAL.
                    gw_header-zzres_des = gw_reason.
                  ENDIF.

                  " This will export the vendor change reason to
                  " Exit ZXV56U11.
                  IF gw_header-zzres_des IS NOT INITIAL.
                    CLEAR lw_vendres.
                    lw_vendres = gw_header-zzres_des.
                    EXPORT lw_vendres TO MEMORY ID 'ZZRES_DES'.
                  ENDIF.

                ENDIF.

"~~~~ CURSOR CH-RC08 END ~~~~


*&======================================================================*
*& SECTION 9 — SE51 / SE41 objects to create (developer action required)
*& Change ID : CH-RC06 (Screen 9000), CH-RC04 (Screen 9008), CH-RC05 (Screen 9007)
*&======================================================================*
*
*  Screen 9000 — Modify via SE51:
*    Add checkbox element  GV_RC_CHECKBOX  (TYPE: Checkbox, Fcode: RCCB)
*    Add output field      GW_REASON_PRE   (output-only, length 80)
*    Add output field      GW_SUBREASON_PRE (output-only, length 80)
*    Create text element   text-110 = 'Reason Code'
*    Create text element   text-111 = 'Sub-Reason'
*    Position all three elements above the ALV container GC_CONT.
*
*  Screen 9007 — Create via SE51 (verify not in use first):
*    Screen type   : Modal Dialog Box
*    Short text    : Reason Code Selection
*    Next screen   : 0
*    Add field      GW_VEND_RES (Listbox / VRM dropdown)
*    GUI Status S9007 (SE41): function codes OKAY (Enter) and CANCEL (F12)
*    Title Bar T9007 (SE41): 'Select Reason Code'
*
*  Screen 9008 — Create via SE51 (verify not in use first):
*    Screen type   : Modal Dialog Box
*    Short text    : Sub-Reason Selection
*    Next screen   : 0
*    Add field      GW_SUBREASON (Listbox / VRM dropdown)
*    GUI Status S9008 (SE41): function codes OKAY (Enter) and CANCEL (F12)
*    Title Bar T9008 (SE41): 'Sub-Reason Selection'
*
*  Screen 9006 — DO NOT MODIFY (already in use for delivery inclusion)
*
*======================================================================*
