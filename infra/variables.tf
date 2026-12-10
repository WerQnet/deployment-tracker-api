variable "image" {
  description = "The published Deployment Tracker API image pinned to a Git commit."
  type        = string
  default     = "ghcr.io/werqnet/deployment-tracker-api:920e5de8245f8f51748113a62a9c63b03f48cec4"
}

variable "internal_port" {
  description = "The port the service listens on inside the container."
  type        = number
  default     = 8080
}

variable "host_port" {
  description = "The port published on the host."
  type        = number
  default     = 8080
}

variable "restart_policy" {
  description = "The Docker restart policy for the application container."
  type        = string
  default     = "no"
}
