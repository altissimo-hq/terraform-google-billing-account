# The policy is authoritative: it replaces every role on the billing account.
# iam_policy = null (the default) leaves the account's IAM alone.
data "google_iam_policy" "billing_account" {
  count = var.iam_policy == null ? 0 : 1
  dynamic "binding" {
    for_each = {
      for role, members in var.iam_policy : role => members
      if length(members) > 0
    }
    content {
      role    = binding.key
      members = binding.value
    }
  }
}

resource "google_billing_account_iam_policy" "billing_account" {
  count              = var.iam_policy == null ? 0 : 1
  billing_account_id = local.billing_account_id
  policy_data        = data.google_iam_policy.billing_account[0].policy_data
}
