#!/bin/bash
# Headless DV-VIO demo on a TUM-VI bag: runs the estimator with/without the deep velocity constraint, on the
# original and on low-light-simulated images (upstream feature_tracker "type: 2"), then evaluates with evo.
# Image modes: normal, lowlight (type 2), dark (type 1: all images black after initialisation, total vision loss).
set -o pipefail
source /opt/ros/noetic/setup.bash
source /catkin_ws/devel/setup.bash

BAG="${BAG:-}"
RATE="${RATE:-1}"
MODES="${MODES:-normal:dio normal:nodio lowlight:dio lowlight:nodio}"
OUT_DIR="${OUT_DIR:-$(mktemp -d)}"
CFG_SRC=/catkin_ws/src/config/tum/tum_config_odometry.yaml
MODEL=/catkin_ws/src/trace.pt

if [ -z "$BAG" ] || [ ! -f "$BAG" ]; then
  echo "[demo] set BAG to a TUM-VI calibrated 512x512 bag mounted in the container"; echo "[demo] RESULT: FAIL"; exit 1
fi
mkdir -p "$OUT_DIR"
python3 /catkin_ws/docker/bag_to_tum.py "$BAG" "$OUT_DIR/gt.txt" || { echo "[demo] RESULT: FAIL"; exit 1; }

roscore > "$OUT_DIR/roscore.log" 2>&1 &
ROSCORE_PID=$!
sleep 5

ok=1
summary=""
for mode in $MODES; do
  img="${mode%%:*}"; dio="${mode##*:}"
  run="$OUT_DIR/${img}_${dio}"
  mkdir -p "$run"
  type=0; [ "$img" = lowlight ] && type=2; [ "$img" = dark ] && type=1
  model="$MODEL"; [ "$dio" = nodio ] && model=""
  sed -e "s#^output_path:.*#output_path: \"$run\"#" \
      -e "s#^dio_model_path:.*#dio_model_path: \"$model\"#" \
      -e "s#^type:.*#type: $type#" "$CFG_SRC" > "$run/config.yaml"
  echo "[demo] run $img / $dio (type=$type, model='${model}')"
  roslaunch vins_estimator tum_odometry_no_rviz.launch config_path:="$run/config.yaml" > "$run/vins.log" 2>&1 &
  LAUNCH_PID=$!
  sleep 10
  rosbag play -q --rate "$RATE" "$BAG" > "$run/play.log" 2>&1
  sleep 5
  kill -INT "$LAUNCH_PID"; wait "$LAUNCH_PID"
  est="$run/vins_result_no_loop.csv"
  n=$(wc -l < "$est" 2>/dev/null || echo 0)
  dcount=$(grep -c "dio measurement count: [1-9]" "$run/vins.log")
  if [ "$n" -lt 100 ]; then
    echo "[demo]   only $n poses written"; ok=0; summary="$summary\n$img/$dio: FAILED ($n poses)"; continue
  fi
  ate=$(evo_ape tum "$OUT_DIR/gt.txt" "$est" -a 2>&1 | awk '/rmse/{print $2}')
  rpe=$(evo_rpe tum "$OUT_DIR/gt.txt" "$est" -a --delta 1 --delta_unit m --all_pairs 2>&1 | awk '/rmse/{print $2}')
  line="$img/$dio: poses=$n windows_with_dio_factors=$dcount ATE_rmse=${ate}m RPE1m_rmse=${rpe}m"
  echo "[demo]   $line"
  summary="$summary\n$line"
done
kill "$ROSCORE_PID" 2>/dev/null
echo -e "[demo] summary (results in $OUT_DIR):$summary" | sed "2,\$s/^/[demo]   /"
if [ "$ok" = 1 ]; then echo "[demo] RESULT: PASS"; else echo "[demo] RESULT: FAIL"; fi
