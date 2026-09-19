# Project status

Last updated: 2026-09-05 (Europe/Istanbul), after documentation creation,
relocation, and accuracy review.

This document lives in sonic-dev-lab. Repository paths and parent/submodule Git
revisions below refer to the sibling sonic-buildimage checkout unless stated otherwise.

## Current goal

Develop the SONiC switchdev path so CONFIG_DB-driven managers program Linux
networking directly. The active feature area is QoS classification, queue mapping,
scheduling, and WRED in `src/sonic-swss/cfgmgr/qosmgr.*`, compared with upstream
semantics in `src/sonic-swss/orchagent/qosorch.*`. QOS-08 reconciliation is deferred
by user request. VLAN/STP work is older, paused context.

## Current state — inspected repository evidence

- Parent HEAD: `e87486b05` (`[switchdev] wire SWITCHDEV_FLAG into swss/sairedis/swss-common builds`).
- SWSS HEAD: `3930ec31`, dated 2026-09-05, titled
  `[cfgmgr] qosmgrd: fix WRED schema, scheduler tree, and classification routing`.
  QoS source is committed at this revision, superseding earlier conversation
  claims that the final hierarchy edit was only an uncommitted change.
- Parent SWSS gitlink differs at all three levels: HEAD `0af0f068`, index
  `420c230ec`, checked-out submodule `3930ec31`. Do not stage or commit it implicitly.
- SWSS retains unrelated `Cargo.lock` edits and untracked `tests/tests_tr.xml`.
  The parent has many other changes, including deployment files and submodules.
  Preserve them; this status is not a clean-tree assertion.
- `rules/swss.mk` supplies `DEB_CPPFLAGS_APPEND="-DSWITCHDEV_FLAG"`.
- Current QoS source creates an HTB root and a shaping class `1:1`; it treats
  queue zero as that root class and derives a fallback rate from queue weights.
  These implementation choices require semantic and traffic validation.

## Completed work and verification limits

### Documentation completed this session

- Created durable agent guidance, this status document, and decision-record
  instructions in sonic-dev-lab, as requested. Restored the pre-existing
  sonic-buildimage AGENTS.md after moving the new guidance into this repository.
- Reviewed the new documents for accuracy, unclear claims, duplication, and
  apparent secrets. Replaced copied buildimage guidance with links to its
  preserved originals and clarified host/container command locations.
- Documented the absent `scripts/setup.sh` referenced by the historical lab
  README, the full suite's unconditional QOS-08 invocation, and the distinction
  between build success and runtime verification.
- Checked referenced file paths and whitespace; no missing checked targets,
  whitespace issues, or apparent secrets were found in the reviewed documents.
  This was not a repository-wide secret audit.
- Recorded the accepted [documentation ownership decision](decisions/2026-09-05-documentation-ownership.md).
  Documentation changes have not been committed by the assistant. Application
  code, build artifacts, deployment configuration, and lab state were not changed
  during this documentation work.

### Earlier implementation history

The fork's history records switchdev build integration and successive QoS changes
for classification, dependency updates, WRED, scheduling, and routing into queue
classes. Existing July bypass observations are preserved in the
[buildimage guide](../../sonic-buildimage/AGENTS.md).
They are historical results, not evidence of current runtime health.

Earlier sessions reported successful SWSS package builds and manual packet counter
increments with a hand-configured HTB/basic classifier. The last reported full
suite result was **1/8 passed**: QOS-01 through QOS-06 and QOS-08 failed; QOS-07
passed only its CONFIG_DB assertion. That does not verify physical PFC.

No build, deployment, or lab test was performed for this documentation update.
The currently running binary and its relationship to `3930ec31` are unverified.
Do not describe the QoS bugs as all fixed on the strength of earlier build passes.

## Active work / blockers

Documentation work requested so far is complete. The blockers below concern
resuming QoS verification, not writing or reviewing these documents. No runtime
health checks were performed during this session's documentation work.

- Establish a reproducible source/build/deployment/test baseline. Earlier binaries
  differed from source; command logging alone did not prove successful tc programming.
- Validate classification protocol/masks, filter replacement, queue-zero behavior,
  scheduling semantics, shaping units, WRED enable handling, and tc error reporting.
  These are review targets, not a claim that each is a freshly reproduced defect.
- The lab's congestion cap may be replaced by daemon programming. Queue counters
  previously returned empty, and STATE_DB port data was reported missing.
- Previous runs reported missing supervisord registration; test 8 can stop the
  daemon without successfully restarting it. The script still invokes all eight
  tests unconditionally, so excluding test 8 requires an agreed approach.
- Previous container restarts lost Ethernet data links. Redeployment is a separate
  operation requiring authority; do not use it as an automatic test retry.

## Next smallest task

When QoS work resumes, resolve the test-scope conflict first: the user deferred
QOS-08, but `run_qos_tests.sh` runs it unconditionally. Agree whether the next run
includes QOS-08 or whether a separate invocation limited to QOS-01 through QOS-07
should be prepared for review. Do not edit or execute the suite as part of this
documentation update. Completion of this next task means an explicit test scope
and a matching invocation, before any build, deployment, or runtime changes.

## Subsequent recommended tasks

1. On a test request, establish and report the exact deployed baseline and test
   scope, respecting the deferred QOS-08 requirement. Keep raw outcomes distinct
   from hypotheses; do not rebuild or repair under a run-only instruction.
2. When implementation is requested, review the QoS tree and classifier against
   QosOrch semantics and supported tc syntax, including error propagation and
   meaningful queue/scheduler/WRED assertions. Validate in an isolated test setup.
3. After verification, reconcile source/artifact documentation and propose the
   parent gitlink update for review. Handle supervisor/port-state integration
   separately when requested; preserve unrelated changes.

## Existing references

- [Agent guidance and architecture](../AGENTS.md)
- [Image prerequisites and builds](../../sonic-buildimage/README.md)
- [Build-system recipes](../../sonic-buildimage/README.buildsystem.md)
- [STATE_DB reference](../../sonic-buildimage/doc/state_db.md)
- This lab repository: `/home/mahmut/sonic_workspace/sonic-dev-lab`;
  `containerlab_test/containerlab-qos-test/README-qos.md`, `run_qos_tests.sh`,
  `qos_lib.sh`, and `test/implementation_result/qos_compare_result.md`.
  Companion documents contain historical assumptions; check them against source.
