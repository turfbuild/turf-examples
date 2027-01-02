# The fleet's health: every node that is not in maintenance is Ready and
# schedulable. A node in var.maintenance is cordoned on purpose, so it does not
# count.
#
# A check, not a precondition: a false one is a warning, never a failed plan,
# so a node that went NotReady does not stop the run that would take it into
# maintenance. It reads the nodes through a data source of its own, so the
# answer is the cluster's at that moment. On Turf, with the checks interval on,
# it is also evaluated between runs, and a failure that persists opens a
# check_failed notice.
#
# Only the check's own asserts can read its data source, so the list of
# offending nodes is spelled out twice: once to decide, once to name them.
check "nodes_ready" {
  data "kubernetes_nodes" "fleet" {}

  assert {
    condition = length([
      for n in data.kubernetes_nodes.fleet.nodes : n
      if !contains(var.maintenance, n.metadata[0].name) && (
        n.spec[0].unschedulable == true ||
        !anytrue([for c in n.status[0].conditions : c.type == "Ready" && c.status == "True"])
      )
    ]) == 0
    error_message = "Not Ready or cordoned, and not in maintenance: ${join(", ", sort([
      for n in data.kubernetes_nodes.fleet.nodes : n.metadata[0].name
      if !contains(var.maintenance, n.metadata[0].name) && (
        n.spec[0].unschedulable == true ||
        !anytrue([for c in n.status[0].conditions : c.type == "Ready" && c.status == "True"])
      )
    ]))}"
  }
}
