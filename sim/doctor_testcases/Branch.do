# Run from any directory; this wrapper returns to the repository root.
onerror {quit -code 1}
set repo_root {C:/Users/moham/OneDrive/Desktop/Arc Project/6-stage-pipelined-cpu}
if {[info exists 1]} {set repo_root $1}
cd $repo_root
if {[catch {exec python tools/prepare_doctor_testcases.py} prepare_error]} {
    error $prepare_error
}
do sim/wave.do build/doctor_testcases/Branch.hex 30000 false 00000000 \
    201:00000030,202:00000050,203:00000100,204:00000300,205:0000FFFF,206:0000FFFF,055:00000400
