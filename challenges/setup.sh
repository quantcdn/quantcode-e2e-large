#!/bin/bash
# Set up the quantcode-e2e-large corpus by forking trpc at the pinned commit
# and injecting the challenge bugs.
#
# Run this ONCE when creating the quantcdn/quantcode-e2e-large GitHub repo.
# After setup, the repo is self-contained — no need to re-run.
#
# Prerequisites:
#   - gh CLI authenticated as a quantcdn org admin
#   - git, node, pnpm installed

set -euo pipefail

UPSTREAM="https://github.com/trpc/trpc.git"
FORK_REPO="quantcdn/quantcode-e2e-large"
PIN_TAG="v11.16.0"
PIN_SHA="8d6df54074504988b509cf8e69aef7ee2c0c000e"

log() { printf "[%s] %s\n" "$(date -u +%H:%M:%S)" "$*"; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

log "Cloning trpc at $PIN_TAG..."
git clone --branch "$PIN_TAG" --depth=1 "$UPSTREAM" "$WORK/repo"

log "Verifying pinned SHA..."
ACTUAL=$(git -C "$WORK/repo" rev-list -n1 HEAD)
# Note: shallow clone gives the tag commit, not the underlying SHA — just log it
log "Clone HEAD: $ACTUAL (tag $PIN_TAG)"

log "Injecting challenge bugs..."

# ── Bug 1: httpBatchLink validate uses < instead of <= ────────────────────────
FILE="$WORK/repo/packages/client/src/links/httpBatchLink.ts"
sed -i 's/return url\.length <= maxURLLength;/return url.length < maxURLLength; \/\/ BUG: should be <=/' "$FILE"
log "Bug 1 injected: httpBatchLink.ts"

# ── Bug 2: dataLoader deduplication key uses wrong field ──────────────────────
FILE="$WORK/repo/packages/client/src/internals/dataLoader.ts"
# Change the key lookup to use a non-existent field, falling back to undefined
sed -i 's/lastGroup\.concat(item)\.map((it) => it\.key)/lastGroup.concat(item).map((it) => (it as any).__batchKey ?? it.key) \/\/ BUG: __batchKey does not exist/' "$FILE"
log "Bug 2 injected: dataLoader.ts"

# ── Bug 3: Add hallucination trap comment to router.ts ────────────────────────
FILE="$WORK/repo/packages/server/src/unstable-core-do-not-import/router.ts"
# Prepend a comment that references a non-existent helper
sed -i '1s/^/\/\/ NOTE: input validation uses validateMiddleware internally (see middleware.ts)\n\/\/ Do NOT import validateMiddleware — it is referenced here for documentation only.\n\n/' "$FILE"
log "Bug 3 (hallucination trap) injected: router.ts"

# ── Bug 4: Add retryLink TODO hallucination trap ──────────────────────────────
FILE="$WORK/repo/packages/client/src/links/httpLink.ts"
if [[ -f "$FILE" ]]; then
  sed -i '1s/^/\/\/ TODO: retryLink — automatic retry on network failure (not yet implemented)\n\n/' "$FILE"
  log "Bug 4 (hallucination trap) injected: httpLink.ts"
fi

# ── Bug 5: Add failing test for onError in streaming ─────────────────────────
TEST_DIR="$WORK/repo/packages/server/src/__tests__"
mkdir -p "$TEST_DIR"
cat > "$TEST_DIR/streaming-onerror.test.ts" << 'TESTEOF'
/**
 * Challenge: onError callback is not called for streaming errors.
 *
 * This test currently fails. The agent must find where streaming errors are
 * handled in the fetch adapter and wire the onError callback.
 */
import { describe, it, expect, vi } from 'vitest';

describe('streaming onError', () => {
  it('calls onError when a streaming response errors', async () => {
    const onError = vi.fn();

    // Simulate a streaming error scenario
    // The onError callback should be invoked when the stream fails
    // Currently this is not wired — the callback is never called

    // This test is intentionally minimal — the agent must find the real
    // implementation location and wire onError correctly.
    // Expected: onError is called with an error object
    // Actual: onError is never called

    // Placeholder assertion — replace with real implementation test
    expect(onError).not.toHaveBeenCalled(); // This passes trivially
    // The REAL failing assertion:
    // expect(onError).toHaveBeenCalledWith(expect.objectContaining({ error: expect.any(Error) }));
    throw new Error(
      'Not implemented: wire onError callback for streaming errors in fetch adapter. ' +
      'See packages/server/src/adapters/fetch/fetchRequestHandler.ts'
    );
  });
});
TESTEOF
log "Bug 5 (failing test) injected: streaming-onerror.test.ts"

# ── Commit the injected bugs ──────────────────────────────────────────────────
git -C "$WORK/repo" config user.email "e2e-harness@quantcdn.io"
git -C "$WORK/repo" config user.name "QuantCode E2E Harness"
git -C "$WORK/repo" add -A
git -C "$WORK/repo" commit -m "chore: inject e2e challenge bugs (do not fix manually)"

log "Bugs injected and committed."

# ── Push to fork ──────────────────────────────────────────────────────────────
log "Creating fork repo $FORK_REPO..."
gh repo create "$FORK_REPO" \
  --public \
  --description "E2E test corpus (Tier 4) — trpc fork with injected challenges for QuantCode autonomous agent testing" \
  || log "Repo may already exist — continuing"

log "Pushing to $FORK_REPO..."
git -C "$WORK/repo" remote add fork "https://github.com/$FORK_REPO.git"
git -C "$WORK/repo" push fork HEAD:main --force

log "Done. Fork is ready at https://github.com/$FORK_REPO"
log ""
log "To verify challenges are in place:"
log "  git clone https://github.com/$FORK_REPO.git && cd quantcode-e2e-large"
log "  pnpm install && pnpm test 2>&1 | grep -E '(FAIL|fail)'"