# RSCoder EC2 hosting

Instantiate once per trusted backend in the account's us-east-1 network root.
For overlap, use a separate for_each key for each backend. Each has its own
roles, instance profile, security groups and discovery parameter. Supply
the expected account ID and the VPC module's private application subnets.

The dispatch and agent roles trust the corresponding orchestrator. Only the
broker may assume the inspection role. The EC2 profile provides Session
Manager transport. The backend must separately authorize role assumption,
image access and the agent's access to its central queues and buckets.

The worker can read /rscoder/<lowercase backend>/hosting through dispatch.
Treat the parameter as discovery data and validate account, role ARNs and
network identifiers against AWS. This module never launches an instance or
grants application membership. Turn off new launches in Admin before retiring
infrastructure. Drain or migrate existing workspaces first.

Run terraform test with the existing AWS provider to check both trusts,
network membership and wrong-account rejection using mock data.
