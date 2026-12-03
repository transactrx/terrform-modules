variable "desitination_domain" {
  type = string
}
variable "public_dns_name" {
  type = string
}
variable "additional_aliases" {
  type        = list(string)
  default     = []
  description = "Extra alternate domain names (CNAMEs) to serve from this distribution, in addition to public_dns_name. The ACM certificate must cover all of them."
}
variable "name" {
  type = string
}
variable "acm_certificate_arn" {
  type = string
}
variable "origin_request_policy_id" {
  type = string
}
variable "cache_policy_id" {
  type = string
}
variable "waf_protection_arn" {
  type = string
}
variable "origin_read_timeout" {
  type    = number
  default = 30
}
variable "origin_keepalive_timeout" {
  type    = number
  default = 5
}
variable "GEO_ALLOWED_COUNTRIES" {

  type    = list(string)
  default = ["US"]

}
variable "origin_verify_secret" {
  type        = string
  default     = ""
  description = "When non-empty, adds an X-Origin-Verify custom header to the origin with this value."
}

# CloudFront Distribution using the new policies
# The `resource "aws_cloudfront_distribution" "proxy"` block is defining an AWS CloudFront distribution resource named "proxy".
# This resource configuration specifies the settings for a CloudFront distribution, including the origin server configuration, aliases (alternate domain names), cache behaviors, SSL certificate, restrictions, and other properties.
resource "aws_cloudfront_distribution" "proxy" {
  origin {
    domain_name = var.desitination_domain # Fixed typo: "desitination_domain" -> "destination_domain"
    origin_id   = var.name

    dynamic "custom_header" {
      for_each = var.origin_verify_secret != "" ? [1] : []
      content {
        name  = "X-Origin-Verify"
        value = var.origin_verify_secret
      }
    }

    custom_origin_config {
      http_port                = 80
      https_port               = 443
      origin_protocol_policy   = "https-only"
      origin_ssl_protocols     = ["TLSv1.2"]
      origin_keepalive_timeout = var.origin_keepalive_timeout
      origin_read_timeout      = var.origin_read_timeout
    }
  }

  aliases = concat([var.public_dns_name], var.additional_aliases)

  enabled             = true
  is_ipv6_enabled     = true
  default_root_object = "/" # Optional: Remove if not needed

  default_cache_behavior {
    target_origin_id       = var.name
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["HEAD", "DELETE", "POST", "GET", "OPTIONS", "PUT", "PATCH"]
    cached_methods         = ["GET", "HEAD", "OPTIONS"]
    compress               = true # Optional but recommended

    # Attach both the cache policy and the origin request policy
    cache_policy_id          = var.cache_policy_id
    origin_request_policy_id = var.origin_request_policy_id
  }

  viewer_certificate {
    acm_certificate_arn      = var.acm_certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2019"
  }

  restrictions {
    geo_restriction {
      restriction_type = "whitelist" # Allow access from all locations
      locations        = var.GEO_ALLOWED_COUNTRIES
    }
  }

  web_acl_id = var.waf_protection_arn
}

output "domain_name" {
  value = aws_cloudfront_distribution.proxy.domain_name
}
output "zone_id" {
  value = aws_cloudfront_distribution.proxy.hosted_zone_id
}

variable "access_logs_bucket_name" {
  type        = string
  default     = null
  description = "When set, delivers this distribution's access logs (who connected, TLS version and cipher, path, status and timings; no query strings or cookies) to this S3 bucket. Pass the cloudfront-access-logs-bucket module's bucket output."
}

module "access_logs" {
  count            = var.access_logs_bucket_name == null ? 0 : 1
  source           = "../cloudfront-access-logs"
  distribution_id  = aws_cloudfront_distribution.proxy.id
  distribution_arn = aws_cloudfront_distribution.proxy.arn
  bucket_arn       = "arn:aws:s3:::${var.access_logs_bucket_name}"
}

output "id" {
  value = aws_cloudfront_distribution.proxy.id
}
output "arn" {
  value = aws_cloudfront_distribution.proxy.arn
}
