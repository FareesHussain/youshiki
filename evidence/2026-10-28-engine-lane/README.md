# Engine lane and call deadline, 28 Oct 2026

## Problem

`EngineClient` sent every non-image call to one serial `DispatchQueue`. When a source call did not
return, every later call waited behind it and the app looked frozen. The CPU watchdog kill of 03:28
(`90 s of CPU in 128 s`) is consistent with that state.

## Change

- The lane is an `OperationQueue` with `YoushikiPolicy.engineWorkerCount` (2) workers, so one stuck
  call no longer blocks the next.
- `EngineClient.call` has a deadline: `YoushikiPolicy.engineCallSeconds` (25 s). On expiry the caller
  gets `Engine.<method> did not answer within 25 s.` and the UI shows the error.
- A `ResumeOnce` guard makes sure the deadline and the real answer cannot both resume.
- The JVM call keeps running after the deadline; `startSlowCallWatch` logs it by name at 30 s.

## Verified on the iPhone 11

- Weeb Central opens with `Popular` / `Latest` on the new lane: `listSources`, `filters` and
  `popular` all complete.
- A source that fails shows its error row (`Couldn't load XAsiat Albums`) while the app stays
  responsive.

## The deadline, measured on the host

`./scripts/check-engine-deadline.sh` compiles `EngineClient.swift` with a stand-in `YKEngine` that
sleeps, and calls `EngineClient.call(_:_:deadline:)` with a 1 s deadline:

```
[check] ok: fast call returns ok
[check] ok: fast call keeps the answer
[check] ok: slow call names the deadline
[check] ok: slow call returns near the deadline, took 1.06 s
[check] PASS: engine deadline
```

The deadline parameter defaults to `YoushikiPolicy.engineCallSeconds` (25 s) in the app, so the check
is the only place a short value is used.

## Measured on the phone

The device engine trace recorded both deadlines:

```
814847220 failed latest Engine.latest did not answer within 25 s.
814847416 failed latest Engine.latest did not answer within 6 s.
```

The 25 s line is the call deadline; the 6 s line is the sources-list cover budget. The app stayed
responsive in both cases.
