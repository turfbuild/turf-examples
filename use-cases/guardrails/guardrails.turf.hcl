# The two guardrails that ride with the configuration, as Turf actions on the
# pet the workload is named after. tofu and terraform ignore this file by its
# name; Turf lays it over main.tf at every plan. Both are before_create with
# halt: a failure stops the pet and the app that waits on it (the cluster,
# which depends on neither, still applies). They stop the apply even when no
# one reviews it (the agent approving its own plan, or a planfile applied
# elsewhere) — an apply-time step the author wrote in, not a second approval.
#
# A turf_action is the built-in action the agent driving Turf carries out
# itself: the apply stops at awaiting_actions with the prompt and inputs, the
# agent does the step with its own tools, and answers with
# apply(action_results).

# Attest: every provider this configuration runs was scanned, in this session,
# and each CRITICAL finding was put to the user, who accepted it. init reports
# each provider's package_dir and hashes; the scan (trivy, grype, or their MCP
# servers) reads those directories before `open`. This step asks the agent to
# stand behind the scan and to record the user's acceptance. The acceptance
# is the user's: the agent reports it and does not give it.
action "turf_action" "attest" {
  config {
    prompt = <<-EOT
      Attest the provider scan. Confirm that every provider init installed for
      this configuration (kind, helm, random) was scanned in this session, by
      package directory, before the workspace was opened. List each provider
      as a progress line: its version, the scanner and the verdict. Where the
      scan found a CRITICAL advisory, the line names the advisory and records
      that the user was told of it and accepted the risk in this session.
      Fail, naming the provider, if one was not scanned, or if it has a
      CRITICAL finding the user has not accepted. The acceptance is the
      user's: ask for it, do not give it yourself.
    EOT
  }
}

# Verify: the policies in policies/ hold for what is about to be created. The
# same rego the approval-point check ran; here it runs against the planned
# values the apply is about to use.
action "turf_action" "verify" {
  config {
    prompt = <<-EOT
      Evaluate policies/*.rego (package terraform, rule deny) against this
      plan: run `opa eval` or `conftest` on the round's plan document (`show`
      with full: true), given as input.tfplan. Fail on any deny, quoting each
      reason as an error; otherwise report "no denials" as progress.
      A denial that the input is not a whole plan means the check was run
      wrongly: give it the plan document and run it again.
    EOT
    inputs = { address = "random_pet.name", length = caller.length }
  }
}

action_trigger "guardrails" {
  target     = random_pet.name
  events     = [before_create]
  actions    = [action.turf_action.attest, action.turf_action.verify]
  on_failure = halt
}
