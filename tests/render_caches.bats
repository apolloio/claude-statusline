#!/usr/bin/env bats

load test_helper

@test "render caches: enterprise results are cached on a warm render" {
  write_enterprise_cache 10000 100000
  local payload
  payload=$(make_json cwd=/tmp cost=1.00 session=cache-session)

  CLAUDE_STATUSLINE_COST_LOADAVG=on run_statusline "$payload"
  [ "$status" -eq 0 ]

  local fields="$CLAUDE_STATUSLINE_STATE_DIR/statusline-usage-fields.cache"
  local render="$CLAUDE_STATUSLINE_STATE_DIR/statusline-usage-render.cache"
  [ -s "$fields" ]
  [ -s "$render" ]
  local fields_before render_before
  fields_before=$(cksum "$fields")
  render_before=$(cksum "$render")

  CLAUDE_STATUSLINE_COST_LOADAVG=on run_statusline "$payload"
  [ "$status" -eq 0 ]
  [ "$(cksum "$fields")" = "$fields_before" ]
  [ "$(cksum "$render")" = "$render_before" ]
}

@test "render caches: same-size OAuth rewrite invalidates parsed and rendered values" {
  write_enterprise_cache 10000 100000
  local payload
  payload=$(make_json cwd=/tmp cost=1.00 session=cache-session)

  CLAUDE_STATUSLINE_COST_LOADAVG=on run_statusline "$payload"
  [ "$status" -eq 0 ]
  assert_line2_contains "≈10%"

  # Both JSON payloads have the same byte length; high-resolution mtime must
  # still invalidate the source identity within the same wall-clock second.
  sleep 0.01
  write_enterprise_cache 20000 100000
  CLAUDE_STATUSLINE_COST_LOADAVG=on run_statusline "$payload"
  [ "$status" -eq 0 ]
  assert_line2_contains "≈20%"
  assert_line2_not_contains "≈10%"
}

@test "render caches: incomplete cache files are rebuilt safely" {
  write_enterprise_cache 10000 100000
  local payload fields render
  payload=$(make_json cwd=/tmp cost=1.00 session=cache-session)
  fields="$CLAUDE_STATUSLINE_STATE_DIR/statusline-usage-fields.cache"
  render="$CLAUDE_STATUSLINE_STATE_DIR/statusline-usage-render.cache"

  CLAUDE_STATUSLINE_COST_LOADAVG=on run_statusline "$payload"
  [ "$status" -eq 0 ]
  printf '2\n' > "$fields"
  printf '2\n' > "$render"

  CLAUDE_STATUSLINE_COST_LOADAVG=on run_statusline "$payload"
  [ "$status" -eq 0 ]
  assert_line2_contains "≈10%"
  [ "$(tail -n 1 "$fields")" = complete ]
  [ "$(tail -n 1 "$render")" = complete ]
}
