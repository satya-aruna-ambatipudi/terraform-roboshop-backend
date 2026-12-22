variable "project" {
  default = "roboshop"
}

variable "environment" {
  default = "dev"
}

variable "instance_type" {
  default = "t3.micro"
}

variable "component" {
    type = string
}

variable "region" {
  default = "us-east-1"
}

variable "app_version" {
    type = string
    default = "v4"
}

variable "rule_priority" {
  type = number
}