terraform {
  # Versión mínima de Terraform (1.10+ trae el candado nativo en S3)
  required_version = ">= 1.10"

  # El contratista: el provider oficial de AWS, versión 6.x
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # La caja fuerte del inventario
  backend "s3" {
    bucket       = "tfstate-224796772664-use2"                  # el bucket que acabas de crear
    key          = "aws-sre-platform/network/terraform.tfstate" # la "carpeta" dentro del bucket
    region       = "us-east-2"
    encrypt      = true # cifrado
    use_lockfile = true # el letrero de "ocupado"
  }
}

# Configuración del contratista: en qué ciudad trabaja
provider "aws" {
  region = "us-east-2"
}
