# OpenOCD target for AM64x R5FSS0 via XDS110 JTAG (J12 on SK-AM64B)
board_runner_args(openocd
  "--config" "${BOARD_DIR}/support/openocd_sk_am64b_r5.cfg"
  "--target-handle" "r5_0"
)
include(${ZEPHYR_BASE}/boards/common/openocd.board.cmake)
