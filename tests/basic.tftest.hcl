mock_provider "google" {
  mock_data "google_billing_account" {
    defaults = {
      id           = "012345-6789AB-CDEF01"
      display_name = "Example Billing Account"
      open         = true
    }
  }

  mock_data "google_project" {
    defaults = {
      number = "123456789012"
    }
  }

  mock_data "google_iam_policy" {
    defaults = {
      policy_data = "{\"bindings\":[{\"role\":\"roles/billing.admin\",\"members\":[\"user:admin@example.com\"]}]}"
    }
  }
}

run "minimal_defaults" {
  command = plan

  variables {
    billing_account_id = "012345-6789AB-CDEF01"
  }

  assert {
    condition     = length(google_billing_account_iam_policy.billing_account) == 0
    error_message = "Expected no authoritative IAM policy when iam_policy is null."
  }

  assert {
    condition     = length(google_billing_account_iam_member.billing_account) == 0
    error_message = "Expected no additive IAM members when iam_members is empty."
  }

  assert {
    condition     = length(google_billing_budget.budget) == 0
    error_message = "Expected no budgets when budgets is empty."
  }
}

run "authoritative_iam_policy" {
  command = plan

  variables {
    billing_account_id = "012345-6789AB-CDEF01"
    iam_policy = {
      "roles/billing.admin"  = ["user:admin@example.com"]
      "roles/billing.viewer" = []
    }
  }

  assert {
    condition     = length(google_billing_account_iam_policy.billing_account) == 1
    error_message = "Expected one authoritative IAM policy resource."
  }

  assert {
    condition     = length(google_billing_account_iam_member.billing_account) == 0
    error_message = "Expected no additive IAM member resources."
  }
}

run "additive_iam_members" {
  command = plan

  variables {
    billing_account_id = "012345-6789AB-CDEF01"
    iam_members = {
      "roles/billing.admin" = [
        "group:cloud-billing@example.com",
        "user:admin@example.com",
      ]
      "roles/billing.viewer" = [
        "user:viewer@example.com",
      ]
    }
  }

  assert {
    condition     = length(google_billing_account_iam_policy.billing_account) == 0
    error_message = "Expected no authoritative IAM policy resource when using iam_members."
  }

  assert {
    condition     = length(google_billing_account_iam_member.billing_account) == 3
    error_message = "Expected 3 additive IAM member resources."
  }
}

run "rejects_both_iam_policy_and_iam_members" {
  command = plan

  variables {
    billing_account_id = "012345-6789AB-CDEF01"
    iam_policy = {
      "roles/billing.admin" = ["user:admin@example.com"]
    }
    iam_members = {
      "roles/billing.viewer" = ["user:viewer@example.com"]
    }
  }

  expect_failures = [
    data.google_billing_account.account,
  ]
}

run "budget_legacy_and_mixed_thresholds" {
  command = plan

  variables {
    billing_account_id = "012345-6789AB-CDEF01"
    budgets = {
      "Default Budget" = {
        amount = 100
      }
      "Managed Spend Monitor" = {
        amount                           = 250
        alert_pubsub_topic               = "projects/example-billing/topics/budget-notifications"
        monitoring_notification_channels = ["projects/example-monitoring/notificationChannels/12345"]
        disable_default_iam_recipients   = true
        projects                         = ["example-project"]
        services                         = ["6F81-5844-456A"]
        threshold_rules = [
          { threshold_percent = 0.5, spend_basis = "CURRENT_SPEND" },
          { threshold_percent = 0.9, spend_basis = "CURRENT_SPEND" },
          { threshold_percent = 1.0, spend_basis = "CURRENT_SPEND" },
          { threshold_percent = 1.0, spend_basis = "FORECASTED_SPEND" },
        ]
      }
    }
  }

  assert {
    condition     = length(google_billing_budget.budget["Default Budget"].threshold_rules) == 3
    error_message = "Expected 3 default threshold rules on Default Budget."
  }

  assert {
    condition     = length(google_billing_budget.budget["Default Budget"].all_updates_rule) == 0
    error_message = "Expected no all_updates_rule when no pubsub/channel/disable_default_iam_recipients is set."
  }

  assert {
    condition     = length(google_billing_budget.budget["Managed Spend Monitor"].threshold_rules) == 4
    error_message = "Expected 4 mixed threshold rules on Managed Spend Monitor."
  }

  assert {
    condition     = google_billing_budget.budget["Managed Spend Monitor"].all_updates_rule[0].disable_default_iam_recipients == true
    error_message = "Expected disable_default_iam_recipients to be true."
  }

  assert {
    condition     = contains(google_billing_budget.budget["Managed Spend Monitor"].budget_filter[0].projects, "projects/123456789012")
    error_message = "Expected project ID to resolve to projects/<number>."
  }
}

run "rejects_disable_default_recipients_without_targets" {
  command = plan

  variables {
    billing_account_id = "012345-6789AB-CDEF01"
    budgets = {
      "Invalid Budget" = {
        amount                         = 100
        disable_default_iam_recipients = true
      }
    }
  }

  expect_failures = [
    var.budgets,
  ]
}

run "rejects_mixed_legacy_and_explicit_threshold_rules" {
  command = plan

  variables {
    billing_account_id = "012345-6789AB-CDEF01"
    budgets = {
      "Ambiguous Budget" = {
        amount               = 100
        alert_spent_percents = [0.5, 1.0]
        threshold_rules = [
          { threshold_percent = 1.0, spend_basis = "FORECASTED_SPEND" },
        ]
      }
    }
  }

  expect_failures = [
    var.budgets,
  ]
}
