# Keep lab session documentation in sonic-dev-lab

Date: 2026-09-05
Status: accepted

## Context

Development spans the sonic-dev-lab workspace and the sibling sonic-buildimage
checkout. Initial session documentation was created under buildimage, but the
user explicitly requested that it live under sonic-dev-lab. Copying the existing
buildimage guide into the lab also duplicated historical material and obscured
which repository owned commands and source paths.

## Decision

Keep lab agent guidance in sonic-dev-lab's root `AGENTS.md`, changing progress in
`docs/project-status.md`, and significant decisions in dated files under
`docs/decisions/`. Preserve existing `doc/` references and buildimage documentation;
link to them rather than copying or relocating their content. Label commands and
source references with their owning repository and execution environment.

## Alternatives and rationale

Keeping all new documents in buildimage would contradict the requested location.
Maintaining full copies in both repositories would create competing guidance.
Lab-owned progress documents with links to existing references preserve context
without duplicating build instructions and historical notes.

## Consequences and validation

Cross-repository relative links assume sibling checkouts with their current
names; other layouts require resolving the actual paths. Historical test results
remain dated observations, not current verification. This decision establishes
documentation ownership only; it does not endorse the experimental QoS scheduler
design or authorize implementation, deployment, or test execution.

The documents were moved and reviewed, referenced paths were checked, and the
original buildimage AGENTS.md was restored. See [agent guidance](../../AGENTS.md),
[project status](../project-status.md), and [record conventions](README.md).
