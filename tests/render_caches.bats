#!/usr/bin/env bats

load test_helper

@test "render caches: OAuth fields are cached on a warm render" {
  write_enterprise_cache 10000 100000
  local payload
  payload=$(make_json cwd=/tmp cost=1.00 session=cache-session)

  CLAUDE_STATUSLINE_COST_LOADAVG=on run_statusline "$payload"
  [ "$status" -eq 0 ]

  local fields="$CLAUDE_STATUSLINE_STATE_DIR/statusline-usage-fields.cache"
  [ -s "$fields" ]
  local fields_before
  fields_before=$(cksum "$fields")

  CLAUDE_STATUSLINE_COST_LOADAVG=on run_statusline "$payload"
  [ "$status" -eq 0 ]
  [ "$(cksum "$fields")" = "$fields_before" ]
}

@test "render caches: same-size OAuth rewrite invalidates parsed values" {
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
  local payload fields
  payload=$(make_json cwd=/tmp cost=1.00 session=cache-session)
  fields="$CLAUDE_STATUSLINE_STATE_DIR/statusline-usage-fields.cache"

  CLAUDE_STATUSLINE_COST_LOADAVG=on run_statusline "$payload"
  [ "$status" -eq 0 ]
  printf '2\n' > "$fields"

  CLAUDE_STATUSLINE_COST_LOADAVG=on run_statusline "$payload"
  [ "$status" -eq 0 ]
  assert_line2_contains "≈10%"
  [ "$(tail -n 1 "$fields")" = complete ]
}

@test "render caches: symlinked OAuth cache follows its target" {
  local target="$BATS_TEST_TMPDIR/usage-target.json" payload
  payload=$(make_json cwd=/tmp cost=1.00 session=cache-session)
  printf '{"extra_usage":{"is_enabled":true,"used_credits":10000,"monthly_limit":100000}}\n' > "$target"
  mkdir -p "$CLAUDE_STATUSLINE_STATE_DIR"
  ln -sf "$target" "$CLAUDE_STATUSLINE_STATE_DIR/statusline-usage-cache.json"

  CLAUDE_STATUSLINE_COST_LOADAVG=on run_statusline "$payload"
  assert_line2_contains "≈10%"
  sleep 0.01
  printf '{"extra_usage":{"is_enabled":true,"used_credits":20000,"monthly_limit":100000}}\n' > "$target"
  CLAUDE_STATUSLINE_COST_LOADAVG=on run_statusline "$payload"
  assert_line2_contains "≈20%"
}
