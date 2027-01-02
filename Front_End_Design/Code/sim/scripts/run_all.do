#==============================================================================
# File        : run_all.do
# Location    : Code/sim/scripts/
# Description : Full regression script running BI01..BI06, merging UCDB
#               databases, applying documented exclusions, and exporting
#               coverage reports to Code/sim/cov/ and logs to Code/sim/log/
#               Usage (from Code/sim/): do scripts/run_all.do
# Version     : 13/12/26
#==============================================================================

set LOG_DIR  "logs"
set COV_DIR  "cov"
set UCDB_DIR "${COV_DIR}/ucdb"

file mkdir $LOG_DIR
file mkdir $COV_DIR
file mkdir $UCDB_DIR

# 1. Ghi log biên dịch riêng vào Code/sim/logs/compile.log
transcript file ""
transcript file "${LOG_DIR}/compile.log"

echo "======================================================================"
echo "  BAT DAU CHAY MO PHONG TOAN BO HE THONG THEO VPLAN (BI01 .. BI06)"
echo "  - Thu muc Log      : Code/sim/${LOG_DIR}/"
echo "  - Thu muc Coverage : Code/sim/${COV_DIR}/"
echo "======================================================================"

quit -sim
if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

# Compile RTL (+cover=bcesft) và Testbench
vlog -timescale 1ns/1ps +cover=bcesft -F filelist/rtl_filelist.f
vlog -timescale 1ns/1ps -F filelist/tb_filelist.f

# 2. Chạy lần lượt 6 Big Item -> ghi log riêng BI01.log..BI06.log & lưu UCDB
set BIG_ITEMS {BI01 BI02 BI03 BI04 BI05 BI06}
set UCDB_LIST {}

foreach T $BIG_ITEMS {
    transcript file ""
    transcript file "${LOG_DIR}/${T}.log"

    echo "----------------------------------------------------------------------"
    echo "  Dang chay ${T} -> ${LOG_DIR}/${T}.log & ${UCDB_DIR}/${T}.ucdb"
    echo "----------------------------------------------------------------------"

    vsim -coverage -voptargs="+acc" +TEST=${T} +VERBOSE=0 work.tb_top
    onfinish stop
    onbreak {resume}
    run -all
    coverage save "${UCDB_DIR}/${T}.ucdb"
    quit -sim

    lappend UCDB_LIST "${UCDB_DIR}/${T}.ucdb"
}

# 3. Gộp UCDB, áp dụng exclusion và xuất báo cáo Coverage vào Code/sim/cov/
transcript file ""
transcript file "${LOG_DIR}/cov_merge.log"

set MERGED_UCDB "${UCDB_DIR}/merged_all.ucdb"
if {[file exists $MERGED_UCDB]} {
    file delete -force $MERGED_UCDB
}
eval vcover merge -out $MERGED_UCDB $UCDB_LIST

# Nạp UCDB đã gộp, áp dụng file loại trừ nhánh phòng thủ và lưu lại
vsim -viewcov $MERGED_UCDB
if {[file exists scripts/cov_exclude.do]} {
    do scripts/cov_exclude.do
}
coverage save $MERGED_UCDB
quit -sim

# Xuất báo cáo tổng hợp TXT, chi tiết TXT và báo cáo HTML vào Code/sim/cov/
vcover report -summary -code bcesft -cvg -assert -output "${COV_DIR}/cov_summary.txt" $MERGED_UCDB
vcover report -details -code bcesft -cvg -assert -output "${COV_DIR}/cov_details.txt" $MERGED_UCDB
vcover report -html -output "${COV_DIR}/cov_html" -code bcesft -cvg -assert $MERGED_UCDB

echo "======================================================================"
echo "  HOAN TAT REGRESSION & COVERAGE CLOSURE!"
echo "  - Logs        : Code/sim/${LOG_DIR}/ (compile, BI01..BI06, cov_merge)"
echo "  - Merged UCDB : Code/sim/${MERGED_UCDB}"
echo "  - Summary TXT : Code/sim/${COV_DIR}/cov_summary.txt"
echo "  - Details TXT : Code/sim/${COV_DIR}/cov_details.txt"
echo "  - HTML Report : Code/sim/${COV_DIR}/cov_html/index.html"
echo "======================================================================"

transcript file ""