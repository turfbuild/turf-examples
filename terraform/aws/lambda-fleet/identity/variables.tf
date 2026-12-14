variable "aws_region" {
  description = "Region of the issuer's bucket and of the fleet."
  type        = string
  default     = "us-west-2"
}

variable "issuer_bucket" {
  description = "Name of the bucket that publishes the issuer's two files. Bucket names are global, so pick one of your own."
  type        = string
}

variable "issuer_files" {
  description = "Directory `turf-engine issuer export --out` wrote."
  type        = string
  default     = "public"
}

variable "project" {
  description = "The engine's project (TURF_ENGINE_PROJECT): the first name in every token's subject."
  type        = string
  default     = "platform"
}

variable "stack" {
  description = "The stack's name, as given to init."
  type        = string
  default     = "lambda-fleet"
}

variable "workspace" {
  description = "The workspace's name, as given to open."
  type        = string
  default     = "default"
}

variable "name_prefix" {
  description = "The fleet's name_prefix. The roles may touch only names that begin with it."
  type        = string
  default     = "turf-hello"
}
