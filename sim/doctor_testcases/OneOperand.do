# Run from any directory; this wrapper returns to the repository root.
onerror {quit -code 1}
set repo_root {C:/Users/moham/OneDrive/Desktop/Arc Project/6-stage-pipelined-cpu}
if {[info exists 1]} {set repo_root $1}
cd $repo_root
if {[catch {exec python tools/prepare_doctor_testcases.py} prepare_error]} {
    error $prepare_error
}
do sim/wave.do build/doctor_testcases/OneOperand.hex 8000 false 00000000 204:0000000E,205:00000010
