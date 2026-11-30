variable "vpc_cidr" {
  description = "Rango de direcciones del vecindario"
  type        = string
  default     = "10.0.0.0/16"
}

variable "subnets" {
  description = "Las cuatro calles: nombre => rango, barrio (AZ) y si es pública"
  type = map(object({
    cidr   = string
    az     = string
    public = bool
  }))
  default = {
    "pub-a"  = { cidr = "10.0.1.0/24", az = "us-east-2a", public = true }
    "pub-b"  = { cidr = "10.0.2.0/24", az = "us-east-2b", public = true }
    "priv-a" = { cidr = "10.0.11.0/24", az = "us-east-2a", public = false }
    "priv-b" = { cidr = "10.0.12.0/24", az = "us-east-2b", public = false }
  }
}
