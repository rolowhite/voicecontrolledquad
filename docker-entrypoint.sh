#!/bin/bash
set -e
source /opt/ros/humble/setup.bash
source /root/quad_ws/install/setup.bash
exec "$@"
