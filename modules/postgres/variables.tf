variable "application" {
  type = string
}
variable "namespace" {
  type = string
}
variable "databases" {
  type        = map(string)
  description = "Database name => the only service that may use it."
  validation {
    condition     = length(var.databases) <= 5 && alltrue([for d, s in var.databases : can(regex("^[a-z][a-z0-9]{1,20}$", d)) && d != "postgres"])
    error_message = "Up to 5 databases, names from small letters and digits, and not postgres."
  }
}
