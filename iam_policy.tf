# Authoritative IAM policy: replaces every role on the billing account.
# iam_policy = null (the default) leaves the authoritative policy unmanaged.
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

# Additive IAM members: ensures each role/member pair is present without
# removing other members on the billing account. Mutually exclusive with
# iam_policy.
locals {
  iam_member_bindings = merge([
    for role, members in var.iam_members : {
      for member in members :
      "${role}|${member}" => {
        role   = role
        member = member
      }
    }
  ]...)
}

resource "google_billing_account_iam_member" "billing_account" {
  for_each = local.iam_member_bindings

  billing_account_id = local.billing_account_id
  role               = each.value.role
  member             = each.value.member
}
