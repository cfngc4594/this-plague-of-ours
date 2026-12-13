#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
if [[ -z "${GODOT:-}" ]]; then
  GODOT="$(command -v godot || command -v godot4 || echo /Applications/Godot.app/Contents/MacOS/Godot)"
fi

# Godot can return 0 after a script error or a timeout. Check both the log
# and the suite's explicit success message, keeping failed output available.
check_godot() {
  local label="$1" expected="$2" log
  shift 2
  log="$(mktemp)"
  echo "正在运行$label"
  if ! "$GODOT" --headless --path "$root" "$@" >"$log" 2>&1 ||
     grep -Eq 'ERROR:|\[FAIL\]|instances leaked|resources still in use' "$log" ||
     ! grep -Eq "$expected" "$log" ||
     { [[ " $* " == *" --stress "* ]] && [[ "$(grep -cE '^100 (outbreak )?round trips completed' "$log")" != 2 ]]; }; then
    cat "$log" >&2
    echo "${label}未通过，日志保存在 $log" >&2
    return 1
  fi
  grep -E 'WARNING:|^=== .*0 (failed|failures) ===|^Checked [0-9]+ retired|^100 (outbreak )?round trips' "$log" || true
  rm "$log"
}

check_godot "资源导入" "Godot Engine" --import
check_godot "编辑器预览" "Editor previews: [1-9][0-9]* scenes, [1-9][0-9]* model mounts, 0 failures" \
  --editor --quit-after 900 res://tests/editor_preview_test.tscn -- --check-previews
check_godot "冒烟测试" "Smoke Test Summary: [1-9][0-9]* passed, 0 failed" \
  --quit-after 1200 res://tests/smoke_test.tscn
check_godot "镜头输入" "Camera input: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 240 res://tests/camera_input_test.tscn
check_godot "场景生命周期及换区压力测试" "Scene lifecycle: [1-9][0-9]* passed, 0 failed" \
  --quit-after 1800 res://tests/scene_lifecycle_test.tscn -- --stress
check_godot "人物动作和楼层接触" "Traversal poses: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 1200 res://tests/traversal_pose_test.tscn
check_godot "居民日常和手记" "Shelter life: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 300 res://tests/life_test.tscn
check_godot "县城物资、烹饪和设施" "County life: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 420 res://tests/county_life_test.tscn
check_godot "县城外出路线、搜刮与重访" "County routes: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 600 res://tests/county_routes_test.tscn
check_godot "夜间留言和清晨回礼" "County letters: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 120 res://tests/county_letters_test.tscn
check_godot "北岭县六日生存全程" "County campaign: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 120 res://tests/county_campaign_test.tscn
check_godot "北岭县十二日生存与重访" "County campaign: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 120 res://tests/county_campaign_test.tscn -- --standard
check_godot "失序六日生存全程" "Outbreak campaign: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 180 res://tests/outbreak_campaign_test.tscn
check_godot "失序十二日生存与重访" "Outbreak campaign: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 180 res://tests/outbreak_campaign_test.tscn -- --standard
check_godot "对话、翻越和存档迁移" "Field check: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 300 res://tests/field_check.tscn
check_godot "夜间关窗和续玩" "Night resume: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 300 res://tests/night_resume_test.tscn
check_godot "咬伤、潜伏和尸变" "Infection: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 1200 res://tests/infection_test.tscn
check_godot "感染提示和阻断剂" "Infection views: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 600 res://tests/infection_view_test.tscn
check_godot "小屏感染提示与触控" "Infection views: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 600 res://tests/infection_view_test.tscn -- 667 375
check_godot "感染者行为" "Infected: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 900 res://tests/infected_test.tscn
check_godot "白天搜楼与单元门" "Shelter watch: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 720 res://tests/shelter_watch_test.tscn
check_godot "实时时钟下的搜楼与诱离" "Outbreak replay: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 24 --quit-after 2600 res://tests/outbreak_replay.tscn
check_godot "从首次咬伤到楼内追捕" "Turning replay: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 24 --quit-after 5600 res://tests/turning_replay.tscn
check_godot "失序战役场景" "Outbreak views: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 600 res://tests/outbreak_view_test.tscn
check_godot "小屏搜楼提示与触控" "Outbreak views: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 600 res://tests/outbreak_view_test.tscn -- 667 375
check_godot "失序战役与存档隔离" "Outbreak: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 600 res://tests/outbreak_test.tscn
check_godot "剧情过场、暂停和结局" "Story interludes: [1-9][0-9]* passed, 0 failed" \
  --fixed-fps 60 --quit-after 300 res://tests/story_interlude_test.tscn
check_godot "个人手记与访客回访" "Personal stories: [1-9][0-9]* passed, 0 failed" \
  --quit-after 300 res://tests/personal_story_test.tscn
check_godot "窗口快速缩放" "^Viewport resize: deferred layout matches the last size" \
  --script res://tests/viewport_resize_test.gd
check_godot "小屏手机横屏布局" "Visual check: [1-9][0-9]* layouts, 0 failures" \
  --fixed-fps 30 --quit-after 900 res://tests/visual_check.tscn -- 667 375
check_godot "宽屏手机横屏布局" "Visual check: [1-9][0-9]* layouts, 0 failures" \
  --fixed-fps 30 --quit-after 900 res://tests/visual_check.tscn -- 844 390
check_godot "平板横屏布局" "Visual check: [1-9][0-9]* layouts, 0 failures" \
  --fixed-fps 30 --quit-after 900 res://tests/visual_check.tscn -- 1024 768
