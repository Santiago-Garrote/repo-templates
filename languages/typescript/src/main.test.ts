import assert from "node:assert/strict";
import { test } from "node:test";
import { greet } from "./main.ts";

test("greet", () => {
  assert.equal(greet("world"), "hello world");
});
