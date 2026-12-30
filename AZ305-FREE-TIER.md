# AZ-305 logging and monitoring lab: free-tier-oriented patch

## What this package is

An overlay for the original Azure-Samples/msdocs-app-service-sqldb-dotnetcore
Git checkout, using the files supplied in az305-lab-review.tar.gz. It is **not**
a complete application: keep the existing Controllers, Data, Models, Views,
Migrations, wwwroot and other project files. There is no SQL data or secret in
this package. Retain the original repository's licenses.

Target: Linux App Service F1; Azure SQL General Purpose serverless free
allowance (auto-pause on exhaustion); workspace-based Application Insights;
Log Analytics requested daily ingestion cap 0.1 GB; native application logs.
Redis, Key Vault, private endpoints, private DNS, VNet integration, and service
connectors are removed. Platform diagnostic export is left off initially.

## 1. Apply the patch in Azure Cloud Shell (Bash)

Stay signed into the Azure Portal; Cloud Shell normally has a preauthenticated
session. Upload the archive through Cloud Shell's Manage files.

From the original project root, verify `git status` and that `azure.yaml` and
`Controllers/` are present. Work on your existing `az305-free-tier` branch;
create it only if you haven't already done so.

```bash
git status --short
git branch --show-current
tar -tzf "$HOME/az305-free-tier-patch.tar.gz"
tar -xzf "$HOME/az305-free-tier-patch.tar.gz"
git diff --stat
```

These commands intentionally replace the original Bicep files, azure.yaml,
Program.cs and project file, and add the guide and firewall script. If your
archive is in another directory, use its actual path. Do not extract into
an empty project. The project still needs its original source and migrations.

## 2. Prepare the environment (before provisioning)

```bash
az account show --query '{Name:name,State:state}' -o table
azd env list
dotnet --list-sdks
```

Use an enabled subscription that is eligible for the Azure SQL free offer.
Choose a region that supports F1 Linux, .NET 10, Azure SQL free serverless,
and workspace-based Application Insights. If you don't already have a region,
set one (East US 2 is an example, not a guarantee of availability):

```bash
azd env set AZURE_LOCATION eastus2 -e az305-lab
```

The original source targets .NET 10. If Cloud Shell does not have a 10.x SDK,
install it using Microsoft's official .NET install instructions or use a
local .NET 10 development shell. Do not change the target framework alone.

Generate a random SQL password **once**. The prefix guarantees complexity; the
hex suffix does not contain connection-string delimiters. Don't rerun this
command for an already provisioned server without planning a password rotation.

```bash
if [[ -z "$(azd env get-value AZURE_SQL_ADMIN_PASSWORD -e az305-lab 2>/dev/null || true)" ]]; then
  azd env set AZURE_SQL_ADMIN_PASSWORD "Az305!$(openssl rand -hex 24)" -e az305-lab
fi
```

The local AZD .azure environment file can store this password in plaintext.
Keep it private: never share or commit .azure/, nor share debug output or
connection strings. The Bicep parameter is marked secure, and the password
is not in deployment outputs, but the SQL administrator credential is stored
in App Service connection settings. This is a consciously simplified lab-only
design; production should use least privilege, a managed identity/Key Vault,
and appropriate network isolation.

## 3. Preview and inspect

Optional syntax check in Cloud Shell:

```bash
az bicep build --file infra/main.bicep --stdout >/dev/null
```

Review project files and preview proposed changes:

```bash
azd provision --preview -e az305-lab
```

Check that the intended plan shows F1, SQL useFreeLimit true and
freeLimitExhaustionBehavior AutoPause, and does not introduce Redis or private
network components. The what-if operation is not a pricing calculator, may
omit secure values, and doesn't guarantee successful creation or permissions.
If old billable resources already exist, incremental ARM deployments do not
automatically remove them. Review the existing resource group and remove
unneeded resources deliberately; do not delete unrelated data.

If the free offer is unavailable, STOP. Do not change useFreeLimit, the
auto-pause-on-exhaustion behavior, or silently upgrade F1.

## 4. Provision in a separate step

Only after the preview and cost controls have been reviewed:

```bash
azd provision -e az305-lab
```

This creates real resources. In the portal confirm:
- App Service plan SKU F1, Free.
- SQL database Free limit enabled, pause until next month when exhausted,
  32 GB maximum data size, locally redundant backups.
- Log Analytics workspace Usage and estimated costs > Daily cap: 0.1 GB.
- Application Insights Usage and estimated costs: set its own daily cap to
  0.1 GB if the portal supports it, and check the connected workspace.
- No Redis, paid App Service plan, or private endpoints.

If provisioning fails partway, inspect the resource group and costs before
retrying. Do not use paid SKU workarounds. Budget notifications are not hard
spending limits. The SQL limit is specific to the database.

## 5. Restrict database access

Run:

```bash
bash scripts/configure-sql-firewall.sh az305-lab
```

The script reads the actual selected subscription and AZD outputs, verifies
the F1 SKU, SQL free/AutoPause flags and workspace quota, and adds SQL server
firewall rules for only the existing App Service outbound IPv4 addresses.
The SQL logical server has no broad firewall rule by default.

This is still public-endpoint networking and App Service egress addresses are
shared and can change. Re-run this step if the app's outbound addresses change
and review stale firewall rules under SQL server > Networking. Do not use
the broad "Allow Azure services and resources to access this server" switch.
No local workstation or Cloud Shell IP is added.

## 6. Deploy code and test

Wait a few minutes for SQL firewall propagation, then run:

```bash
azd deploy -e az305-lab
azd env get-value WEB_URI -e az305-lab
```

Open the printed HTTPS URL, create a few **dummy** ToDo entries, read, edit
and delete them. Navigate to /healthz for a process-level health check.
The application applies the original EF migrations on startup (no dotnet ef
tool or migration bundle needed) and retries transient SQL errors during
database access. Initial SQL resume and application startup may be slow.

If the site returns 503 or fails at startup, inspect App Service > Log stream
and SQL Database status. Verify the firewall addresses, free-tier quota,
runtime stack, and .NET SDK version. App Service F1 has shared compute and
daily CPU limits and can idle; it is not for production. If a published
runtime or deployment mechanism is not supported by F1 in your subscription,
stop and diagnose rather than upgrading to a paid tier.

The original ToDo application is anonymous and all visitors share one list.
Do not enter real, confidential or personal data. Restrict inbound access
under App Service > Networking > Access restrictions if supported by your
plan and appropriate for your lab; avoid blocking your deployment access.
Use a private/dev environment and stop the web app when not practicing.

## 7. Chapter 1 exercises

From Application Insights > Logs, run after generating browser traffic and
allowing several minutes for ingestion:

```kusto
requests
| where timestamp > ago(1h)
| summarize RequestCount = sum(itemCount),
            FailedRequests = sumif(itemCount, success == false),
            AvgDurationMs = avg(duration)
  by bin(timestamp, 5m)
| order by timestamp asc
```

From the linked Log Analytics workspace > Logs, equivalent workspace tables:

```kusto
AppRequests
| where TimeGenerated > ago(1h)
| summarize RequestCount = sum(ItemCount),
            FailedRequests = sumif(ItemCount, Success == false),
            AvgDurationMs = avg(DurationMs)
  by bin(TimeGenerated, 5m)
| order by TimeGenerated asc
```

```kusto
AppDependencies
| where TimeGenerated > ago(1h)
| summarize Calls = sum(ItemCount),
            Failures = sumif(ItemCount, Success == false)
  by DependencyType, Target
```

Review App Service > Metrics, Application Insights > Application map,
Failures, Performance and Logs, and the Resource Group > Activity log.
Trace sampling is limited to approximately one trace/second; totals use
item counts when available. More advanced platform diagnostic settings,
alerts, availability tests and high-volume load tests may incur charges.
Enable them individually only after checking pricing.

## 8. Clean up and costs

Review Azure Cost Management and set up a small budget notification before
provisioning. Free SQL allowance, F1, and included log ingestion make this
a near-zero-cost target, not a guarantee. Log ingestion cap overshoot,
other users/resources, networking/transfer, alerts and optional services
can cost money. The app has no SLA.

To remove all resources in this dedicated lab's AZD environment when no
longer needed (permanent deletion of database records):

```bash
azd down -e az305-lab
```

Confirm the exact subscription, resource group and data before approving
deletion. Verify the resource group and Cost Management afterward.

## References

- https://learn.microsoft.com/azure/azure-sql/database/free-tier
- https://learn.microsoft.com/azure/app-service/overview-inbound-outbound-ips
- https://learn.microsoft.com/azure/azure-monitor/app/opentelemetry-enable
- https://learn.microsoft.com/azure/azure-monitor/logs/daily-cap
- https://learn.microsoft.com/azure/developer/azure-developer-cli/reference

Validation scope: reviewed against Microsoft resource schemas and AZD
documentation; syntax and local configuration checks are possible without
Azure. A real provisioning or .NET build in your Cloud Shell is still
required, since this patch does not contain the full source checkout.
