# shellcheck shell=bash
# gh-runs.sh -- shared GitHub Actions run-scan helpers.
#
# Sourced by tools/assess-job-timings.sh and tools/assess-experiment-accuracy.sh,
# which both need the same two things: a sample of recent COMPLETED runs of one
# workflow, and one projection of every job in each of those runs. Keeping the
# pair here means the sampling rule is defined once, so the two tools cannot
# drift into reporting different N for the same window.
#
# Not a standalone script: it has no shebang and is not executable. Source it
# relative to the calling script so a checkout runs with no install step:
#
#   TOOLS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
#   # shellcheck source=lib/gh-runs.sh
#   source "$TOOLS_DIR/lib/gh-runs.sh"
#
# Requires: gh (its --jq does the JSON projection, so no separate jq binary).
#
# --- Sampling semantics --------------------------------------------------
#
# `--runs N` means N completed runs, not N runs of any status. `gh run list
# --limit N` returns the N most recent runs whatever their status, and a busy
# repo's most recent runs are mostly in progress or cancelled, so filtering
# after the fact turns a request for 20 samples into a sample of 6 without
# saying so. Both tools close by telling the reader that a delta only counts if
# it clears the stddev across a meaningful N, which is not a claim either tool
# can make while silently shrinking N.
#
# gh run list has no offset or page flag (only --limit), so "get more" means
# re-listing a wider window: the limit starts at N and doubles until N completed
# runs are in hand, the workflow's history runs out, or the cap is reached. Each
# listing is one API call and each window is a superset of the previous one, so
# the cost is a handful of calls and GH_RUNS_LISTED describes the final window.
#
# The scan stops widening at GH_RUNS_MAX_LIST (default 300, raised to N if N is
# larger, since N completed runs can never be found in a window smaller than N).
# The cap bounds a pathological case: a workflow whose recent history is almost
# entirely cancelled runs would otherwise page back through its whole history.
#
# --- Optional cache ------------------------------------------------------
#
# Set GH_RUNS_CACHE_DIR to reuse per-run job data across invocations. A
# completed run's jobs never change, so a cache hit is always correct; the run
# list itself is never cached, since it changes with every new run.
#
# Entries are $GH_RUNS_CACHE_DIR/<repo>/<run-id>.<view>.tsv. The view is part of
# the key because the projection is applied by gh at fetch time (that is what
# keeps jq off the dependency list), so what lands on disk is projected rows
# rather than the raw run JSON. Both tools asking for the same view over the
# same window therefore share entries; asking for different views does not.
#
# The cache is opt-in and never expires. It is keyed by run id, and only ids
# that reached a success/failure conclusion are ever fetched, so no entry can go
# stale. Deleting the directory is the only maintenance it has.

# Views: the name a caller passes to gh_runs_job_rows, mapped to the gh --jq
# projection and the row shape it emits.
#
#   timings      name <TAB> startedAt <TAB> completedAt <TAB> conclusion
#                Jobs with no timestamps, or with the 0001-01-01T00:00:00Z
#                sentinel GitHub reports for a job that never started, are
#                dropped here rather than downstream: a skipped job is not a
#                fast job, and the sentinel start would otherwise turn into a
#                multi-millennium duration that swamps every real mean.
#   conclusions  name <TAB> conclusion
#                Every job, including ones with no timestamps: a job with no
#                timing data still has a conclusion worth comparing.
gh_runs_view_filter() {
  case "$1" in
    timings)
      printf '%s' '.jobs[] | select(.startedAt != null and .completedAt != null and .startedAt != "0001-01-01T00:00:00Z") | [.name, .startedAt, .completedAt, .conclusion] | @tsv'
      ;;
    conclusions)
      printf '%s' '.jobs[] | [.name, .conclusion] | @tsv'
      ;;
    *)
      echo "gh-runs: unknown view: $1" >&2
      return 1
      ;;
  esac
}

# gh_runs_collect REPO WORKFLOW TARGET [BRANCH]
#
# Collects up to TARGET completed (success or failure) run ids, widening the
# listing window as described above. Sets, for the caller to read:
#
#   GH_RUNS_IDS        array of run ids, most recent first, at most TARGET
#   GH_RUNS_SAMPLED    ${#GH_RUNS_IDS[@]}
#   GH_RUNS_COMPLETED  completed runs seen in the final window (>= SAMPLED)
#   GH_RUNS_LISTED     runs of any status in the final window
#   GH_RUNS_SHORTFALL  empty when SAMPLED == TARGET, otherwise the reason
#
# Returns nonzero only if gh itself fails. An empty result is a success with
# GH_RUNS_SAMPLED=0; the caller decides whether that is fatal.
gh_runs_collect() {
  local repo="$1" workflow="$2" target="$3" branch="${4:-}"

  local cap="${GH_RUNS_MAX_LIST:-300}"
  if ! [[ "$cap" =~ ^[0-9]+$ ]] || (( cap < 1 )); then
    echo "gh-runs: GH_RUNS_MAX_LIST must be a positive integer, got: $cap" >&2
    return 1
  fi
  (( cap < target )) && cap="$target"

  local limit="$target"
  (( limit > cap )) && limit="$cap"

  GH_RUNS_IDS=()
  GH_RUNS_SAMPLED=0
  GH_RUNS_COMPLETED=0
  GH_RUNS_LISTED=0
  GH_RUNS_SHORTFALL=""

  local rows id conclusion
  local -a list_args
  while :; do
    # One call returns both numbers this scan has to report: every listed run
    # (to say how wide the window was) and its conclusion (to say which ones
    # count as a sample). Filtering in bash rather than in the --jq expression
    # is what keeps the listed count available at all.
    list_args=(--repo "$repo" --workflow "$workflow" --limit "$limit"
               --json "databaseId,conclusion"
               --jq '.[] | [.databaseId, .conclusion] | @tsv')
    [[ -n "$branch" ]] && list_args+=(--branch "$branch")
    if ! rows=$(gh run list "${list_args[@]}"); then
      echo "gh-runs: gh run list failed for workflow '$workflow' in $repo" >&2
      return 1
    fi

    GH_RUNS_IDS=()
    GH_RUNS_LISTED=0
    GH_RUNS_COMPLETED=0
    while IFS=$'\t' read -r id conclusion; do
      [[ -z "$id" ]] && continue
      GH_RUNS_LISTED=$((GH_RUNS_LISTED + 1))
      case "$conclusion" in
        success|failure)
          GH_RUNS_COMPLETED=$((GH_RUNS_COMPLETED + 1))
          if (( ${#GH_RUNS_IDS[@]} < target )); then
            GH_RUNS_IDS+=("$id")
          fi
          ;;
      esac
    done <<<"$rows"
    GH_RUNS_SAMPLED=${#GH_RUNS_IDS[@]}

    (( GH_RUNS_SAMPLED >= target )) && return 0

    if (( GH_RUNS_LISTED < limit )); then
      # The window was wider than the history, so widening again cannot help.
      GH_RUNS_SHORTFALL="the workflow has only $GH_RUNS_LISTED run(s) in this repo/branch, $GH_RUNS_COMPLETED of them completed"
      return 0
    fi
    if (( limit >= cap )); then
      GH_RUNS_SHORTFALL="the scan stopped at the $cap-run listing cap (raise GH_RUNS_MAX_LIST to look further back)"
      return 0
    fi

    limit=$((limit * 2))
    (( limit > cap )) && limit="$cap"
  done
}

# gh_runs_print_scope TARGET
#
# The listed/sampled block both tools print, so both report the same three
# numbers in the same words. Distinguishing them is the point: "sampled 6" under
# a header that says 20 is how a noise-floor result gets presented as a finding.
gh_runs_print_scope() {
  local target="$1"
  printf 'Runs listed:    %-6s (most recent of any status)\n' "$GH_RUNS_LISTED"
  printf 'Runs completed: %-6s (success or failure)\n' "$GH_RUNS_COMPLETED"
  if [[ -n "$GH_RUNS_SHORTFALL" ]]; then
    printf 'Runs sampled:   %-6s (asked for %s: %s)\n' "$GH_RUNS_SAMPLED" "$target" "$GH_RUNS_SHORTFALL"
  else
    printf 'Runs sampled:   %-6s (--runs %s)\n' "$GH_RUNS_SAMPLED" "$target"
  fi
}

# gh_runs_job_rows REPO VIEW RUN_ID
#
# Prints one row per job for a single run, in the view's shape. Strict: a gh
# failure is returned to the caller with gh's own stderr intact, because for an
# explicitly named run "gh could not read it" and "this run has no jobs with
# usable data" are different answers and must not print the same message.
gh_runs_job_rows() {
  local repo="$1" view="$2" run_id="$3"

  local filter
  filter=$(gh_runs_view_filter "$view") || return 1

  if [[ -z "${GH_RUNS_CACHE_DIR:-}" ]]; then
    gh run view "$run_id" --repo "$repo" --json jobs --jq "$filter"
    return
  fi

  # Repo is part of the path because a cache directory can be shared between
  # repos, and a run id only identifies a run within one.
  local cache_dir="$GH_RUNS_CACHE_DIR/$repo" cache_file tmp
  cache_file="$cache_dir/$run_id.$view.tsv"
  if [[ -f "$cache_file" ]]; then
    cat "$cache_file"
    return 0
  fi
  mkdir -p "$cache_dir" || return 1
  # Written to a temp name and renamed, so an interrupted fetch cannot leave a
  # truncated file that later looks like a valid empty result.
  tmp="$cache_file.$$.tmp"
  if ! gh run view "$run_id" --repo "$repo" --json jobs --jq "$filter" >"$tmp"; then
    rm -f "$tmp"
    return 1
  fi
  mv -f "$tmp" "$cache_file"
  cat "$cache_file"
}

# gh_runs_collect_jobs REPO VIEW OUTFILE
#
# Appends the rows for every run id in GH_RUNS_IDS to OUTFILE. Tolerant, unlike
# gh_runs_job_rows: a run gh cannot read is skipped and the scan continues, so
# one unreadable run does not cost the whole sample. The run stays counted in
# GH_RUNS_SAMPLED, which is what lets the callers report it as scanned but
# contributing nothing.
#
# The conclusions view is prefixed with the run id, because control and shadow
# jobs may only be paired within the run they ran in.
gh_runs_collect_jobs() {
  local repo="$1" view="$2" outfile="$3"
  local run_id rows line

  for run_id in "${GH_RUNS_IDS[@]}"; do
    rows=$(gh_runs_job_rows "$repo" "$view" "$run_id" 2>/dev/null) || continue
    [[ -z "$rows" ]] && continue
    if [[ "$view" == "conclusions" ]]; then
      while IFS= read -r line; do
        printf '%s\t%s\n' "$run_id" "$line"
      done <<<"$rows" >>"$outfile"
    else
      printf '%s\n' "$rows" >>"$outfile"
    fi
  done
}
