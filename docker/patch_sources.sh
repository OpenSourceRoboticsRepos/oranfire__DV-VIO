#!/bin/bash
# Build-time patches applied to the copy of src/ inside the image (upstream files are not modified):
#  - point find_package(Torch) at /opt/libtorch instead of the authors' home directory;
#  - OpenCV 4 (Ubuntu 20.04) no longer exposes some legacy C constants by default: include the compat headers.
set -euo pipefail
SRC="$1"
sed -i 's#set(Torch_DIR .*)#set(Torch_DIR /opt/libtorch/share/cmake/Torch)#' "$SRC/vins_estimator/CMakeLists.txt"
for f in feature_tracker/src/feature_tracker_node.cpp camera_model/src/calib/CameraCalibration.cc \
         camera_model/src/intrinsic_calib.cc camera_model/src/chessboard/Chessboard.cc; do
  sed -i '1i #include <opencv2/imgproc/types_c.h>\n#include <opencv2/imgproc/imgproc_c.h>\n#include <opencv2/calib3d/calib3d_c.h>\n#include <opencv2/videoio/legacy/constants_c.h>\n#include <opencv2/imgcodecs/legacy/constants_c.h>' "$SRC/$f"
done
