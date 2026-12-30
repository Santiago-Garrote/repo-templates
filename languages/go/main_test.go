package main

import "testing"

func TestGreeting(t *testing.T) {
	if got := greeting(); got != "hello from app" {
		t.Fatalf("unexpected greeting: %q", got)
	}
}
