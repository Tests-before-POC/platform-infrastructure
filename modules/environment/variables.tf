variable "team" {
  type = string
  validation {
    condition     = can(regex("^team-[a-z0-9]{1,10}$", var.team))
    error_message = "The team is the folder name, for example team-a."
  }
}
variable "application" {
  type = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,18}[a-z0-9]$", var.application))
    error_message = "The application name has 3-20 characters: small letters, digits and dashes."
  }
}
variable "environment" {
  type = string
  validation {
    condition     = contains(["test", "uat", "prod"], var.environment)
    error_message = "Allowed environments: test, uat, prod."
  }
}
variable "size" {
  type        = string
  description = "How much the environment may use in total."
  validation {
    condition     = contains(["small", "medium"], var.size)
    error_message = "Allowed sizes: small, medium."
  }
}
variable "entry" {
  type        = object({ service = string, port = number })
  description = "The only service that can be reached from outside the environment."
}
variable "gateway" {
  type        = string
  description = "Namespace of the shared gateway."
  default     = "platform-gateway"
}
