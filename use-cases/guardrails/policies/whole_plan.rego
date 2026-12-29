# Refuse an input that is not a whole plan. The other rules look for changes in
# `input.tfplan.resource_changes`, and where that is missing they find nothing to
# deny, so a plan nobody checked would pass. The plan document given bare, not
# under `tfplan`, is one way to get there; this turns that slip into a denial.
#
# `format_version` is in every `tofu show -json` plan. `resource_changes` is not:
# a plan that changes no resource leaves it out.
package terraform

import rego.v1

deny contains "the input is not a whole plan (no format_version at input.tfplan): pass {\"tfplan\": <the plan document show returns>}" if {
	not input.tfplan.format_version
}
