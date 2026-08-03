# Case Study: A Reactor With No Hub (Debezium, Measurement 1)

Every other worked example in this repository comes from Apicurio Registry, a
reactor whose `app` module holds 48.6% of the test files. That is the
HUB_AFFECTED column of the decision table: a project where one module's tests
run on most PRs, so module-level test skipping has a low ceiling no matter how
precise the change-detection is. The opposite column, a reactor with NO dominant
module, had no worked example at all. This is it.

Debezium (`debezium/debezium`) is the contrast. It is a large, active Maven
reactor whose test files are spread across many connector modules, none of which
dominates. Measuring it with `assess-test-weight.sh` is the first half of the
"assess first" argument: it shows what a non-hub-dominated reactor looks like in
the tool's output, and why the same technique that retired on Apicurio Registry
qualifies for an experiment here.

## Measurement 1: the distribution

Measured 2026-08-03 against `debezium/debezium` at commit `c39ebdec`
(`--depth 1 --single-branch`, the default-branch tip that day), with
`tools/assess-test-weight.sh` at its defaults. Every figure below was
independently recomputed with a plain `find` over the checkout and matched the
tool exactly, the standard cross-check this playbook applies to its own numbers.

Total test files: **1105**.

The largest rows:

| Module | Files | Share |
|---|---:|---:|
| `debezium-connector-jdbc` | 186 | 16.8% |
| `debezium-connector-common` | 118 | 10.7% |
| `debezium-connector-oracle` | 113 | 10.2% |

**No hub.** At the default 40% threshold the tool flags nothing. The largest
module holds 16.8%, under half the line. This is the structural opposite of
Apicurio Registry: where `app` alone held 48.6%, Debezium's tests are spread
thinly across roughly a dozen connector modules of comparable size.

This matters because the hub flag is the first input to the decision table. On
Apicurio Registry it retired affected-module detection before any experiment:
the hub's tests run on most PRs, so skipping individual modules rarely helps.
On Debezium the flag does not fire, so the question is open, which is the
QUALIFIES outcome the decision table had no worked example for.

## Why Measurements 2 through 4 are not reproduced here

The remaining three measurements each require something this case study cannot
provide honestly, and the right move is to say so rather than to invent numbers.

**Measurement 2 (dependency closure) is not applicable.** It walks the closure
of the hub module. Debezium has no hub, so there is no closure to walk, and
`assess-dependency-closure.sh` would refuse (it requires a hub). This is not a
gap in the example; it is the measurement correctly reporting that the structural
property it detects is absent. A reactor with no hub does not need its closure
measured to know module-level skipping has room to work: the room is visible in
Measurement 1's spread.

**Measurements 3 and 4 (PR mix and job-timing variance) require authenticated
`gh` access to the live repository.** They sample real merged PRs and real
workflow runs. This case study was produced offline against a shallow clone, with
no credentials, so reproducing them here would mean either fabricating a sample
or quoting numbers whose provenance a reader could not check. Both are exactly
the failure this playbook exists to prevent. A maintainer running the assessment
against their own checkout supplies the credentials and gets these for real;
`tools/assess-all.sh` threads all four together when it can.

What those two measurements would add, on a real run: Measurement 3 would show
what share of Debezium's PRs touch a single connector (and so could skip the
others' tests), and Measurement 4 would establish the timing noise floor a
before/after delta has to clear. The structural case for trying the technique is
already made by Measurement 1 alone; Measurements 3 and 4 decide whether it pays
off in practice.

## What this example calibrates

A reader who has only seen Apicurio Registry's output has one shape to compare
against: one module at ~49%, a clear hub. A reader who has also seen Debezium
has the contrast: the same tool, same defaults, producing an empty hub verdict
and a long flat tail of comparable modules. That contrast is what lets someone
point the tool at their own reactor and read the result, rather than guessing
whether 16.8% is "big" or "small". It is big enough that Debezium's tests are not
concentrated in one place, and that is the whole point of the measurement.

This is a positive use of the method that the Apicurio example could not show:
"assess first" talked a team out of a technique there. Here it would talk a team
into measuring further, because the structural disqualifier is absent.
