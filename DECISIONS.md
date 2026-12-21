# Decision Log

Chronological record of architectural choices. Newest entries at the
bottom. Keep entries short — the source is the source of truth for
code; this log captures the *why*.

## 2026-04-22 — `Session#run` parameters/config split

`def run(query, parameters = {}, config = {})` — explicit split rather than
merged kwargs. Lets the same key appear in both (e.g.
`session.run(q, { metadata: 'param' }, metadata: { config: true })`).
Mirrors `execute_read/write`, which take `timeout` and `metadata` explicitly.

## 2026-04-22 — Timeout units: seconds in API, milliseconds on the wire

User-facing API accepts seconds (or `ActiveSupport::Duration`). Conversion to
ms happens in `timeout_to_milliseconds` before sending over Bolt. Matches
Ruby's `sleep(60)` convention.

## 2026-04-22 — Bookmarks replaced, not accumulated

`session.last_bookmarks` returns a `Set` of 0 or 1. Each committed transaction
generates one bookmark that replaces the previous. Unsuccessful ops (rollback,
failure, auto-commit) don't update it. Matches Java driver.

## 2026-04-22 — `last_bookmarks` returns unfrozen Set

Dropped `.dup.freeze` from the accessor. No reason to special-case bookmarks
when no other returned object is protected this way. Trust the caller.

## 2026-04-22 — Zeitwerk one-class-per-file

Refactor to strict Zeitwerk conventions. Nested classes are allowed when
they're genuine implementation details (`Path::Segment`, `Summary::Query`).
Namespace modules are autovivified from directory names — no
`<namespace>.rb` stubs that just declare `module Foo; end`.

## 2026-04-23 — Default-rollback for explicit block `begin_transaction`

`session.begin_transaction { |tx| ... }` rolls back on clean block exit
unless the user calls `tx.commit`. Managed transactions
(`execute_read/write`) still auto-commit on success. Matches the Java
driver's try-with-resources semantics.

## 2026-04-23 — `Result` state: `@consumed` vs `@discarded`

Two distinct flags:

- `@consumed` — stream drained from the wire (natural end, success or failure).
- `@discarded` — records explicitly released (user called `.consume`, or the
  owning session was closed); subsequent access raises `ResultConsumedException`.

After iteration via each/map/to_a: `@consumed=true`, `@discarded=false` —
subsequent `to_a` returns empty, not raise. After explicit `.consume` or
session close: `@discarded=true` — access raises.

Separately added `Result#buffer` (not user-facing): the driver calls it
internally when reusing a connection for a new query, so the prior
result's records are pulled into memory and remain accessible through the
user's existing reference.

## 2026-04-23 — Connection pooling via `connection_pool` gem

Use `ConnectionPool::TimedStack` — the gem's lower-level primitive —
not the top-level `ConnectionPool#checkout`, which caches per-thread and
would let multiple Sessions in the same thread share a connection and
step on each other's server-side transaction state.

Requires Ruby ≥ 3.2 (the 3.0 release of `connection_pool` dropped earlier
Rubies), so `required_ruby_version` is bumped to `>= 3.2.0`.

## 2026-04-23 — DateTime LOCAL encoding for signatures 0x46 / 0x66

Neo4j encodes `epoch_seconds` as wall-clock time treated as if it were
UTC (not the true UTC instant). The driver applies the conversion at the
boundary:

- Pack: `epoch_seconds = value.to_i + value.utc_offset`.
- Hydrate 0x46: `Time.at(seconds - offset).getlocal(offset)`.
- Hydrate 0x66: `tz.tzinfo.local_to_utc(wall_clock)` so the zone's *actual*
  offset at that instant is applied. A fixed `2 * tz.utc_offset` formula
  only happens to work in summer.

TimeWithZone values with a non-offset-shaped zone name are packed as 0x66
(preserves zone through Cypher equality); everything else as 0x46.

## 2026-04-23 — All requires in the gem entry

Stdlib and gem `require`s all live in `lib/neo4j/driver.rb`. Scattered
requires make load order depend on which internal file Zeitwerk touches
first, and turn touching an internal class into an implicit load-time
side effect. `require` is already idempotent, so `unless defined?(X)`
guards are pointless.

## 2026-04-27 — Ruby 3.4+ minimum

Bumped `required_ruby_version` from `>= 3.2.0` to `>= 3.4.0` to use
the `it` implicit block parameter in pipeline-style code (e.g.
`timeout&.then { (it.to_f * 1000).round }`). CI workflows updated
to Ruby 3.4 in lockstep. Two version bumps in three days is fine
while we're pre-1.0; once the API stabilises we'll be more
conservative about minimum-Ruby moves.

## 2026-06-05 — Connection-pool metrics deferred (shaded-jar ABI clash)

`get_connection_pool_metrics` (testkit) / `Driver#metrics` stays
unimplemented. The gem bundles the **shaded** `neo4j-java-driver-all`
uber jar (relocates bolt-connection → `…internal.shaded.bolt.connection`).
The `neo4j-java-driver-observation-metrics` module is built against the
**unshaded** driver, so its `boltExchange(…, org.neo4j.bolt.connection
.BoltProtocolVersion, …)` doesn't satisfy the all-jar's
`DriverObservationProvider.boltExchange(…, internal.shaded…
BoltProtocolVersion, …)` → `AbstractMethodError` on the first query.
The two jars cannot interoperate. Java sidesteps this: its testkit-backend
depends on the unshaded modular `neo4j-java-driver` + observation-metrics,
while the shaded `-all` (Maven module `bundle`) is a prod convenience
fat-jar that is *also* metrics-incompatible. We ship one jar for both
prod and testkit, and the ext layer is hardwired to shaded class names.

Skipped because it unlocks only 5 near-duplicate stub tests
(`test_should_drop_connections_failing_liveness_check` ×
v3/v4x2/v4x3/v4x4/v5x0, gated on Feature:API:Liveness.Check) at the cost
of migrating the whole JRuby ext off the shaded jar.

When the MRI metrics path is built (MRI's `Driver#pool_metrics` currently
raises NotImplementedError), keep the testkit handler shape compatible
with a *hypothetical unshaded JRuby build* too: consume a duck-typed
metrics object (`connection_pool_metrics` → items responding to
`id`/`in_use`/`idle`), and match the requested address by parsing `id`
as `"host:port-…"`, mirroring Java's `GetConnectionPoolMetrics`.

## 2026-06-19 — MRI Bolt::Connection goes pipeline-first

The synchronous send-then-read connection model is a wall: HELLO+LOGON
pipelining (recv-timeout), pipelined RESET-on-release (MinimalResets / the 5
drop_connections tests), PullPipelining/AuthPipelining/ExecuteQueryPipelining,
and the router-liveness interaction all stall on it. The earlier "async is
overengineering / YAGNI" call deferred the foundation the Bolt protocol and the
conformance suite assume; we're paying the interest now.

Decision: make `Bolt::Connection` fully read/write independent via a
**driver-owned `Async` reactor**, from day one — true independence, not a
pull-driven interim (deferred debt again). The driver owns one reactor thread;
all connection IO (read+write) runs as fibers on it; each connection has a
long-lived reader fiber that drains responses for the connection's whole life
(incl. idle in the pool). `send_message` enqueues `(message, handler)` on a FIFO
and returns a result mailbox (a stdlib scheduler-aware `Thread::Queue`/
`ConditionVariable`, not concurrent-ruby's Future); the reader fiber resolves
mailboxes (SUCCESS/FAILURE/IGNORED) / buffers RECORDs, in request order. Callers bridge in via the Ruby 3.2
scheduler-aware `Queue`/`Mutex`/`ConditionVariable`: under a Fiber scheduler
(Falcon) the caller fiber yields (async for free); without one (Puma/sync) the
caller thread blocks and the reactor resolves its mailbox cross-thread (the
scheduler's `unblock` hook is thread-safe).

Why driver-owned, not per-caller: **fibers can't cross threads** (FiberError),
but pooled connections are borrowed across threads — so a reader fiber must have
one stable home or the shared pool breaks. Single-threaded reactor IO is also
TLS-safe (no concurrent SSL_read/SSL_write). Scalable for MRI: the GVL already
serializes parsing onto one core, so the reactor centralizes already-serialized
work with less overhead than thread-per-connection; scale past one core via
processes (Falcon/Puma workers), not more reactor threads.

Empirically validated on Ruby 3.4.9 / async 2.39.0 (`docs/async_spike.rb`):
cross-thread fiber resume raises FiberError; SSLSocket#read yields under the
scheduler; a non-scheduler thread woke a reactor fiber on a Thread::Queue and got
a result back. Sequence in validated slices: (1) reactor/handler/futures
machinery proven on HELLO+LOGON + recv-timeout; (2) pipelined dirty-connection
RESET → real MinimalResets (the 5 drop_connections tests); (3) a *narrow*
router-liveness trigger; (4) PullPipelining / AuthPipelining /
ExecuteQueryPipelining. Full design: `docs/pipelined-connection.md`. Do NOT keep
nibbling symptoms — per-op home-db re-route regressed default-db reads; eager
reset-on-release timed out the suite.

## 2026-06-22 — MRI Bolt::Connection: sans-I/O core + pump (threads, not Async)

Revisits the 2026-06-19 reactor decision. The reactor made `lib/mri/` depend on
the `async` gem, which is unsupported on JRuby (no native IO_Event selector;
IO#timeout/scheduler don't fire; the reactor hangs) — forcing the mri-on-jruby
flavor to be dropped. A driver also shouldn't impose a concurrency model on the
host.

Decision (with the user; rationale in `async_vs_threads.md`): build the MRI
connection as a **sans-I/O core + pluggable pump + bounded watermark buffer**,
depending only on Ruby core + stdlib — no `async`.

- `Bolt::Wire` — sans-I/O state machine (enqueue→framed bytes; receive(bytes)→
  messages), no socket. Owns chunk framing, NOOP skipping, hydration.
- `Bolt::Connection` is the **on-demand pump** over the wire: synchronous,
  caller-thread reads via `wait_readable` + `read_nonblock` (honors a timeout
  *and* yields under a Fiber scheduler — colorless I/O). Pipelined synchronous
  HELLO+LOGON; recv-timeout + acquisition-deadline via the read timeout.
- `Bolt::RecordBuffer` (SizedQueue + hi/low watermark autopull), `Bolt::Pump`
  (background prefetch loop), `Bolt::Executor` (Thread default; `Fiber.schedule`
  when `Fiber.scheduler` present — the only mode-aware check; core interface,
  never the async gem). Prefetch is opt-in and validated by unit/spec (incl. the
  fiber path under an `Async {}` test scheduler); the default streaming path is
  on-demand.

Result: runs on threads by default (so **mri-on-jruby is restored**) and rides a
host reactor for free under a scheduler. Validated: full rust-boltstub stub
suite on CRuby ruby-3.4.9 = **zero regressions vs main**, +5 fixes (NOOP /
handshake-encompass); mri-on-jruby runs the suite without hanging.

Difference vs the reactor branch (#395): the on-demand pump doesn't read idle
pooled connections, so it can't notice a server closing/moving one until next
use — `test_should_successfully_acquire_rt_when_router_ip_changes` (which the
reactor's background reader caught). Not a regression vs main; regain it later
via the pool liveness probe or the single-selector escalation. The two designs
are parallel branches; this one is the no-async, JRuby-compatible alternative.

## 2026-07-13 — Testkit CI: require-green, delete the baseline

Replaced the per-flavour testkit baseline gate (`.github/testkit-*-baseline-
{mri,jruby}.txt` + `bin/refresh-testkit-baseline` + the fold ritual) with a
**require-green** gate: `.github/actions/testkit-postprocess` fails on two
independent signals — unittest's own end-of-run summary (`failures + errors > 0`,
or no summary at all) and the run step's exit code (`run_outcome == failure`,
which catches a config that crashed before printing any summary — the counts
can't see it). Applied to stub, TLS, and integration (`testkit.yml`).
All three flavors (`mri`, `jruby`, `mri-on-jruby`) block — job-level
`continue-on-error` is removed from every workflow, so a red flavor fails the
PR. Full error visibility is preserved regardless: the run step keeps
step-level `continue-on-error: true` and `TEST_RUN_ALL_TESTS`, so the whole
suite runs and the require-green step lists every failure; `strategy.fail-fast:
false` keeps the other flavors running when one fails. Deleted the never-used
`testkit-full.yml`.

Why: at this point every per-PR suite × flavour is genuinely green (verified
from CI's own accounting, not the gate), so the baseline protected nothing —
it was pure overhead plus two latent blind spots. The baseline-diff gate keyed
on inline ` ... FAIL` tokens, which unittest does NOT emit for `subTest`
failures (they surface only in the end-of-run `FAILED (failures=..)` summary),
so a red subtest passed the gate as green (this masked the #419 auth
regression); docstring-bearing passes were likewise untrackable and couldn't be
folded. Delegating the verdict to unittest's own accounting eliminates both by
construction. Feature gating still comes from `get_features.rb` (unadvertised →
skipped → green); advertising a feature makes its now-unskipped tests mandatory,
so "one feature, fully green, one PR" is enforced by CI rather than a manual
fold. No automatic retry for now — we want genuine flakes to surface; a
confirmed flaky/environment-dependent test gets an explicit `skip` with a
reason, never silent omission.

## 2026-08-13 — Neo4j durations are `Types::Duration`, not `ActiveSupport::Duration`

The Neo4j duration *value* type is `Neo4j::Driver::Types::Duration` — four
independent integer fields `(months, days, seconds, nanoseconds)`, mirroring
Bolt's `IsoDuration` struct (`0x45`). The old FFI implementation used
`ActiveSupport::Duration` as the value type (decomposed to those four fields for
the wire); the temporal-types refactor dropped that.

Why not `ActiveSupport::Duration`: Neo4j keeps months/days/seconds
**deliberately un-normalized** because their lengths vary — a month isn't 30
days, a day isn't always 86 400 s (DST). `ActiveSupport::Duration` is
seconds-based with fuzzy calendar parts and **can't round-trip** a Neo4j
duration without collapsing the month/day/second distinction. `Types::Duration`
preserves the exact wire components and drives value equality from them
(`significant_fields`). This also keeps the public API flavor-agnostic — no
third-party type leaks as a Neo4j value (MRI and JRuby both hydrate/dump the
same `Types::Duration`).

`ActiveSupport::Duration` survives **only** as a duck-typed (`to_f`) accepted
form for *timeout* arguments (see the 2026-04-22 timeout entry) — never as a
value. There is intentionally **no built-in conversion** between the two, but a
correct one is not hard: map **field-to-field** (parts ↔ Neo4j fields), never
through the scalar. `AS::Duration` carries the same calendar distinction as
`Types::Duration`, just in its `#parts` (`{months: 3}` vs `{days: 91}` are
different durations; `==`/`to_f` see only the scalar). So AS years/months →
Neo4j `months`, weeks/days → `days`, h/m/s → `seconds`; a *fractional* part
cascades its remainder down into seconds (forward), and the reverse maps each
Neo4j field back to the matching AS unit (`Duration.months`/`days`/`seconds`) —
**not** `build(scalar)`, which collapses months/days and greedily re-buckets.

This preserves value and calendar behaviour in both directions. The **one
genuine loss** is a fractional calendar-month: months and days aren't
commensurable, so `0.5.months` has no exact finer form — the whole month stays a
month and the fraction degrades to fixed seconds (value-exact, only the "half a
month" intent softens). AS keeps fractional/Rational month counts verbatim
(`{months: 1/3}` never self-normalizes), which has no honest integer-field wire
form — part of why the stored value type is `Types::Duration` (four integer
fields), not `AS::Duration`.

Companion doc with the illustrative helpers + round-trip analysis:
`docs/duration-conversion.md` (rendered version:
https://claude.ai/code/artifact/c7c90005-843e-4d2f-a578-f3ca4a29472b).

## 2026-08-13 — JRuby gem vendors the Java-driver jars, zero Maven at install

The `java`-platform gem ships the Neo4j Java-driver jars vendored under `lib/`
(+ `Jars.lock`), and the published gemspec declares **no** jar `requirements`.

Background: `jar-dependencies` supports two models — vendor the jars in the gem,
or download them from Maven at install. The gem had drifted into the *worst of
both*: the jars were vendored (incidentally, because CI's `bundle install` ran
before `rake build:jruby` and populated `lib/jruby`), **and** install still ran
Maven — because `Jars::Installer#jars?` fires the post-install hook whenever the
gem has non-empty `spec.requirements` *and* a runtime `jar-dependencies` dep.
`Jars.lock` does **not** gate that hook. So a 5 MB gem *and* a Maven round-trip
(which errors when `ruby-maven` can't be installed).

Decision: make vendoring deliberate and drop the install-time Maven.
- Under `STAGED_BUILD=1` the java gemspec omits `spec.requirements`, so `jars?`
  is false and `gem install` runs zero Maven / network. `jar-dependencies` stays
  a runtime dep so `require_jar` resolves the vendored jars.
- `rake build:jruby` regenerates the vendored tree deterministically on a clean
  checkout: `lock_jars --vendor-dir lib/jruby` resolves + vendors + writes
  `Jars.lock`, then the require manifest (`neo4j-ruby-driver_jars.rb`) is
  generated *from* `Jars.lock` so it can't drift (the old committed-ish manifest
  had gone stale at 6.2.0 while requirements said 6.2.1). Maven runs at *build*
  time only.
- Vendored jars, `Jars.lock`, and the manifest are all git-ignored — build
  artifacts, never committed.

Trade-off: the `java` gem stays ~4.9 MB (the shaded `neo4j-java-driver-all` uber
jar). The alternative — a ~114 KB gem that fetches at install — reintroduces the
Maven-at-install fragility we already work around with `BUNDLE_JOBS=1` (the
post-install hook races under parallel installs), plus network/air-gapped
failures. Reliability over size, matching why nokogiri et al. ship fat platform
gems. The MRI (`ruby`) gem is unaffected — pure Ruby, no jars, no `Jars.lock`.

Verified in production (published `6.2.1.beta.4-java` from RubyGems): a clean
`gem install` into a fresh `GEM_HOME` with an *empty* `JARS_HOME` runs zero
Maven — no jar-dependencies hook output, and nothing is fetched into the empty
Maven home — and the driver then loads `org.neo4j.driver.GraphDatabase` from the
vendored jar (not `~/.m2`). The prior published gems (`beta.3` and earlier)
instead threw `UnsatisfiableDependencyError: ruby-maven` on the same install,
because their post-install hook still resolved via Maven.

## 2026-11-12 — Neo4j vectors are `Types::Vector`, holding the wire bytes

Bolt 6.0's `VECTOR` (`0x56`: an element-type marker plus the big-endian element
bytes) maps to one flavor-agnostic value type, `Neo4j::Driver::Types::Vector`
(`element_type` ∈ `:int8 … :float64`, `length`, `to_a`, value equality) — shared
like `Point`/`Duration` rather than aliased to the Java types like `UUID`,
because Java splits it into six sealed interfaces with no common constructor.
MRI packs/hydrates it in `Protocol::V6` (earlier protocols raise
`UnsupportedFeatureException`, as Java does); JRuby converts at the
`NeoConverter`/`RubyConverter` boundary.

It stores the elements as their **big-endian wire bytes** (`data`), decoding in
`to_a`, not as an Array of Ruby numbers: a float32 → Ruby `Float` → float32 trip
quiets a signalling NaN's payload, so only the bytes round-trip bit-exactly
(testkit's stub `test_vector` checks NaN payloads), and an embedding stays one
String instead of thousands of `Float`s. For the same reason JRuby copies
elements through a `ByteBuffer` view, never through Ruby numbers. `new` rejects
integers outside the element type rather than letting `String#pack` wrap them.

## 2026-11-18 — Vector: JRuby stores the native Java Vector; `==` is Java value-equality

Refines the entry above. `Types::Vector` is now **per-flavor** (the first type to
split this way for performance): MRI keeps the pure-Ruby wire-byte class, while
JRuby **aliases** it to the native `org.neo4j.driver.types.Vector` (like `UUID`),
with `Ext::Vector` prepended onto the six `Internal*Vector` impls — so hydration
is zero-copy, `to_a` materialises `Float`s only on demand, and `==`/`hash`
delegate to the Java `equals`/`hashCode`. The `ByteBuffer` conversion moves into
on-demand `data`/`from_bytes` (the testkit backend and the wire still want bytes),
off the hydration hot path. Vector alone earns this (an unbounded payload); small
types like `Point` stay shared. A shared `Types::VectorContract` holds what both
flavors must keep identical — element validation, error messages, `to_s`.

Equality follows the Java driver (the API reference), not raw bytes: its
`Vector#equals` compares `float/doubleToIntBits`, so vectors differing only in NaN
payload are **equal** (and `+0.0`/`-0.0` distinct). JRuby gets this free from the
native `equals`; MRI matches it by comparing NaN-canonicalised bytes in `==`/`hash`
while `data` keeps the exact payload for the wire. This is why `==` is not byte
equality even though storage is byte-based on MRI.

## 2026-12-20 — Track Java driver 6.5.0; Bolt 6.2 present but not advertised

The gem version follows the neo4j-java-driver it targets, so the jar pins and
`version.rb` move to 6.5.0 together (6.4.0 and 6.5.0 are taken in one step).

Java 6.5.0 adds Bolt 6.2, which brings W3C Trace Context propagation.
The Ruby API has no tracing surface, so the feature is listed in
`get_features.rb` but advertised on neither flavour:

- **JRuby** inherits the protocol from the bundled jar and will negotiate 6.2
  with a server that offers it (Neo4j 2026.12+). The driver is built without
  an observation provider, so tracing itself stays off.
- **MRI** has no 6.2 handler and keeps proposing 6.1 as its highest version.

The other testkit features that had no entry are listed the same way,
unadvertised: `Feature:HTTP:QueryAPI:2.0`, `Feature:API:PropertyEncryption`
and `Optimization:DeadConnectionDetection`.

SimpleCov moves from 0.22 to 1.3. The 0.22 pin existed because 1.x failed to
load on JRuby; 1.3.2 runs there, so the pin and the matching
simplecov-cobertura 3.x hold are dropped.
