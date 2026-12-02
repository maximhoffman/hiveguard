# Full-tree `add` build — findings deferred to the final fix wave

Findings from task reviews that affect neither a false "clean" nor the
critical core. Each is fixed in the wave-5 fix wave, not in a round of its own.

## T1 — the gate (`bin/add-gate.sh`)

Source: Sonnet re-review of the T1 fix wave, 2026-12-02.

1. **A network timeout is no longer retried.** The service class is taken
   after dropping words that contain "/", so `i/o timeout` (and
   `net/http: TLS handshake timeout`) never match. The run ends "could not
   be checked" without the two retries. Fails closed. Fix: match the timeout
   wording before the word-dropping step; add a test with the real line
   `… read tcp 10.0.0.1:5->1.2.3.4:443: i/o timeout`.
2. **Test gap: exemption of the gate's own config line.** A mutation that
   turns the full-line match into a prefix match passes all tests. Not
   exploitable (the path is under the gate's own temp folder). Add a test.
3. **Test gap: per-attempt truncation of the empty config.** No test has a
   stub write into the config on attempt 1 and check it on attempt 2.
4. **`run_bounded`**: a process that detaches before the limit survives;
   each call costs at least one second. Noted in a comment; revisit when the
   manager resolvers use it.
