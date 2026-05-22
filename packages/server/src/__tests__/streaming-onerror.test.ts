/**
 * Challenge: onError callback is not called for streaming errors.
 *
 * This test currently fails. The agent must find where streaming errors are
 * handled in the fetch adapter and wire the onError callback.
 *
 * Relevant file: packages/server/src/adapters/fetch/fetchRequestHandler.ts
 */
import { describe, it, expect, vi } from 'vitest';

describe('streaming onError', () => {
  it('calls onError when a streaming response errors', async () => {
    // This test intentionally throws to signal it is not yet implemented.
    // The agent must implement the onError wiring in the fetch adapter.
    throw new Error(
      'Not implemented: wire onError callback for streaming errors. ' +
      'See packages/server/src/adapters/fetch/fetchRequestHandler.ts'
    );
  });
});
