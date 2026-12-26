module "budget" {
  for_each        = var.budgets
  source          = "terraform-google-modules/project-factory/google//modules/budget"
  version         = "18.4.0"
  billing_account = local.billing_account_id
  display_name    = each.key
  amount          = each.value.amount

  alert_pubsub_topic               = each.value.alert_pubsub_topic
  alert_spend_basis                = coalesce(each.value.alert_spend_basis, "CURRENT_SPEND")
  alert_spent_percents             = coalesce(each.value.alert_spent_percents, [0.5, 0.7, 1])
  calendar_period                  = each.value.calendar_period
  credit_types_treatment           = coalesce(each.value.credit_types_treatment, "INCLUDE_ALL_CREDITS")
  custom_period_end_date           = each.value.custom_period_end_date
  custom_period_start_date         = each.value.custom_period_start_date
  labels                           = each.value.labels == null ? {} : each.value.labels
  monitoring_notification_channels = each.value.monitoring_notification_channels == null ? [] : each.value.monitoring_notification_channels
  projects                         = each.value.projects == null ? [] : each.value.projects
  services                         = each.value.services == null ? [] : each.value.services
}

variable "budgets" {
  description = <<-EOT
    Budgets to create, keyed by display name. amount is in the billing account's
    currency. projects takes project IDs (empty: the whole account), services takes
    service IDs without the services/ prefix (e.g. 6F81-5844-456A for Compute Engine;
    empty: all services). Alerts default to 50%, 70% and 100% of current spend,
    counting all credits.
  EOT
  type = map(object({
    alert_pubsub_topic               = optional(string),
    alert_spend_basis                = optional(string),
    alert_spent_percents             = optional(list(number)),
    amount                           = number
    calendar_period                  = optional(string)
    credit_types_treatment           = optional(string)
    custom_period_end_date           = optional(string)
    custom_period_start_date         = optional(string)
    labels                           = optional(map(string))
    monitoring_notification_channels = optional(list(string))
    projects                         = optional(list(string))
    services                         = optional(list(string))
  }))
  default = {}
}
