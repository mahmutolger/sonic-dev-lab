# Agent guidance for sonic-dev-lab

## Purpose and architecture

This repository is a SONiC virtual-switch development lab: scripts prepare and
run Docker-based experiments, containerlab topologies exercise networking, and
documentation records implementation findings. Application source and image
build recipes live in the sibling `../sonic-buildimage` checkout, not here.

| Location in this repository | Purpose |
|---|---|
| `scripts/` | Environment, run, and component build helpers |
| `scripts/lib/` | Shared helper functions |
| `containerlab_test/` | Lab topologies, setup, cleanup, and integration tests |
| `test/` | Feature tests and implementation comparisons |
| `doc/` | Existing architecture and development references |
| `docs/project-status.md` | Dated progress, evidence, blockers, and next tasks |
| `docs/decisions/` | Significant technical decisions |

The sibling buildimage repository produces per-ASIC installers, Docker images,
and Debian packages. Its host `Makefile` delegates through `Makefile.work`, which
launches the build environment; `slave.mk` runs package recipes inside it.
`rules/` holds recipes, `src/` holds component sources and submodules,
`dockers/` and `platform/` define images/platform integration, and `target/`
contains artifacts. The switchdev work uses CONFIG_DB-driven managers to program
Linux networking directly; current feature scope is in the status document.

Read existing references rather than duplicating them:

- [Lab overview](README.md) (historical quick-start assumptions need checking).
- [Current status](docs/project-status.md).
- [Buildimage prerequisites](../sonic-buildimage/README.md).
- [Build recipe architecture](../sonic-buildimage/README.buildsystem.md).
- [Preserved buildimage guidance and July history](../sonic-buildimage/AGENTS.md).
- [Lab switchdev analysis](doc/switchdev_bypass.md).
- [STATE_DB reference](../sonic-buildimage/doc/state_db.md).
- [QoS lab instructions](containerlab_test/containerlab-qos-test/README-qos.md).

Cross-repository links assume sibling checkouts named `sonic-dev-lab` and
`sonic-buildimage`. On another machine, resolve their actual locations first.
The lab README mentions `scripts/setup.sh`, which is absent in this checkout;
do not assume that quick-start command works.

## Safety and scope

- Never commit secrets, credentials, private keys, tokens, or sensitive database
  dumps. Review staged content, including generated files and logs.
- Ask before adding dependencies, changing deployment configuration, or making
  destructive database/data changes. Documentation commands are references,
  not standing permission to execute them.
- Preserve unrelated staged, unstaged, and untracked work in both repositories
  and submodules. Avoid broad staging, reset, clean, and recursive deletion.
- A run-only test request does not authorize code changes, builds, deployment,
  or environment repair. Lab tests themselves mutate configuration and kernel
  state; check their scope and honor explicit exclusions.
- Stop immediately when asked. Consult the dated status for deferred work.
- Previous containerlab node restarts removed data links. Do not restart nodes
  as a routine diagnostic. A whole SWSS deb replaces multiple daemons; do not
  install it as an implicit single-daemon update.
- For source changes, work in the owning component repository. Not every
  buildimage `src/` directory is a submodule; check ownership first. Commit
  submodule changes separately and update the parent gitlink only when requested.

## Install and build commands

These are reference commands, not checks performed during documentation review.
Host prerequisite installation requires approval. From sonic-buildimage:

```bash
cd /home/mahmut/sonic_workspace/sonic-buildimage
SONIC_DIR="$PWD" bash scripts/prerequisites.sh
```

For a fresh checkout, initialize submodules and configure the virtual-switch
platform. Inspect existing dirty submodules before using `make init`:

```bash
cd /home/mahmut/sonic_workspace/sonic-buildimage
make init
make configure PLATFORM=vs
```

Build a Bookworm SWSS package explicitly, or a full image:

```bash
cd /home/mahmut/sonic_workspace/sonic-buildimage
make BLDENV=bookworm -f Makefile.work target/debs/bookworm/swss_1.0.0_amd64.deb
make SONIC_BUILD_JOBS=4 all
```

These are alternative scopes, not a requirement to run both. An existing deb can
make a target a no-op. Verify artifact provenance and build output; do not
automatically delete artifacts to force a rebuild. Test execution also depends
on configuration such as `BUILD_SKIP_TEST`; make success alone proves neither a
fresh build nor runtime correctness.

## Run and test commands

There is no single development-server command for this lab. Deployment and setup
are topology-specific; consult the linked QoS README before requesting those
operations. For an already prepared QoS lab, on the host:

```bash
cd /home/mahmut/sonic_workspace/sonic-dev-lab/containerlab_test/containerlab-qos-test
bash ./run_qos_tests.sh
```

This requires Docker access, host `jq`, configured lab interfaces, host-container
traffic tools including `iperf3`, and a running QoS daemon. The script invokes
QOS-01 through QOS-08 unconditionally and has no skip flag. It changes CONFIG_DB
and kernel state, runs cleanup on exit, and test 8 attempts daemon stop/start.
If test 8 is excluded, resolve that scope conflict before invoking the full
script; do not silently change the script or claim it was skipped.

For SWSS unit checks, first enter the build environment from the host:

```bash
cd /home/mahmut/sonic_workspace/sonic-buildimage
make BLDENV=bookworm -f Makefile.work sonic-slave-bash
```

Then, inside that environment, after SWSS dependencies, configuration, and build
are available:

```bash
make -C /sonic/src/sonic-swss check
```

The check target comes from SWSS Autotools test configuration. It does not replace
traffic testing of the deployed daemon.

## Lint and review checks

No universal lint target was identified in the inspected buildimage root
makefiles. Use the affected component's checks. The following are whitespace and
shell syntax checks, not substitutes for a full linter or traffic tests:

```bash
cd /home/mahmut/sonic_workspace/sonic-dev-lab
git diff --check
git diff --cached --check
bash -n containerlab_test/containerlab-qos-test/run_qos_tests.sh
git -C ../sonic-buildimage/src/sonic-swss diff --check
```

Git diff omits untracked files; review new documentation explicitly as well.

## Conventions and definition of done

Follow nearby code and existing helpers. Lab shell scripts use Bash; QoS scripts
use strict error handling. SWSS uses C++ `.h`/`.cpp` files, four-space indentation,
`SWSS_LOG_*` logging, table handlers, and Autotools `Makefile.am` targets.
Buildimage recipes use target metadata such as `_SRC_PATH`, `_DEPENDS`, and
`_RDEPENDS`; use the linked build guide for details.

When a commit is requested, use a descriptive component-prefixed subject and a
`Signed-off-by: Name <email>` trailer consistent with the project's DCO convention.
Do not commit merely because implementation is complete.

Definition of done for implementation: implement the agreed scope, run applicable
tests, review the complete diff including submodules, and update relevant docs.
Record exact test commands, failures/skips, source revision, and artifact identity
when relevant. Report unfinished behavior as unfinished. Documentation-only work
requires content, link, and diff review, not live lab execution.
