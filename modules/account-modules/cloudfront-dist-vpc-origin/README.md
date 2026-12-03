# cloudfront-dist-vpc-origin

## Usage

```hcl
module "cloudfront-dist-vpc-origin" {
  source = "git::git@github.com:transactrx/terrform-modules.git//modules/account-modules/cloudfront-dist-vpc-origin"

  # ... see inputs below
}
```

<!-- BEGIN_TF_DOCS -->
## Requirements

No requirements.

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | n/a |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_access_logs"></a> [access\_logs](#module\_access\_logs) | ../cloudfront-access-logs | n/a |

## Resources

| Name | Type |
|------|------|
| [aws_cloudfront_distribution.proxy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudfront_distribution) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_access_logs_bucket_name"></a> [access\_logs\_bucket\_name](#input\_access\_logs\_bucket\_name) | When set, delivers this distribution's access logs (who connected, TLS version and cipher, path, status and timings; no query strings or cookies) to this S3 bucket. Pass the cloudfront-access-logs-bucket module's bucket output. | `string` | `null` | no |
| <a name="input_acm_certificate_arn"></a> [acm\_certificate\_arn](#input\_acm\_certificate\_arn) | n/a | `string` | n/a | yes |
| <a name="input_cache_policy_id"></a> [cache\_policy\_id](#input\_cache\_policy\_id) | n/a | `string` | n/a | yes |
| <a name="input_destination_domain"></a> [destination\_domain](#input\_destination\_domain) | n/a | `string` | n/a | yes |
| <a name="input_name"></a> [name](#input\_name) | n/a | `string` | n/a | yes |
| <a name="input_origin_request_policy_id"></a> [origin\_request\_policy\_id](#input\_origin\_request\_policy\_id) | n/a | `string` | n/a | yes |
| <a name="input_public_dns_name"></a> [public\_dns\_name](#input\_public\_dns\_name) | n/a | `string` | n/a | yes |
| <a name="input_vpc_origin_id"></a> [vpc\_origin\_id](#input\_vpc\_origin\_id) | ID of the aws\_cloudfront\_vpc\_origin created separately | `string` | n/a | yes |
| <a name="input_waf_protection_arn"></a> [waf\_protection\_arn](#input\_waf\_protection\_arn) | n/a | `string` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_arn"></a> [arn](#output\_arn) | n/a |
| <a name="output_domain_name"></a> [domain\_name](#output\_domain\_name) | Keep outputs the same |
| <a name="output_id"></a> [id](#output\_id) | n/a |
| <a name="output_zone_id"></a> [zone\_id](#output\_zone\_id) | n/a |
<!-- END_TF_DOCS -->
