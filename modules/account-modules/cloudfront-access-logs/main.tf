# Delivers a CloudFront distribution's access logs (standard logging v2) to
# an S3 bucket. The default field list records who connected and with which
# TLS version and cipher; it leaves out URL paths, query strings, cookies and
# referers so request contents (possible PHI) never reach the bucket.
# CloudFront log delivery resources must live in us-east-1.

variable "distribution_id" {
  type = string
}

variable "distribution_arn" {
  type = string
}

variable "bucket_arn" {
  type        = string
  description = "S3 bucket ARN, e.g. the cloudfront-access-logs-bucket module's arn output."
}

variable "record_fields" {
  type = list(string)
  default = [
    "timestamp",
    "DistributionId",
    "x-edge-request-id",
    "x-edge-location",
    "c-ip",
    "asn",
    "x-host-header",
    "cs(User-Agent)",
    "cs-protocol-version",
    "sc-status",
    "ssl-protocol",
    "ssl-cipher",
  ]
}

resource "aws_cloudwatch_log_delivery_source" "this" {
  name         = "cloudfront-${var.distribution_id}"
  log_type     = "ACCESS_LOGS"
  resource_arn = var.distribution_arn
}

resource "aws_cloudwatch_log_delivery_destination" "this" {
  name          = "cloudfront-${var.distribution_id}-s3"
  output_format = "json"

  delivery_destination_configuration {
    destination_resource_arn = var.bucket_arn
  }
}

resource "aws_cloudwatch_log_delivery" "this" {
  delivery_source_name     = aws_cloudwatch_log_delivery_source.this.name
  delivery_destination_arn = aws_cloudwatch_log_delivery_destination.this.arn
  record_fields            = var.record_fields

  s3_delivery_configuration {
    suffix_path = "cloudfront/{DistributionId}/{yyyy}/{MM}/{dd}/{HH}"
  }
}
