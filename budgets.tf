locals {
  budget_project_ids = toset(flatten([
    for b in var.budgets : b.projects != null ? b.projects : []
  ]))

  budget_threshold_rules = {
    for name, b in var.budgets : name => (
      b.threshold_rules != null
      ? [
        for r in b.threshold_rules : {
          threshold_percent = r.threshold_percent
          spend_basis       = r.spend_basis != null ? r.spend_basis : "CURRENT_SPEND"
        }
      ]
      : [
        for pct in(b.alert_spent_percents != null ? b.alert_spent_percents : [0.5, 0.7, 1.0]) : {
          threshold_percent = pct
          spend_basis       = b.alert_spend_basis != null ? b.alert_spend_basis : "CURRENT_SPEND"
        }
      ]
    )
  }
}

data "google_project" "budget_projects" {
  for_each   = local.budget_project_ids
  project_id = each.value
}

resource "google_billing_budget" "budget" {
  for_each = var.budgets

  billing_account = local.billing_account_id
  display_name    = each.key

  budget_filter {
    projects = (
      each.value.projects != null && length(each.value.projects) > 0
      ? [for id in each.value.projects : "projects/${data.google_project.budget_projects[id].number}"]
      : null
    )
    credit_types_treatment = (
      each.value.credit_types_treatment != null
      ? each.value.credit_types_treatment
      : "INCLUDE_ALL_CREDITS"
    )
    services = (
      each.value.services != null && length(each.value.services) > 0
      ? [for id in each.value.services : "services/${id}"]
      : null
    )
    labels = (
      each.value.labels != null && length(each.value.labels) > 0
      ? each.value.labels
      : null
    )
    calendar_period = each.value.calendar_period == "CUSTOM" ? null : each.value.calendar_period

    dynamic "custom_period" {
      for_each = each.value.calendar_period == "CUSTOM" ? [1] : []
      content {
        start_date {
          day   = tonumber(split("-", each.value.custom_period_start_date)[0])
          month = tonumber(split("-", each.value.custom_period_start_date)[1])
          year  = tonumber(split("-", each.value.custom_period_start_date)[2])
        }
        end_date {
          day   = tonumber(split("-", each.value.custom_period_end_date)[0])
          month = tonumber(split("-", each.value.custom_period_end_date)[1])
          year  = tonumber(split("-", each.value.custom_period_end_date)[2])
        }
      }
    }
  }

  amount {
    specified_amount {
      units = tostring(each.value.amount)
    }
  }

  dynamic "threshold_rules" {
    for_each = local.budget_threshold_rules[each.key]
    content {
      threshold_percent = threshold_rules.value.threshold_percent
      spend_basis       = threshold_rules.value.spend_basis
    }
  }

  dynamic "all_updates_rule" {
    for_each = (
      each.value.alert_pubsub_topic != null ||
      length(each.value.monitoring_notification_channels != null ? each.value.monitoring_notification_channels : []) > 0 ||
      each.value.disable_default_iam_recipients == true
    ) ? [1] : []
    content {
      pubsub_topic                     = each.value.alert_pubsub_topic
      monitoring_notification_channels = each.value.monitoring_notification_channels != null ? each.value.monitoring_notification_channels : []
      disable_default_iam_recipients   = each.value.disable_default_iam_recipients != null ? each.value.disable_default_iam_recipients : false
    }
  }
}

variable "budgets" {
  description = <<-EOT
    Budgets to create, keyed by display name. amount is in the billing account's
    currency. projects takes project IDs (empty: the whole account), services takes
    service IDs without the services/ prefix (e.g. 6F81-5844-456A for Compute Engine;
    empty: all services). Use threshold_rules to mix CURRENT_SPEND and FORECASTED_SPEND
    rules in one budget, or alert_spent_percents + alert_spend_basis for a uniform list
    (defaults to 50%, 70% and 100% of CURRENT_SPEND). Set disable_default_iam_recipients
    = true to send alerts only to alert_pubsub_topic / monitoring_notification_channels
    without emailing billing admins and users.
  EOT
  type = map(object({
    alert_pubsub_topic               = optional(string)
    alert_spend_basis                = optional(string)
    alert_spent_percents             = optional(list(number))
    amount                           = number
    calendar_period                  = optional(string)
    credit_types_treatment           = optional(string)
    custom_period_end_date           = optional(string)
    custom_period_start_date         = optional(string)
    disable_default_iam_recipients   = optional(bool)
    labels                           = optional(map(string))
    monitoring_notification_channels = optional(list(string))
    projects                         = optional(list(string))
    services                         = optional(list(string))
    threshold_rules = optional(list(object({
      threshold_percent = number
      spend_basis       = optional(string, "CURRENT_SPEND")
    })))
  }))
  default = {}

  validation {
    condition = alltrue([
      for b in values(var.budgets) : b.labels == null ? true : length(b.labels) <= 1
    ])
    error_message = "Only 0 or 1 labels may be supplied per budget filter."
  }

  validation {
    condition = alltrue([
      for b in values(var.budgets) : (
        b.threshold_rules == null || (b.alert_spent_percents == null && b.alert_spend_basis == null)
      )
    ])
    error_message = "Specify either threshold_rules or alert_spent_percents/alert_spend_basis, not both."
  }

  validation {
    condition = alltrue([
      for b in values(var.budgets) : !(
        b.disable_default_iam_recipients == true &&
        b.alert_pubsub_topic == null &&
        length(b.monitoring_notification_channels != null ? b.monitoring_notification_channels : []) == 0
      )
    ])
    error_message = "disable_default_iam_recipients = true requires alert_pubsub_topic or monitoring_notification_channels."
  }

  validation {
    condition = alltrue([
      for b in values(var.budgets) : (
        b.calendar_period != "CUSTOM" ||
        (b.custom_period_start_date != null && b.custom_period_end_date != null)
      )
    ])
    error_message = "calendar_period = \"CUSTOM\" requires custom_period_start_date and custom_period_end_date (DD-MM-YYYY)."
  }
}
