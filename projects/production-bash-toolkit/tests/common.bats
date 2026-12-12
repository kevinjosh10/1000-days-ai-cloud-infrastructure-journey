#!/usr/bin/env bats

setup() {
    # shellcheck source=../lib/common.sh
    source "$BATS_TEST_DIRNAME/../lib/common.sh"
    TEST_DIR="$(mktemp -d)"
}

teardown() {
    rm -rf "$TEST_DIR"
}

@test "Detects a non-empty file" {
    echo "Hello World" > "$TEST_DIR/test.txt"
    run is_non_empty_file "$TEST_DIR/test.txt"
    [ "$status" -eq 0 ]
}

@test "Rejects an empty file" {
    touch "$TEST_DIR/empty.txt"
    run is_non_empty_file "$TEST_DIR/empty.txt"
    [ "$status" -eq 1 ]
}

@test "Rejects a missing file" {
    run is_non_empty_file "$TEST_DIR/missing.txt"
    [ "$status" -eq 1 ]
}

@test "Detects an installed command" {
    run require_command bash
    [ "$status" -eq 0 ]
}

@test "Rejects a missing command" {
    run require_command command_that_does_not_exist_12345
    [ "$status" -eq 127 ]
    [[ "$output" == *"Required command not found"* ]]
}

@test "Extracts a file extension" {
    run get_file_extension "backup.tar"
    [ "$status" -eq 0 ]
    [ "$output" = "tar" ]
}

@test "Rejects a filename without extension" {
    run get_file_extension "backup"
    [ "$status" -eq 1 ]
}
