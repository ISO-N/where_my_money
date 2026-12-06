#!/usr/bin/env bash
# Template interruption acceptance on a real Android device.
#
# Each stage runs with an observable SQLite barrier inside the blocked write
# transaction. The host waits for the barrier file, records the process, kills
# the application with `am force-stop`, then reopens the ledger and verifies that
# only a complete before/after state exists and that nothing was replayed.
#
# Usage:
#   bash tool/template_interruption_acceptance.sh <device-id> [--with-reboot]
#
# Evidence (logs plus report.md) is written to build/template_acceptance/.
set -uo pipefail

if [[ $# -lt 1 ]]; then
  echo "usage: bash tool/template_interruption_acceptance.sh <device-id> [--with-reboot]" >&2
  exit 2
fi
DEVICE="$1"
shift || true
WITH_REBOOT=0
for arg in "$@"; do
  case "$arg" in
    --with-reboot) WITH_REBOOT=1 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

# Acceptance targets the debug build: run-as, pm clear, pidof and monkey -p all
# need the debuggable install, whose application id carries the ".debug" suffix.
PKG="top.kariscode.wmm.debug"
ROOT="no_backup"
ACCEPT_DIR="$ROOT/template_acceptance"
OUT="build/template_acceptance"
REPORT="$OUT/report.md"
TEST_FILE="integration_test/template_interruption_acceptance_test.dart"
VERIFY_FILE="integration_test/template_interruption_verify_test.dart"
DRIVER="test_driver/integration_test.dart"
ADR(){ adb -s "$DEVICE" "$@"; }
RUN_AS(){ ADR shell run-as "$PKG" "$@"; }

mkdir -p "$OUT"
{
  echo "# 模板中断恢复验收记录"
  echo
  echo "- 设备：\`$DEVICE\`"
  echo "- 系统：$(ADR shell getprop ro.build.version.release 2>/dev/null | tr -d '\r') (API $(ADR shell getprop ro.build.version.sdk 2>/dev/null | tr -d '\r'))"
  echo "- 型号：$(ADR shell getprop ro.product.model 2>/dev/null | tr -d '\r')"
  echo "- 应用包：\`$PKG\`"
  echo "- 开始时间：$(date '+%F %T %z')"
  echo
} > "$REPORT"

failures=0

record_result() {
  local stage="$1" result="$2" detail="$3"
  # A deliberately skipped optional stage (整机重启) is not a failure.
  if [[ "$result" != "通过" && "$result" != "未执行" ]]; then
    failures=$((failures + 1))
  fi
  {
    echo "## $stage"
    echo
    echo "- 结果：$result"
    echo "- 说明：$detail"
    echo
  } >> "$REPORT"
}

clear_ledger() {
  RUN_AS rm -rf "$ACCEPT_DIR" 2>/dev/null
  RUN_AS rm -f "$ROOT/ledger.sqlite" "$ROOT/ledger.sqlite-wal" "$ROOT/ledger.sqlite-shm" 2>/dev/null
  RUN_AS rm -rf "$ROOT/media" 2>/dev/null
  ADR shell pm clear "$PKG" >/dev/null 2>&1 || true
}

marker_exists() {
  RUN_AS ls "$ACCEPT_DIR/$1.barrier" >/dev/null 2>&1
}

write_killed_evidence() {
  RUN_AS sh -c "mkdir -p $ACCEPT_DIR && echo killed > $ACCEPT_DIR/killed" >/dev/null 2>&1
}

# `flutter drive` installs over the existing application instead of running
# `adb uninstall` first, so the ledger a killed process left behind is still on
# the device when the verification run starts.
run_inject() {
  local stage="$1" log="$2"
  flutter drive --driver="$DRIVER" --target="$TEST_FILE" -d "$DEVICE" \
    --keep-app-running \
    --dart-define=TEMPLATE_INTERRUPT_STAGE="$stage" >"$log" 2>&1
}

run_verify() {
  local stage="$1" log="$2"
  # `--keep-app-running` keeps the installed ledger across the driver teardown;
  # without it the app (and this stage's data) would be removed before the next
  # stage or the reopen check reads it.
  timeout 600s flutter drive --driver="$DRIVER" --target="$VERIFY_FILE" \
    -d "$DEVICE" --keep-app-running \
    --dart-define=TEMPLATE_INTERRUPT_STAGE="$stage" >"$log" 2>&1
}

run_stage() {
  local stage="$1"
  local log="$OUT/$stage-injection.log"
  echo "==> [$stage] 注入并等待屏障"
  clear_ledger
  # The acceptance run is expected to die with the application.
  run_inject "$stage" "$log" &
  local driver=$!

  local waited=0
  local seen=0
  while (( waited < 420 )); do
    if marker_exists "$stage"; then
      seen=1
      break
    fi
    sleep 1
    waited=$((waited + 1))
  done
  if (( seen == 0 )); then
    kill "$driver" >/dev/null 2>&1 || true
    wait "$driver" >/dev/null 2>&1 || true
    record_result "$stage 强杀" "未通过" "420 秒内未观察到可观测屏障，未执行强杀。日志：\`$log\`"
    return 1
  fi

  local pid_before
  pid_before="$(ADR shell pidof "$PKG" 2>/dev/null | tr -d '\r')"
  echo "==> [$stage] 屏障已就绪，进程 $pid_before，执行 am force-stop"
  ADR shell am force-stop "$PKG" >/dev/null 2>&1
  local pid_after=""
  local gone=0
  for _ in $(seq 1 20); do
    pid_after="$(ADR shell pidof "$PKG" 2>/dev/null | tr -d '\r')"
    if [[ -z "$pid_after" ]]; then
      gone=1
      break
    fi
    sleep 0.5
  done
  # The kill evidence and the ledger both stay on the device for the verify run;
  # only the next stage clears them.
  write_killed_evidence
  # The driver cannot finish once its application is gone: stop it explicitly so
  # the stage never blocks on a dead VM service connection.
  sleep 2
  kill "$driver" >/dev/null 2>&1 || true
  pkill -P "$driver" >/dev/null 2>&1 || true
  wait "$driver" >/dev/null 2>&1 || true

  if (( gone == 0 )); then
    record_result "$stage 强杀" "未通过" "force-stop 后进程仍在（PID：$pid_after）"
    return 1
  fi
  record_result "$stage 强杀" "通过" "屏障就绪后 force-stop，PID 由「${pid_before:-空}」变为空，属真实进程终止。"

  local verify_log="$OUT/$stage-verify.log"
  if run_verify "$stage" "$verify_log"; then
    record_result "$stage 重开后核对" "通过" "重开账本仅见完整前/后状态，无自动重放；日志 \`$verify_log\`。"
  else
    record_result "$stage 重开后核对" "未通过" "重开后核对失败，详见 \`$verify_log\`。"
    return 1
  fi
  return 0
}

if [[ -z "$(ADR get-state 2>/dev/null | tr -d '\r')" ]]; then
  record_result "设备连接" "未通过" "无法访问设备 \`$DEVICE\`。"
  cat "$REPORT"
  exit 1
fi

for stage in template-links template-order transaction-commit before-feedback; do
  run_stage "$stage" || true
done

# ---- 关闭重开（不杀进程）----------------------------------------------------
echo "==> [reopen] 正常启动应用后重开核对"
ADR shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 5
if run_verify before-feedback "$OUT/reopen-verify.log"; then
  record_result "关闭重开" "通过" "正常启动后已提交流水与草稿仍在；日志 \`$OUT/reopen-verify.log\`。"
else
  record_result "关闭重开" "未通过" "正常启动后核对失败，详见 \`$OUT/reopen-verify.log\`。"
fi

# ---- 整机重启（可用 --with-reboot 启用）-------------------------------------
if (( WITH_REBOOT == 1 )); then
  echo "==> [reboot] 重启设备并等待重新连接"
  ADR reboot >/dev/null 2>&1 || true
  sleep 5
  ADR disconnect >/dev/null 2>&1 || true
  reconnected=0
  for _ in $(seq 1 60); do
    ADR connect >/dev/null 2>&1 || true
    state="$(ADR get-state 2>/dev/null | tr -d '\r')"
    if [[ "$state" == "device" ]]; then
      reconnected=1
      break
    fi
    sleep 5
  done
  if (( reconnected == 0 )); then
    record_result "整机重启" "未通过" "重启后 300 秒内未能重新连接设备，需人工重新授权调试。"
  elif run_verify before-feedback "$OUT/reboot-verify.log"; then
    record_result "整机重启" "通过" "重启后已提交流水、草稿与模板完整；日志 \`$OUT/reboot-verify.log\`。"
  else
    record_result "整机重启" "未通过" "重启后核对失败，详见 \`$OUT/reboot-verify.log\`。"
  fi
else
  record_result "整机重启" "未执行" "本次未传入 --with-reboot，需人工补测并保留未通过状态。"
fi

{
  echo "## 汇总"
  echo
  echo "- 未通过项：$failures"
  echo "- 结束时间：$(date '+%F %T %z')"
} >> "$REPORT"

cat "$REPORT"
exit "$failures"
