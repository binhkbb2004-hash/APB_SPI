#!/usr/bin/env bash
#==============================================================================
# File        : run_all_xcelium.sh
# Location    : Code/sim/scripts/
# Description : Full regression script for Cadence Xcelium (xrun 24.09) &
#               IMC (21.09-s001). Runs BI01..BI06, merges coverage databases,
#               applies optional .vRefine, and exports TXT/HTML reports to
#               Code/sim/cov/ and logs to Code/sim/log/
# Usage       : From Code/sim/
#                 ./scripts/run_all_xcelium.sh              (chay day du)
#                 ./scripts/run_all_xcelium.sh --merge-only (chi gop IMC)
#==============================================================================

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SIM_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${SIM_DIR}" || exit 1

MERGE_ONLY=0
if [ "${1:-}" = "--merge-only" ]; then
    MERGE_ONLY=1
fi

LOG_DIR="log"
COV_DIR="cov"
COV_WORKDIR="${COV_DIR}/xcelium_work"
COV_SCOPE="scope"
MERGED_RUN="${COV_WORKDIR}/${COV_SCOPE}/merged_all"
CCF_FILE="${COV_DIR}/cov_xcelium.ccf"
IMC_CMD_FILE="${COV_DIR}/imc_merge.cmd"
REFINE_FILE="scripts/cov_exclude_xcelium.vRefine"

BIG_ITEMS=(BI01 BI02 BI03 BI04 BI05 BI06)

# Kiểm tra công cụ Cadence
for tool in xrun imc; do
    if ! command -v "${tool}" >/dev/null 2>&1; then
        echo "[ERROR] Khong tim thay lenh '${tool}'. Hay kiem tra PATH moi truong Cadence."
        exit 1
    fi
done

mkdir -p "${LOG_DIR}" "${COV_DIR}"

FAIL_COUNT=0
RUN_PATHS=()
for T in "${BIG_ITEMS[@]}"; do
    RUN_PATHS+=("${COV_WORKDIR}/${COV_SCOPE}/${T}")
done

if [ "${MERGE_ONLY}" -eq 0 ]; then
    rm -rf xcelium.d "${COV_WORKDIR}"

    echo "======================================================================"
    echo "  BAT DAU CHAY HOI QUY CADENCE XCELIUM (BI01 .. BI06)"
    echo "  - Thu muc Log      : Code/sim/${LOG_DIR}/"
    echo "  - Thu muc Coverage : Code/sim/${COV_DIR}/"
    echo "======================================================================"

    #--------------------------------------------------------------------------
    # 1. Tạo Coverage Configuration File (CCF) tương đương +cover=bcesf trên RTL
    #--------------------------------------------------------------------------
    cat <<'EOF' > "${CCF_FILE}"
# Chi cham Code Coverage cho DUT RTL (tb_top.u_dut...), khong cham Testbench/BFM
select_coverage -block -expr -fsm -instance tb_top.u_dut...
deselect_coverage -block -expr -fsm -instance tb_top.u_dut.u_sva

# Bat Branch, Statement, Expression (toan bo toan tu) va Continuous Assign
set_branch_scoring
set_statement_scoring
set_expr_scoring -all
set_assign_scoring

# Bat Functional Coverage (Covergroups trong tb_top.u_cov) va SVA Assertions
select_functional
EOF

    #--------------------------------------------------------------------------
    # 2. Biên dịch & Elaborate một lần duy nhất -> Code/sim/log/compile.log
    #--------------------------------------------------------------------------
    echo "[STEP 1/3] Compile & Elaborate RTL + TB -> ${LOG_DIR}/compile.log"

    xrun -64bit \
         -elaborate \
         -clean \
         -sv \
         -timescale 1ns/1ps \
         -access +rwc \
         -abvrecordcoverall \
         -covfile "${CCF_FILE}" \
         -covworkdir "${COV_WORKDIR}" \
         -covscope "${COV_SCOPE}" \
         -covoverwrite \
         -top tb_top \
         -F filelist/rtl_filelist.f \
         -F filelist/tb_filelist.f \
         -l "${LOG_DIR}/compile.log"

    if [ $? -ne 0 ]; then
        echo "[ERROR] Compile/Elaborate that bai! Xem chi tiet tai Code/sim/${LOG_DIR}/compile.log"
        exit 1
    fi

    #--------------------------------------------------------------------------
    # 3. Chạy mô phỏng lần lượt 6 Big Item từ snapshot đã elaborate (-R)
    #--------------------------------------------------------------------------
    echo "[STEP 2/3] Chay mo phong 6 Big Item..."

    for T in "${BIG_ITEMS[@]}"; do
        echo "----------------------------------------------------------------------"
        echo "  Dang chay ${T} -> ${LOG_DIR}/${T}.log & ${COV_WORKDIR}/${COV_SCOPE}/${T}"
        echo "----------------------------------------------------------------------"

        xrun -64bit \
             -R \
             -covworkdir "${COV_WORKDIR}" \
             -covscope "${COV_SCOPE}" \
             -covtest "${T}" \
             -covoverwrite \
             +TEST="${T}" \
             +VERBOSE=0 \
             -l "${LOG_DIR}/${T}.log"

        XRUN_RC=$?
        if [ ${XRUN_RC} -ne 0 ] || ! grep -q "ALL TESTS PASSED" "${LOG_DIR}/${T}.log"; then
            echo "  >>> ${T}: FAILED (xem Code/sim/${LOG_DIR}/${T}.log)"
            FAIL_COUNT=$((FAIL_COUNT + 1))
        else
            echo "  >>> ${T}: PASSED"
        fi
    done
else
    echo "======================================================================"
    echo "  CHE DO --merge-only: BO QUA MO PHONG, CHI GOP COVERAGE BANG IMC"
    echo "======================================================================"
fi

#------------------------------------------------------------------------------
# 4. Gộp Coverage & xuất báo cáo bằng Cadence IMC 21.09 (-exec)
#------------------------------------------------------------------------------
echo "[STEP 3/3] Gop Coverage & xuat bao cao bang Cadence IMC -> ${LOG_DIR}/cov_merge.log"

rm -rf "${MERGED_RUN}" "${COV_DIR}/cov_html" \
       "${COV_DIR}/cov_summary.txt" "${COV_DIR}/cov_details.txt"

{
    echo "merge -overwrite -message 1 -metrics all \\"
    for rp in "${RUN_PATHS[@]}"; do
        echo "      ${rp} \\"
    done
    echo "      -out ${MERGED_RUN}"
    echo ""
    echo "load -run ${MERGED_RUN}"
    if [ -f "${REFINE_FILE}" ]; then
        echo "load -refinement ${REFINE_FILE}"
    fi
    echo ""
    echo "report -summary -inst -all -text -metrics block:expression:fsm:covergroup:assertion -out ${COV_DIR}/cov_summary.txt"
    echo "report -detail  -inst -all -text -metrics block:expression:fsm:covergroup:assertion -out ${COV_DIR}/cov_details.txt"
    echo "report -detail  -inst -all -html -metrics block:expression:fsm:covergroup:assertion -out ${COV_DIR}/cov_html -overwrite"
    echo "exit"
} > "${IMC_CMD_FILE}"

imc -64bit -exec "${IMC_CMD_FILE}" > "${LOG_DIR}/cov_merge.log" 2>&1
IMC_RC=$?

IMC_ERR=0
if [ ${IMC_RC} -ne 0 ] || grep -qE '(\*E,|\*\*\* Error)' "${LOG_DIR}/cov_merge.log" || [ ! -s "${COV_DIR}/cov_summary.txt" ]; then
    IMC_ERR=1
fi

echo "======================================================================"
if [ ${FAIL_COUNT} -eq 0 ] && [ ${IMC_ERR} -eq 0 ]; then
    echo "  HOAN TAT REGRESSION XCELIUM (6/6 BIG ITEMS PASSED)!"
else
    echo "  KET THUC VOI LOI (Failed tests: ${FAIL_COUNT}, IMC error: ${IMC_ERR})"
    echo "  -> Kiem tra chi tiet tai Code/sim/${LOG_DIR}/cov_merge.log"
fi
echo "  - Logs        : Code/sim/${LOG_DIR}/ (compile, BI01..BI06, cov_merge)"
echo "  - Merged DB   : Code/sim/${MERGED_RUN}"
echo "  - Summary TXT : Code/sim/${COV_DIR}/cov_summary.txt"
echo "  - Details TXT : Code/sim/${COV_DIR}/cov_details.txt"
echo "  - HTML Report : Code/sim/${COV_DIR}/cov_html/index.html"
echo "======================================================================"

exit $((FAIL_COUNT + IMC_ERR))