variable "team" {
  type = string
}
variable "application" {
  type = string
}
variable "environments" {
  type = list(string)
}
variable "config_repo" {
  type        = string
  description = "Repository with the desired state of the application, in the same organisation."
  validation {
    condition     = can(regex("^[a-z0-9-]{3,50}$", var.config_repo))
    error_message = "Give only the repository name, without the organisation and without https."
  }
}
variable "folder" {
  type        = string
  default     = ""
  description = "Folder of the application in the repository. Empty when the repository holds only this application."
  validation {
    condition     = can(regex("^[a-z0-9-]*$", var.folder))
    error_message = "Give one folder name, without slashes."
  }
}
variable "organisation" {
  type    = string
  default = "Tests-before-POC"
}
