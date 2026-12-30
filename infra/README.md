# AZ-305 lab infrastructure

This is a replacement for the original sample infrastructure. It targets the
App Service F1 plan and the Azure SQL Database free monthly allowance. The
Application Insights resource uses a Log Analytics workspace with a requested
0.1 GB/day cap. Other Azure usage and cap overshoot can still be billable.

See ../AZ305-FREE-TIER.md for provisioning, network configuration, verification,
deployment, and cleanup steps. No Azure credentials or secrets are included.
